import SwiftUI
import Charts

struct ClipboardSettingsSection: View {
    @ObservedObject private var monitor = ClipboardMonitor.shared
    @State private var maxItems = UserDefaults.standard.integer(forKey: "clipboard.maxItems") == 0 ? 100 : UserDefaults.standard.integer(forKey: "clipboard.maxItems")
    var body: some View {
        Section("Historique du presse-papiers") {
            Toggle("Surveillance active", isOn: Binding(
                get: { monitor.isMonitoring },
                set: { $0 ? monitor.start() : monitor.stop() }
            ))
            Stepper("Réserve : \(maxItems) éléments", value: $maxItems, in: 10...500, step: 10)
                .onChange(of: maxItems) { ClipboardMonitor.shared.setMaxItems($0) }
            Button("Effacer l'historique") { ClipboardMonitor.shared.clear() }
                .foregroundStyle(.red)
            Text("L'historique est stocké localement. Les images sont encodées en base64. La réserve maximale est de 500 éléments.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct IntegrationCompactIndicator: View {
    @ObservedObject private var manager = IntegrationManager.shared
    @ObservedObject private var settings = IntegrationSettings.shared
    @ObservedObject private var awake = AwakeSession.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if settings.compactEnabled {
                if settings.compactPriority == "insomnia", awake.active {
                    Image(systemName: "eye.fill").accessibilityLabel("Anti-veille active")
                } else if let provider = manager.freshAI(settings: settings, now: context.date),
                          let percent = provider.usage?.primary?.validPercent {
                    HStack(spacing: 4) {
                        Text(String(provider.provider.prefix(2)).uppercased()).font(.system(size: 9, weight: .semibold))
                        ProgressView(value: min(percent, 100), total: 100).progressViewStyle(.linear).frame(width: 24)
                    }.accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(provider.provider), \(percent.formatted(.number.precision(.fractionLength(0)))) pour cent utilisés")
                }
            }
        }.frame(width: 46).foregroundStyle(.white)
    }
}

struct IntegrationSettingsView: View {
    var section: String = "Integrations"
    @ObservedObject private var settings = IntegrationSettings.shared
    @State private var showProviderManagement = false
    var body: some View {
        Form {
            if section == "Integrations" { 
                AgentSettingsSection()
            }
            if section == "NotchInterface" { NotchInterfaceSettingsSection() }
            if section == "AIQuotas" {
            Section("Quotas IA intégrés") {
                Toggle("Activer les quotas des fournisseurs IA", isOn: $settings.codexBarEnabled)
                Text("Le moteur est embarqué dans Notch. CodexBar n'a pas besoin d'être installé ni ouvert.").font(.caption).foregroundStyle(.secondary)
                Picker("Fournisseur", selection: $settings.provider) { 
                    ForEach(settings.enabledProviders, id: \.self) { id in
                        Text(id.capitalized).tag(id)
                    }
                }
                Text("Le catalogue du moteur propose 74 fournisseurs. La connexion utilise, selon le fournisseur, une session locale, un compte web ou une clé API. Ouvrez Gérer les fournisseurs pour les instructions adaptées.").font(.caption).foregroundStyle(.secondary)
                DisclosureGroup("Avancé") { TextField("Exécutable personnalisé (vide = moteur intégré)", text: $settings.cliPath) }
                Button("Gérer les fournisseurs…") { showProviderManagement = true }
                    .sheet(isPresented: $showProviderManagement) {
                        ProviderManagementView()
                    }
            }
            }
            if section == "AwakeSettings" {
            Section("Anti-veille intégrée") {
                Text("Capot ouvert utilise les assertions macOS. Capot fermé utilise Insomnia compatible s’il est installé, sinon le moteur Notch et sa récupération indépendante. Une session en cours garde son moteur jusqu’à son arrêt.").font(.caption).foregroundStyle(.secondary)
                Text("Notch lance l’utilitaire antiveille Insomnia au démarrage d’une session et pilote son interface officielle. Insomnia accepte une durée de 1 minute à 24 heures. Sans Insomnia, le moteur Notch conserve les durées illimitées et son autorisation macOS limitée. Le blocage système est vérifié dans les deux cas.").font(.caption).foregroundStyle(.secondary)
            }
            }
            if section == "RefreshSettings" {
            Section("Actualisation et encoche fermée") {
                Picker("Fréquence", selection: $settings.refreshSeconds) {
                    Text("1 minute").tag(60.0); Text("5 minutes").tag(300.0)
                    Text("15 minutes").tag(900.0); Text("1 heure").tag(3600.0)
                }
                Toggle("Afficher un indicateur compact", isOn: $settings.compactEnabled)
                Picker("Priorité", selection: $settings.compactPriority) {
                    Text("Quotas IA").tag("ai"); Text("Anti-veille").tag("insomnia")
                }
                Text("Les quotas s'actualisent uniquement dans leur onglet. Une session anti-veille démarrée continue jusqu'à son terme même si la notch se ferme. L'indicateur compact utilise le cache et se masque après deux intervalles sans mesure valide. Les intégrations sont désactivées par défaut.").font(.caption).foregroundStyle(.secondary)
            }
            }
            if section == "Clipboard" { ClipboardSettingsSection() }
            if section == "MenuIcons" {
                MenuBarOrganizerSettings()
                MenuQuickAccessSettings()
            }
            if section == "TimeToolsSettings" { TimeToolsSettings() }
        }.formStyle(.grouped).navigationTitle([
            "Integrations": "Agents locaux", "NotchInterface": "Interface et onglets", "AIQuotas": "Quotas IA",
            "AwakeSettings": "Anti-veille", "RefreshSettings": "Actualisation", "TimeToolsSettings": "Minuterie et réveil", "MenuIcons": "Barre des menus", "Clipboard": "Presse-papiers"
        ][section] ?? "Notch")
    }
}

/// Balanced wings keep the center aligned with the hardware camera cutout.
struct IntegrationCompactLayout: View {
    let notchWidth: CGFloat
    let height: CGFloat
    @ObservedObject private var settings = IntegrationSettings.shared
    @ObservedObject private var manager = IntegrationManager.shared
    @ObservedObject private var awake = AwakeSession.shared
    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let ai = manager.freshAI(settings: settings, now: context.date)?.usage?.primary?.validPercent != nil
            let insomnia = settings.compactPriority == "insomnia" && awake.active
            let visible = settings.compactEnabled && (ai || insomnia)
            HStack(spacing: 0) {
                if visible { Color.clear.frame(width: 50) }
                Color.clear.frame(width: notchWidth)
                if visible { IntegrationCompactIndicator().frame(width: 50) }
            }.frame(height: height)
        }
    }
}
