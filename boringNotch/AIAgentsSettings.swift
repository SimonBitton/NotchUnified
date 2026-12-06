import SwiftUI

struct AISettingsView: View {
    @ObservedObject private var manager = AgentSessionManager.shared
    @ObservedObject private var hooks = HookManager.shared
    @State private var plan: HookPlan?
    @State private var result: String?
    @AppStorage("aiAgents.showClosed") private var showClosed = true
    @AppStorage("aiAgents.priorityClosed") private var priorityClosed = true
    @AppStorage("aiAgents.notify.completed") private var completions = true
    @AppStorage("aiAgents.notify.failed") private var errors = true
    @AppStorage("aiAgents.notify.waiting_permission") private var permissions = true
    @AppStorage("aiAgents.notify.waiting_input") private var questions = true
    @AppStorage("aiAgents.notify.disconnection") private var disconnections = true
    var body: some View {
        Form {
            Section("AI Agents") {
                Toggle("Activer le centre des agents", isOn: Binding(get: { manager.isEnabled }, set: { manager.setEnabled($0) }))
                Text("Le monitoring existant « Agents locaux » conserve son réglage indépendant. Désactiver ce centre ferme son socket et rend les demandes en attente au terminal.").font(.caption).foregroundStyle(.secondary)
                if let status = manager.statusMessage { Text(status).font(.caption).foregroundStyle(.secondary) }
            }
            Section("Fournisseurs") {
                ForEach(manager.allProviders, id: \.providerId) { provider in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Toggle(isOn: Binding(get: { manager.providerEnabled(provider.providerId) }, set: { manager.setProvider(provider.providerId, enabled: $0) })) {
                                Label(provider.displayName, systemImage: provider.iconSymbol)
                            }
                            Spacer()
                            Text(provider.isInstalled ? "Détecté" : "Non détecté").font(.caption).foregroundStyle(.secondary)
                            Text(provider.isConnected ? "Session active" : "En attente d’événements").font(.caption).foregroundStyle(provider.isConnected ? .green : .secondary)
                        }
                        Text(provider.limitation).font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Button(provider.hooksInstalled() ? "Retirer les hooks…" : "Installer les hooks…") {
                                preview(provider.providerId, install: !provider.hooksInstalled())
                            }
                            Button("Ouvrir l’agent") { manager.openProvider(provider.providerId) }
                        }.controlSize(.small)
                    }.padding(.vertical, 4)
                }
            }
            Section("Notifications locales") {
                Toggle("Fin de tour", isOn: $completions)
                Toggle("Erreur", isOn: $errors)
                Toggle("Demande d’autorisation", isOn: $permissions)
                Toggle("Question", isOn: $questions)
                Toggle("Absence de nouvelles inattendue", isOn: $disconnections)
                Text("Les bannières passent par macOS, en mode passif, et respectent Concentration. Les notifications historiques d’Agents locaux gardent leur réglage propre.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Confidentialité") {
                Toggle("Conserver un historique local de métadonnées", isOn: Binding(get: { manager.keepHistory }, set: { manager.setHistory($0) }))
                Button("Effacer l’historique AI Agents", role: .destructive) { manager.clearHistory(); result = "Historique du centre effacé. Les conversations originales et les fichiers legacy Agents locaux sont conservés." }
                Text("Historique désactivé par défaut. Maximum 128 sessions, 64 événements par session, 2 Mo sur disque. Les commandes et questions ne sont jamais enregistrées par ce centre.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Notch fermée") {
                Toggle("Afficher l’activité", isOn: $showClosed)
                Toggle("Priorité aux permissions", isOn: $priorityClosed)
            }
            Section("Diagnostics") {
                Button("Actualiser le monitoring") { AgentMonitor.shared.verifyCodex(); manager.refresh(); result = "Lecture Codex demandée ; les autres agents se signalent par leurs prochains hooks." }
                Text("\(manager.sessions.count) sessions · \(PermissionManager.shared.pending.count) demandes · socket \(AgentSocketIO.path)").font(.caption).textSelection(.enabled)
                if let result { Text(result).font(.caption).foregroundStyle(.secondary) }
            }
            Section("Sauvegardes et restauration") {
                if hooks.backups.isEmpty { Text("Les sauvegardes apparaîtront après une modification confirmée.").font(.caption).foregroundStyle(.secondary) }
                ForEach(hooks.backups) { record in
                    HStack {
                        Text(record.provider + " · " + record.backup.lastPathComponent).font(.caption).lineLimit(1)
                        Spacer()
                        Button("Examiner la restauration…") {
                            do { plan = try hooks.restorePlan(record) } catch { result = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .navigationTitle("AI Agents")
        .onAppear { manager.start() }
        .sheet(item: $plan) { proposed in
            HookPlanReview(plan: proposed) {
                do { try hooks.apply(proposed); result = "Configuration modifiée et sauvegardée. Relancez l’agent pour charger les hooks."; plan = nil; manager.refresh() }
                catch { result = "Modification refusée : \(error.localizedDescription)"; plan = nil }
            }
        }
    }
    private func preview(_ provider: String, install: Bool) {
        do { plan = try hooks.preview(provider, install: install) }
        catch { result = "Aperçu impossible : \(error.localizedDescription)" }
    }
}

struct HookPlanReview: View {
    let plan: HookPlan
    let apply: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Confirmer la modification de configuration").font(.headline)
            Text("Une sauvegarde sera créée avant l’écriture. Vérifiez le contenu ci-dessous ; les autres hooks seront conservés. Une restauration remplace le fichier actuel par la sauvegarde choisie.").font(.callout)
            ScrollView([.vertical, .horizontal]) {
                Text(plan.summary).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }.background(.quaternary.opacity(0.3))
            HStack {
                Button("Annuler") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Valider cette modification", action: apply).buttonStyle(.borderedProminent)
                    .disabled(plan.before == plan.after)
            }
        }.padding(20).frame(minWidth: 620, minHeight: 450)
    }
}
