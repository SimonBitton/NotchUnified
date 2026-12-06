import SwiftUI
import AppKit

struct AIAgentsClosedView: View {
    @ObservedObject private var manager = AgentSessionManager.shared
    @ObservedObject private var permissions = PermissionManager.shared
    @AppStorage("aiAgents.showClosed") private var show = true
    @AppStorage("aiAgents.priorityClosed") private var priority = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if manager.isEnabled && show && (manager.activeCount > 0 || !permissions.pending.isEmpty) {
                HStack(spacing: 5) {
                    Image(systemName: priority && !permissions.pending.isEmpty ? "hand.raised.fill" : manager.activeSessions.first?.iconSymbol ?? "terminal.fill")
                    Text("\(manager.activeCount)").monospacedDigit()
                    Circle().fill(permissions.pending.isEmpty ? Color.cyan : .orange).frame(width: 4, height: 4)
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(permissions.pending.isEmpty ? .cyan : .orange)
                .padding(.horizontal, 8)
                .accessibilityLabel("\(manager.activeCount) sessions actives, \(permissions.pending.count) autorisations en attente")
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: permissions.pending.count)
    }
}

struct AgentPermissionCards: View {
    @ObservedObject private var permissions = PermissionManager.shared
    var body: some View {
        ForEach(permissions.pending) { request in AgentPermissionCard(request: request) }
    }
}
private struct AgentPermissionCard: View {
    @ObservedObject private var permissions = PermissionManager.shared
    let request: PermissionRequest
    @State private var answers: [String: [String]] = [:]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Claude Code · \(request.project)", systemImage: "hand.raised.fill").font(.callout.weight(.semibold)).foregroundStyle(.orange)
            Text(request.payload.tool + " · " + (AgentSessionManager.shared.session(id: request.sessionId)?.workingDirectory ?? "Répertoire non fourni"))
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            Text(request.payload.command).font(.system(.caption, design: .monospaced)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            ForEach(request.payload.questions) { question in
                VStack(alignment: .leading) {
                    Text(question.text).font(.callout)
                    ForEach(question.options, id: \.self) { option in
                        Toggle(option, isOn: Binding(get: { answers[question.text]?.contains(option) ?? false }, set: { enabled in
                            if question.multiple {
                                var picks = answers[question.text] ?? []
                                if enabled { picks.append(option) } else { picks.removeAll { $0 == option } }
                                answers[question.text] = picks
                            } else { answers[question.text] = enabled ? [option] : [] }
                        })).toggleStyle(.checkbox)
                    }
                }
            }
            HStack {
                Button("Refuser", role: .destructive) { permissions.respond(to: request.id, decision: .deny) }
                Button("Dans le terminal") {
                    permissions.respond(to: request.id, decision: .ask)
                    AgentSessionManager.shared.openSession(request.sessionId)
                }
                Spacer()
                Button(request.payload.questions.isEmpty ? "Autoriser une fois" : "Envoyer les réponses") {
                    permissions.respond(to: request.id, decision: .allow, answers: request.payload.questions.isEmpty ? nil : answers)
                }
                .disabled(!request.payload.questions.isEmpty && !request.payload.accepts(answers))
                .buttonStyle(NotchActionStyle(accent: .orange, prominent: true))
            }.controlSize(.small)
            Text("Expire à \(request.expiresAt.formatted(date: .omitted, time: .standard)) · aucune autorisation automatique").font(.caption2).foregroundStyle(.secondary)
        }.padding(10).background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
    }
}

struct AIAgentsDetailView: View {
    let session: AgentSession
    @ObservedObject private var manager = AgentSessionManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var repository: AgentRepositorySnapshot?
    @State private var diff: String?
    @State private var error: String?
    private var current: AgentSession { manager.session(id: session.id) ?? session }
    var body: some View {
        NavigationStack {
            Form {
                Section("Session") {
                    LabeledContent("Agent", value: current.providerName)
                    LabeledContent("Projet", value: current.project)
                    LabeledContent("État", value: current.state.localizedTitle)
                    LabeledContent("Observée depuis", value: current.startedAt.formatted())
                    LabeledContent("Durée observée", value: Duration.seconds(max(0, current.updatedAt.timeIntervalSince(current.startedAt))).formatted())
                    LabeledContent("Répertoire", value: current.workingDirectory ?? "Non fourni par l’agent")
                    LabeledContent("Modèle", value: current.model ?? "Non fourni")
                    LabeledContent("Tokens", value: current.tokens.map(String.init) ?? "Non fournis")
                    if current.state == .failed { Text("L’agent a signalé un échec. Consultez la session originale pour le message complet.").foregroundStyle(.red) }
                    HStack {
                        Button("Ouvrir la session") { manager.openSession(current.id) }
                        if let cwd = current.workingDirectory {
                            Button("Ouvrir dans le Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: cwd)) }
                            Button("Ouvrir le terminal") { openProject(cwd, bundle: "com.apple.Terminal") }
                            Button("Ouvrir dans l’IDE") { openProject(cwd, bundle: current.provider == "cursor" ? "com.todesktop.230313mzl4w4u92" : "com.microsoft.VSCode") }
                        }
                    }.controlSize(.small)
                }
                Section("Événements récents · maximum 64") {
                    ForEach(current.events, id: \.eventID) { event in
                        HStack {
                            Label(event.agentState.localizedTitle, systemImage: event.agentState.systemSymbol)
                            if let action = event.detail?.action { Text(action).foregroundStyle(.secondary) }
                            Spacer()
                            Text(event.updatedAt, style: .time).foregroundStyle(.secondary)
                        }.font(.caption)
                    }
                }
                Section("Fichiers signalés par l’agent") {
                    if current.modifiedFiles.isEmpty { Text("Aucun fichier fourni par cet agent.").foregroundStyle(.secondary) }
                    ForEach(current.modifiedFiles) { file in Text(file.path).font(.system(.caption, design: .monospaced)) }
                }
                Section("État Git actuel du projet") {
                    Text("Cette lecture décrit le répertoire de travail entier, y compris les changements extérieurs à cet agent. Elle ne les attribue pas à la session.").font(.caption).foregroundStyle(.secondary)
                    Button("Lire les modifications Git") {
                        Task { await loadRepository() }
                    }.disabled(current.workingDirectory == nil)
                    if let repository {
                        Text(repository.summary).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        ForEach(repository.files, id: \.self) { path in
                            Button(path) {
                                Task { diff = try? await AgentRepository.diff(cwd: repository.cwd, path: path) }
                            }.font(.system(.caption, design: .monospaced))
                        }
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(.orange) }
                    if let diff { Text(diff).font(.system(.caption, design: .monospaced)).textSelection(.enabled) }
                }
            }.formStyle(.grouped).textSelection(.enabled)
            .navigationTitle(current.project)
            .toolbar { Button("Fermer") { dismiss() } }
        }
    }
    private func loadRepository() async {
        guard let cwd = current.workingDirectory else { return }
        do { repository = try await AgentRepository.snapshot(cwd: cwd); error = nil }
        catch { self.error = "Lecture Git indisponible : \(error.localizedDescription)" }
    }
    private func openProject(_ cwd: String, bundle: String) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { error = "Application introuvable."; return }
        NSWorkspace.shared.open([URL(fileURLWithPath: cwd)], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
