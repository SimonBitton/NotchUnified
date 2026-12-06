import SwiftUI

struct ProviderManagementView: View {
    @ObservedObject private var catalog = AIProviderCatalog.shared
    @ObservedObject private var settings = IntegrationSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var configure: String?
    @State private var key = ""
    @State private var message = ""
    @State private var saving = false
    @State private var allowProbe = false
    @State private var accessConfirmed = false
    init(initialProvider: String? = nil) { _configure = State(initialValue: initialProvider) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Connexions aux fournisseurs").font(.title2.bold()); Spacer()
                Button("Fermer") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Label("Quotas des comptes · moteur intégré à Notch", systemImage: "checkmark.shield")
                .font(.caption.weight(.medium)).foregroundStyle(.cyan)
            Text("La Salle IA suit les tâches. Ici, vous connectez les comptes pour lire leurs quotas. Aucune application CodexBar ou Insomnia à ouvrir.").font(.caption).foregroundStyle(.secondary)
            HStack {
                TextField("Rechercher parmi les fournisseurs du moteur", text: $search).textFieldStyle(.roundedBorder)
                Button("Actualiser") { Task { await catalog.refresh() } }
            }
            Text(catalog.status).font(.caption).foregroundStyle(.secondary)
            List {
                ForEach(catalog.providers.filter { search.isEmpty || $0.displayName.localizedCaseInsensitiveContains(search) || $0.id.contains(search.lowercased()) }) { provider in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(provider.displayName)
                            Text(ProviderConnection.title(provider.id)).font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(settings.enabledProviders.contains(provider.id) ? "Configurer" : "Ajouter") {
                            settings.enableProvider(provider.id); configure = provider.id; key = ""; message = ""; allowProbe = false; accessConfirmed = false
                        }
                        if settings.enabledProviders.contains(provider.id) {
                            Button("Masquer") { settings.disableProvider(provider.id) }.disabled(settings.enabledProviders.count <= 1)
                        }
                    }.padding(.vertical, 3)
                }
            }.frame(minHeight: 160, idealHeight: 190).disabled(saving)
            if let provider = configure {
                GroupBox("Connecter \(catalog.displayName(provider))") {
                    ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("1 · Vérifiez d’abord votre session existante", systemImage: "person.crop.circle.badge.checkmark")
                            .font(.caption.weight(.semibold))
                        Text("Si vous êtes déjà connecté, cliquez directement sur Vérifier l’accès. Ajouter un fournisseur ne connecte pas automatiquement son compte.")
                            .font(.caption).foregroundStyle(.secondary)
                        Label("2 · Connectez-vous si nécessaire", systemImage: "key.horizontal")
                            .font(.caption.weight(.semibold))
                        Text(ProviderConnection.instructions(provider)).font(.caption).fixedSize(horizontal: false, vertical: true)
                        if ProviderConnection.kind(provider) == .accountCLI {
                            Button("Ouvrir la connexion officielle") {
                                do { try AccountConnection.open(provider: provider); message = "Terminez dans Terminal, puis cliquez sur Vérifier l’accès." }
                                catch { message = "CLI officiel introuvable ou ouverture impossible." }
                            }
                        }
                        if ProviderConnection.kind(provider) == .apiKey {
                            SecureField("Clé API ou token", text: $key)
                            Button("Enregistrer localement via le moteur") {
                                saving = true
                                Task {
                                    defer { saving = false; key = "" }
                                    do { try await ProviderCredentialSetup().saveAPIKey(key, provider: provider); message = "Identifiant enregistré localement. Vérifiez maintenant l’accès." }
                                    catch { message = "Clé refusée ou paramètres complémentaires requis. Consultez le guide du fournisseur." }
                                }
                            }.disabled(key.isEmpty || saving)
                        }
                        DisclosureGroup("Avancé · source des quotas") {
                        Picker("Source des quotas", selection: Binding(get: { settings.sources[provider] ?? (["codex", "claude"].contains(provider) ? "oauth" : "auto") }, set: { settings.sources[provider] = $0; accessConfirmed = false; message = "" })) {
                            Text("Automatique").tag("auto"); Text("OAuth existant").tag("oauth"); Text("CLI / local").tag("cli"); Text("API").tag("api"); Text("Web").tag("web")
                        }
                        Text("Choisissez Automatique sauf si le guide de ce fournisseur demande une autre source. Une source non prise en charge sera refusée par le moteur.").font(.caption2).foregroundStyle(.secondary)
                        }.font(.caption)
                        if ProviderConnection.probeProviders.contains(provider) {
                            Toggle("Autoriser cette vérification potentiellement facturée", isOn: $allowProbe)
                            Text("Aucun relevé automatique pour ce fournisseur.").font(.caption2).foregroundStyle(.orange)
                        }
                        HStack {
                            Button(saving ? "Vérification…" : "Vérifier l’accès") { verify(provider) }
                                .disabled(saving || (ProviderConnection.probeProviders.contains(provider) && !allowProbe))
                            Link("Guide officiel de configuration", destination: URL(string: "https://github.com/steipete/CodexBar/blob/v0.61.0/docs/providers.md")!)
                        }
                    }.padding(4)
                    }.frame(maxHeight: 310)
                }
                if !message.isEmpty {
                    Label(message, systemImage: accessConfirmed ? "checkmark.circle.fill" : "info.circle")
                        .font(.caption).foregroundStyle(accessConfirmed ? Color.green : Color.primary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background((accessConfirmed ? Color.green : Color.secondary).opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }.padding(16).frame(minWidth: 520, minHeight: 450, maxHeight: 700)
            .task { await catalog.refresh() }
    }
    private func verify(_ provider: String) {
        settings.enableProvider(provider); settings.provider = provider; settings.codexBarEnabled = true
        saving = true; message = ""; accessConfirmed = false
        Task {
            defer { saving = false }
            do {
                let result = try await CodexBarService().usage(settings: settings, allowProbe: allowProbe)
                accessConfirmed = result.contains(where: { ProviderConnection.same($0.provider, provider) && $0.usage != nil })
                message = accessConfirmed ? "3 · Compte connecté : quotas réels reçus. Fermez cette fenêtre pour les afficher dans Quotas." : "Aucune donnée de quota reçue. Vérifiez la session, la source et les paramètres du guide."
                if accessConfirmed { IntegrationManager.shared.acceptVerifiedUsage(result, settings: settings) }
            } catch let error as IntegrationError {
                switch error {
                case .timeout: message = "La vérification a dépassé 30 secondes. Vérifiez votre réseau, terminez toute demande du trousseau macOS puis réessayez."
                case .authenticationRequired: message = "Session non utilisable pour cette source. Terminez la connexion officielle à l’étape 2, puis vérifiez à nouveau. Si nécessaire, choisissez Automatique dans Avancé."
                case .invalidData: message = "Moteur ou réponse indisponible. Vérifiez le paquet complet de Notch et les paramètres du fournisseur."
                default: message = "Le moteur a refusé la vérification. Consultez le guide du fournisseur et essayez la source Automatique dans Avancé."
                }
            } catch { message = "Vérification interrompue. Réessayez après avoir terminé la connexion officielle." }
        }
    }
}
