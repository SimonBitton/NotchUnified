import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor final class AgentApplications: ObservableObject {
    static let shared = AgentApplications()
    @Published private(set) var apps = AgentApplicationRegistry.load()
    @Published var message: String?
    func add(_ url: URL) throws {
        guard url.pathExtension == "app", let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier,
              let executable = bundle.executableURL, FileManager.default.isExecutableFile(atPath: executable.path) else { throw CocoaError(.fileReadCorruptFile) }
        let id = AgentApplicationRegistry.providerID(bundleID: bundleID)
        let name = String(((bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String) ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? url.deletingPathExtension().lastPathComponent).prefix(120))
        var updated = apps.filter { $0.id != id }
        updated.append(.init(id: id, name: name, bundleID: bundleID, path: url.path))
        try AgentApplicationRegistry.save(updated); apps = updated
        message = "\(name) ajoutée. Consultez sa fiche : les événements doivent être connectés pour suivre ses tâches."
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.title = "Ajouter une application à la Salle IA"
        panel.allowedContentTypes = [.application]; panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        do { for url in panel.urls { try add(url) } }
        catch { message = "L’application n’a pas pu être ajoutée. Choisissez un paquet .app accessible." }
    }
    func remove(_ id: String) {
        do { let updated = apps.filter { $0.id != id }; try AgentApplicationRegistry.save(updated); apps = updated }
        catch { message = "Impossible d’enregistrer ce changement." }
    }
}

struct AgentApplicationsSettings: View {
    @ObservedObject private var apps = AgentApplications.shared
    @ObservedObject private var monitor = AgentMonitor.shared
    @State private var result: String?
    var body: some View {
        Section("Applications et mode d’emploi") {
            Text("Ajoutez une application installée avec le bouton ci-dessous. Les comptes dans Quotas servent à lire les limites d’usage ; ils n’ajoutent pas des agents ici.").font(.caption).foregroundStyle(.secondary)
            Button("Ajouter des applications…") { apps.choose() }
            ForEach(Array(["codex", "claude", "cursor", "opencode"].enumerated()), id: \.offset) { _, id in
                DisclosureGroup(title(id)) {
                    Text(instructions(id)).font(.callout)
                    if id == "opencode" { Text(OpenCodeHooks.connectionSummary).font(.caption).foregroundStyle(.secondary) }
                    if id == "codex" {
                        Text(monitor.codexStatus).font(.caption).foregroundStyle(.secondary)
                        Button("Vérifier le suivi") { monitor.verifyCodex() }
                    } else {
                        HStack {
                            Button("Connecter les événements") {
                                do {
                                    if id == "opencode" { try OpenCodeHooks.connect() }
                                    else { try AgentHooks.configuration(provider: id, connect: true) }
                                    result = "Connecteur installé pour \(title(id)). Redémarrez la session de l’agent puis lancez une tâche ; sa réception confirmera le suivi."
                                } catch { result = "Configuration impossible : les fichiers existants ont été préservés. Vérifiez le connecteur et les accès au dossier de l’agent." }
                            }
                            Button("Ouvrir") { monitor.openProvider(id) }
                            Button("Déconnecter") {
                                do {
                                    if id == "opencode" { try OpenCodeHooks.disconnect() }
                                    else { try AgentHooks.configuration(provider: id, connect: false) }
                                    result = "Connecteur Notch désactivé pour \(title(id)). Les autres plugins et hooks sont conservés."
                                } catch { result = "Impossible de retirer ce connecteur sans modifier un fichier non reconnu." }
                            }
                        }
                    }
                }.id("builtin-agent-" + id)
            }
            ForEach(apps.apps.filter { !["codex", "cursor", "opencode"].contains($0.id) }) { app in
                DisclosureGroup(app.name) {
                    Text("Application ajoutée. Pour afficher ses tâches, elle doit transmettre des événements via un hook ou une extension. Notch ne devine pas son travail à partir de son seul lancement.").font(.caption)
                    HStack {
                        Button("Ouvrir") { monitor.openProvider(app.id) }
                        Button("Copier le guide du bridge") { copyGuide(app) }
                        Button("Retirer de la Salle IA") { apps.remove(app.id) }
                    }
                    let received = monitor.events.contains { $0.provider == app.id }
                    Label(received ? "Événement reçu" : "Aucun événement reçu · connexion à configurer", systemImage: received ? "checkmark.circle" : "link")
                        .font(.caption).foregroundStyle(received ? .green : .secondary)
                }
            }
            ForEach(apps.apps.filter { ["codex", "cursor", "opencode"].contains($0.id) }) { app in
                HStack { Text("Application ajoutée : \(app.name)").font(.caption); Spacer(); Button("Retirer le raccourci") { apps.remove(app.id) } }.id("registered-agent-" + app.id)
            }
            if let message = apps.message { Text(message).font(.caption) }
            if let result { Text(result).font(.caption).textSelection(.enabled) }
        }
    }
    private func title(_ id: String) -> String {
        ["codex": "Codex", "claude": "Claude Code", "cursor": "Cursor", "opencode": "OpenCode"][id] ?? id
    }
    private func instructions(_ id: String) -> String {
        switch id {
        case "codex": return "Lancez une tâche dans l’application Codex ou son CLI. Le suivi est automatique sur ce Mac, sans notify à copier. Les questions structurées apparaissent comme demandes d’aide lorsqu’elles sont présentes dans les journaux."
        case "claude": return "Connectez les événements ci-dessous, puis redémarrez votre session Claude Code et lancez une tâche. Notch reçoit le travail en cours, les demandes d’autorisation et les fins de tour. L’application de chat Claude seule n’est pas Claude Code."
        case "cursor": return "Connectez les événements, rechargez les hooks ou redémarrez Cursor, puis utilisez son agent. Les états sont affichés uniquement quand Cursor transmet un événement ; tous ses dialogues d’autorisation ne sont pas exposés."
        default: return "Cliquez sur Connecter les événements. Notch détecte le moteur de l’application OpenCode et installe le plugin adapté (1.x ou 2.x). Pour OpenCode 2, le flux local couvre tâches, autorisations et formulaires. Si le chargement n’est pas confirmé ci-dessous, redémarrez la session OpenCode. Aucun prompt ou réponse n’est conservé par le bridge."
        }
    }
    private func copyGuide(_ app: AgentApplication) {
        let text = """
        Bridge local Notch pour \(app.name)
        Exécutable : \(AgentHooks.helper)
        Arguments distincts : ["\(app.id)", "working"]
        Autres statuts : waiting, completed, failed, ended
        Entrée standard JSON : {"session_id":"identifiant-stable-de-session","cwd":"/chemin/du/projet"}
        Lancez le processus avec ces arguments et ce JSON depuis un hook documenté de votre application.
        Le bridge n’accorde aucune autorisation et ne renvoie aucune réponse à l’agent. N’envoyez ni prompts ni secrets.
        Ajouter une application ne connecte pas automatiquement ses événements.
        """
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        result = "Guide copié pour \(app.name)."
    }
}
