import Foundation
import Darwin
import IOKit.ps

struct PowerGuardState: Codable, Equatable {
    enum Phase: String, Codable { case arming, running, restoring }
    let version: Int
    var endsAt: Date?
    var phase: Phase
    let originalSleepDisabled: Bool
}
struct PowerGuardStatus: Codable {
    let active: Bool
    let endsAt: Date?
    let verified: Bool
    let needsRecovery: Bool
}
protocol PowerGuardSystem {
    func sleepDisabled() throws -> Bool
    func setSleepDisabled(_ value: Bool) throws
    func safeToRun() -> Bool
}
struct PowerGuardFailure: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
struct NativeGuardSystem: PowerGuardSystem {
    static func run(_ path: String, _ arguments: [String]) throws -> Data {
        let process = Process(); process.executableURL = URL(fileURLWithPath: path); process.arguments = arguments
        let output = Pipe(); process.standardOutput = output; process.standardError = FileHandle.nullDevice; process.standardInput = FileHandle.nullDevice
        try process.run()
        let deadline = Date().addingTimeInterval(8)
        while process.isRunning && Date() < deadline { usleep(50000) }
        if process.isRunning { process.terminate(); usleep(100000); if process.isRunning { kill(process.processIdentifier, SIGKILL) }; throw PowerGuardFailure("Commande système expirée. Le journal de restauration est conservé.") }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0 else { throw PowerGuardFailure("Autorisation macOS absente ou commande refusée. Utilisez Configurer l’autorisation dans Notch.") }
        return data
    }
    func sleepDisabled() throws -> Bool {
        let text = String(decoding: try Self.run("/usr/bin/pmset", ["-g"]), as: UTF8.self)
        guard let match = text.range(of: "(?m)^\\s*SleepDisabled\\s+[01]\\s*$", options: .regularExpression) else { throw PowerGuardFailure("Impossible de vérifier le réglage système de veille.") }
        return text[match].trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("1")
    }
    func setSleepDisabled(_ value: Bool) throws {
        _ = try Self.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", value ? "1" : "0"])
        guard try sleepDisabled() == value else { throw PowerGuardFailure("Le réglage de veille n’a pas été confirmé par macOS.") }
    }
    func safeToRun() -> Bool {
        guard ProcessInfo.processInfo.thermalState != .critical else { return false }
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return true }
        if IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSACPowerValue { return true }
        let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] ?? []
        for source in sources {
            if let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
               let current = values[kIOPSCurrentCapacityKey] as? NSNumber, let maximum = values[kIOPSMaxCapacityKey] as? NSNumber, maximum.doubleValue > 0 {
                return current.doubleValue / maximum.doubleValue > 0.10
            }
        }
        return true
    }
}

struct PowerGuardCore {
    let directory: URL
    let system: any PowerGuardSystem
    var file: URL { directory.appendingPathComponent("session.json") }
    func load() throws -> PowerGuardState? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        guard let info = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .fileSizeKey]), info.isSymbolicLink != true, (info.fileSize ?? 4097) <= 4096 else { throw PowerGuardFailure("Journal de session invalide. Aucune modification automatique.") }
        let state = try JSONDecoder().decode(PowerGuardState.self, from: Data(contentsOf: file))
        guard state.version == 1, !state.originalSleepDisabled, (state.endsAt?.timeIntervalSince1970.isFinite ?? true) else { throw PowerGuardFailure("Journal de restauration non reconnu.") }
        return state
    }
    func save(_ state: PowerGuardState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(state).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    func status(now: Date = Date()) throws -> PowerGuardStatus {
        guard let state = try load() else { return PowerGuardStatus(active: false, endsAt: nil, verified: false, needsRecovery: false) }
        let running = state.phase == .running && (state.endsAt == nil || state.endsAt! > now)
        let verified = running ? try system.sleepDisabled() : false
        return PowerGuardStatus(active: running && verified, endsAt: state.endsAt, verified: verified, needsRecovery: !running || !verified)
    }
    func start(seconds: Double?, now: Date = Date()) throws {
        guard seconds == nil || (seconds!.isFinite && seconds! >= 1 && seconds! <= 86400) else { throw PowerGuardFailure("Durée attendue : 1 seconde à 24 heures.") }
        guard try load() == nil else { throw PowerGuardFailure("Une session existe déjà. Utilisez Prolonger ou Arrêter.") }
        guard system.safeToRun() else { throw PowerGuardFailure("Session refusée : batterie à 10 % ou moins, ou température critique.") }
        guard try !system.sleepDisabled() else { throw PowerGuardFailure("La veille est déjà bloquée par un autre outil. Arrêtez cette protection avant de démarrer Notch.") }
        var state = PowerGuardState(version: 1, endsAt: seconds.map { now.addingTimeInterval($0) }, phase: .arming, originalSleepDisabled: false)
        try save(state) // Durable intent before privileged mutation; recovery rolls back an interrupted start.
        do {
            try system.setSleepDisabled(true)
            state.phase = .running; try save(state)
        } catch {
            try? end()
            throw error
        }
    }
    func extend(seconds: Double, now: Date = Date()) throws {
        guard seconds.isFinite, seconds >= 1, seconds <= 86400, var state = try load(), state.phase == .running, let end = state.endsAt, end > now else { throw PowerGuardFailure("Aucune session active à prolonger ou durée invalide.") }
        guard end.addingTimeInterval(seconds).timeIntervalSince(now) <= 86400 else { throw PowerGuardFailure("La session est limitée à 24 heures restantes.") }
        guard system.safeToRun(), try system.sleepDisabled() else {
            throw PowerGuardFailure("Protection interrompue ou alimentation à risque. Arrêtez la session avant de la relancer.")
        }
        state.endsAt = end.addingTimeInterval(seconds); try save(state)
    }
    func end() throws {
        guard var state = try load() else { return }
        state.phase = .restoring; try save(state)
        // A restored setting needs no privileged command. Keep restoration usable
        // even if authorization was revoked after macOS already restored sleep.
        if try system.sleepDisabled() != state.originalSleepDisabled {
            try system.setSleepDisabled(state.originalSleepDisabled)
        }
        try FileManager.default.removeItem(at: file)
    }
    func recover(now: Date = Date()) throws {
        guard let state = try load() else { return }
        if state.phase != .running || (state.endsAt.map { $0 <= now } ?? false) || !system.safeToRun() {
            try end()
        } else if try !system.sleepDisabled() {
            try end()
        }
    }
}
