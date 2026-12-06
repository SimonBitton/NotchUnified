import AppKit
import Combine

/// Native sessions are independent of Insomnia. Retain a legacy owner only until restoration.
@MainActor final class LidAwakeSession: ObservableObject {
    static let shared = LidAwakeSession()
    @Published private(set) var endsAt: Date?
    @Published private(set) var running = false
    @Published private(set) var verified = false
    @Published private(set) var needsRecovery = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var authorizationAvailable: Bool?
    @Published private(set) var usesInsomnia = false
    @Published private(set) var hasCompatibleInsomnia: Bool?
    @Published private(set) var profile: InsomniaPowerProfile?
    private let readProfile: () throws -> InsomniaPowerProfile
    private var insomniaApp: URL?
    private let insomnia: InsomniaPowerService
    private let runner: any IntegrationCommandRunning
    private var commandTask: Task<Void, Never>?
    private var refreshing = false
    private var lastAuthorizationCheck = Date.distantPast
    init(runner: any IntegrationCommandRunning = IntegrationProcess(), insomnia: InsomniaPowerService? = nil, readProfile: @escaping () throws -> InsomniaPowerProfile = { try InsomniaPowerProfile.read(from: InsomniaPowerProfile.configURL) }) {
        self.runner = runner
        self.readProfile = readProfile
        self.insomnia = insomnia ?? InsomniaPowerService(runner: runner)
    }
    var available: Bool { usesInsomnia ? insomniaApp != nil : PowerGuardInstaller.available }
    var supportsUnlimited: Bool { !usesInsomnia }
    private func selectInsomnia(_ app: URL?) {
        insomniaApp = app; usesInsomnia = app != nil
        if usesInsomnia { authorizationAvailable = nil }
        else { profile = nil }
    }
    var active: Bool { running && !needsRecovery && (endsAt == nil || endsAt! > Date()) }
    private struct Status: Decodable { let active: Bool; let endsAt: Date?; let verified: Bool; let needsRecovery: Bool }
    private func readNativeStatus() async throws {
        let data = try await runner.run(PowerGuardInstaller.helper, arguments: ["status"], timeout: 12)
        let state = try JSONDecoder().decode(Status.self, from: data)
        endsAt = state.endsAt; running = state.active; verified = state.active && state.verified; needsRecovery = state.needsRecovery
        AgentMonitor.shared.reconcilePower()
    }
    private func readStatus() async throws {
        // An existing native journal always takes precedence.
        if !usesInsomnia {
            if PowerGuardInstaller.available {
                try await readNativeStatus()
                if running || needsRecovery { return }
            }
            // Discover only an already-running legacy session; installation alone must
            // never route a new session to Insomnia or block native operation.
            let installedInsomnia = insomnia.locate()
            hasCompatibleInsomnia = installedInsomnia != nil
            guard let app = installedInsomnia else { return }
            do {
                let state = try await insomnia.status(app)
                guard state.endsAt != nil else { return }
                selectInsomnia(app)
            } catch is CancellationError { throw CancellationError() }
            catch { return }
        }
        guard let app = insomniaApp else { return }
        profile = try? readProfile()
        let state = try await insomnia.status(app)
        let disabled = try await insomnia.sleepDisabled()
        let wasRunning = running || needsRecovery
        endsAt = state.endsAt; running = state.endsAt != nil
        verified = running && disabled
        needsRecovery = (running && !disabled) || (wasRunning && !running && disabled)
        AgentMonitor.shared.reconcilePower()
        // Release ownership only after both the session and its system protection ended.
        if !running && !needsRecovery {
            selectInsomnia(nil)
            await refreshAuthorization(force: true)
        }
    }
    /// Opens the actual power utility without starting or changing a session.
    func openInsomnia() {
        guard !busy, let app = insomniaApp ?? insomnia.locate() else { return }
        busy = true; message = nil
        commandTask = Task {
            defer { busy = false; commandTask = nil }
            do {
                try await insomnia.launch(app)
                message = "Insomnia est dans la barre des menus : ouvrez son icône, puis Settings… pour modifier les actions du capot. Ouvrir l’app ne démarre aucune session."
            } catch {
                message = "Impossible d’ouvrir Insomnia. Vérifiez son installation."
            }
        }
    }
    func refresh() async {
        guard !busy, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do { try await readStatus(); message = nil }
        catch is CancellationError { return }
        catch { verified = false; message = "État anti-veille non vérifié. Utilisez Arrêter si une restauration est en attente." }
        await refreshAuthorization()
    }
    func refreshAuthorization(force: Bool = false) async {
        guard !usesInsomnia, available, force || Date().timeIntervalSince(lastAuthorizationCheck) >= 60 else { return }
        lastAuthorizationCheck = Date()
        do {
            _ = try await runner.run(PowerGuardInstaller.helper, arguments: ["check"], timeout: 12)
            authorizationAvailable = true
        } catch is CancellationError { return }
        catch { authorizationAvailable = false }
    }
    func command(_ action: String, minutes: Double? = nil) {
        guard !busy else { return }
        guard ["start", "extend", "end"].contains(action) else { return }
        if action == "extend" && minutes == nil { return }
        if let minutes, action != "end", !minutes.isFinite || minutes < 1 || minutes > 1440 { message = "Choisissez une durée entre 1 minute et 24 heures, ou Illimitée."; return }
        busy = true; message = nil
        AgentMonitor.shared.reconcilePower()
        commandTask = Task {
            defer { busy = false; commandTask = nil; AgentMonitor.shared.reconcilePower() }
            do {
                while refreshing { try await Task.sleep(for: .milliseconds(50)) }
                // Resolve the owner before every action, including before a first UI refresh.
                try await readStatus()
                guard available else { throw IntegrationError.invalidData }
                if action == "start" && (running || needsRecovery) {
                    message = "Une session existe déjà. Utilisez Prolonger ou Arrêter."; return
                }
                if let app = insomniaApp {
                    guard action != "start" else { throw IntegrationError.invalidData }
                    try await insomnia.command(action, minutes: minutes, app: app)
                    try await readStatus()
                    if action == "end" { message = running || needsRecovery ? "Restauration Insomnia encore en attente." : "Session Insomnia terminée." }
                    else if !verified { message = "Le blocage système n’a pas été confirmé par macOS. Vérifiez les autorisations dans Insomnia." }
                    return
                }
                if action == "start" {
                    try await PowerGuardInstaller.ensureRecovery()
                    do {
                        _ = try await runner.run(PowerGuardInstaller.helper, arguments: ["check"], timeout: 20)
                        authorizationAvailable = true
                    } catch {
                        authorizationAvailable = false
                        throw error
                    }
                }
                var args = [action]
                if action != "end" { args.append(minutes.map { String(Int($0 * 60)) } ?? "infinite") }
                _ = try await runner.run(PowerGuardInstaller.helper, arguments: args, timeout: 30)
                try await readStatus()
                if action == "end" { message = needsRecovery ? "Restauration encore en attente." : "Session terminée, veille normale restaurée." }
                else if !verified { message = "Le blocage système n’a pas été confirmé. Ne fermez pas le Mac pour cette session." }
            } catch {
                let failure = error
                verified = false
                try? await readStatus()
                if case IntegrationError.insomniaRefusal(let reason) = failure {
                    message = reason
                } else if case IntegrationError.commandFailed(_, let data) = failure,
                   let value = try? JSONSerialization.jsonObject(with: data) as? [String: String], let text = value["error"] {
                    message = String(text.prefix(250))
                } else { message = "Action non confirmée. Vérifiez l’autorisation macOS et l’état de restauration avant de recommencer." }
            }
        }
    }
}
