import SwiftUI

struct AgentConnectionRow: Identifiable {
    enum State { case connected, configured, missing, disabled }
    let id: String
    let name: String
    let state: State
    let detail: String
    var color: Color {
        switch state { case .connected: .mint; case .configured: .orange; case .missing, .disabled: .secondary }
    }
    var label: String {
        switch state { case .connected: "Connecté"; case .configured: "À confirmer"; case .missing: "Non connecté"; case .disabled: "Suivi désactivé" }
    }
    @MainActor static func rows(monitor: AgentMonitor, apps: [AgentApplication]) -> [Self] {
        let builtin = [("codex", "Codex"), ("claude", "Claude Code"), ("cursor", "Cursor"), ("opencode", "OpenCode")]
        return builtin.map { id, name in
            let received = monitor.events.contains { $0.provider == id }
            let configured = ["claude", "cursor"].contains(id) && AgentHooks.isConfigured(provider: id)
            let loaded = id == "opencode" && OpenCodeHooks.connectionReady
            let state: State = !monitor.enabled ? .disabled : id == "codex" && received || loaded || configured && received ? .connected : configured ? .configured : .missing
            let detail: String
            if !monitor.enabled { detail = "Réactivez le suivi local pour recevoir les événements." }
            else if id == "codex" { detail = monitor.codexStatus }
            else if id == "opencode" { detail = OpenCodeHooks.connectionSummary }
            else if configured { detail = received ? "Hooks installés · des événements ont été reçus." : "Hooks installés · lancez une tâche pour confirmer la réception." }
            else { detail = "Connectez les événements depuis Connexion / aide." }
            return Self(id: id, name: name, state: state, detail: detail)
        } + apps.filter { app in !builtin.contains { $0.0 == app.id } }.map { app in
            let received = monitor.events.contains { $0.provider == app.id }
            return Self(id: app.id, name: app.name, state: !monitor.enabled ? .disabled : received ? .connected : .missing,
                        detail: received ? "Un événement de cette application a été reçu." : "Application ajoutée · événements à connecter.")
        }
    }
}

struct AgentConnectionsView: View {
    @ObservedObject private var monitor = AgentMonitor.shared
    @ObservedObject private var applications = AgentApplications.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            let rows = AgentConnectionRow.rows(monitor: monitor, apps: applications.apps)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 7) {
                    Text("\(rows.filter { $0.state == .connected }.count) agent(s) connecté(s) · une connexion n’indique pas une tâche en cours.")
                        .font(.caption).foregroundStyle(.secondary)
                    ForEach(rows) { row in
                        HStack(spacing: 9) {
                            Image(systemName: row.state == .connected ? "checkmark.circle.fill" : row.state == .configured ? "link" : "circle.dashed")
                                .foregroundStyle(row.color).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(row.name).font(.caption.weight(.semibold))
                                    Text(row.label).font(.caption2.weight(.medium)).foregroundStyle(row.color)
                                }
                                Text(row.detail).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            if row.state == .connected { Button("Ouvrir") { monitor.openProvider(row.id) }.font(.caption) }
                            Button("Réglages") { SettingsWindowController.shared.showIntegrationSettings() }.font(.caption)
                        }.padding(8).background(row.color.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }
}
