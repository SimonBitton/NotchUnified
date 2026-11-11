import SwiftUI

struct AIActionView: View {
    @ObservedObject private var monitor = AIActionMonitor.shared
    @State private var settings = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Mes IA", systemImage: "bubble.left.and.exclamationmark.bubble.right")
                    .font(.headline)
                Text(monitor.pending.isEmpty ? "Aucune action en attente" : "\(monitor.pending.count) en attente")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(settings ? "Demandes" : "Connexions", systemImage: settings ? "tray" : "slider.horizontal.3") { settings.toggle() }
                    .buttonStyle(.borderless)
            }
            if settings { connections }
            else if monitor.pending.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.bubble").font(.system(size: 24)).foregroundStyle(.mint).accessibilityHidden(true)
                    Text("Tu peux laisser tes IA travailler.").font(.subheadline.weight(.medium))
                    Text("Leurs demandes apparaîtront ici une fois connectées.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Button("Connecter mes IA") { settings = true }
                        Button("Tester le pop-up") { monitor.showTest() }
                    }.controlSize(.small)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(monitor.pending) { event in
                            HStack(spacing: 10) {
                                Image(systemName: "hand.raised.fill").foregroundStyle(.orange).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(event.provider.label) · \(event.title)").font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                    Text(event.message).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 4)
                                Button("Ouvrir") { monitor.open(event) }.controlSize(.small)
                                Button { monitor.dismiss(event) } label: { Image(systemName: "xmark") }
                                    .buttonStyle(.borderless).help("Retirer de la liste")
                                    .accessibilityLabel("Retirer la demande de \(event.provider.label)")
                            }.padding(8).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }.padding(.horizontal, 10).padding(.bottom, 8)
            .onChange(of: monitor.requestFocus) { _, _ in settings = false }
    }

    private var connections: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Toggle("Pop-up", isOn: $monitor.popupsEnabled)
                    Toggle("Son", isOn: $monitor.soundEnabled)
                    Spacer()
                    Button("Tester") { monitor.showTest() }
                }.toggleStyle(.switch).controlSize(.mini)
                HStack {
                    Button("Connecter les outils de code") { monitor.runSetup("--install-hooks") }
                    Button("Connecter Chrome") { monitor.runSetup("--install-browser") }
                    Button("Dossier extension") { monitor.revealBrowserConnector() }
                }.controlSize(.small)
                Text("Codex et Claude Code : autorisations et questions. Gemini CLI : demandes d’attention. Recharge les outils après connexion ; Codex peut demander de faire confiance aux hooks.")
                Text("Web : ChatGPT, Claude et Gemini, dans Chrome avec l’extension chargée. Détection des demandes explicites, selon l’interface. Les apps sans événement compatible ne sont pas surveillées.")
                if !monitor.status.isEmpty { Text(monitor.status).foregroundStyle(.orange).textSelection(.enabled) }
                ForEach(monitor.connections.keys.sorted(), id: \.self) { key in
                    HStack { Text(key); Spacer(); Text(monitor.connections[key]!, style: .relative) }
                }
                Text("Tout reste sur ce Mac. Notch n’accepte aucune autorisation à ta place.").foregroundStyle(.secondary)
            }.font(.system(size: 11)).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct AIPopupView: View {
    let event: AIEvent
    @ObservedObject var monitor: AIActionMonitor
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("\(event.provider.label) a besoin de toi").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { monitor.hidePopup() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Masquer le pop-up")
            }
            Text(event.title).font(.system(size: 12)).lineLimit(1)
            HStack {
                Button("Voir dans Notch") { monitor.showRequests() }
                Spacer()
                Button("Ouvrir \(event.provider.label)") { monitor.open(event) }
                    .buttonStyle(.borderedProminent).tint(.orange).foregroundStyle(.black)
            }.controlSize(.small)
            Text("La demande reste dans l’onglet IA.").font(.system(size: 10)).foregroundStyle(.secondary)
        }.padding(16).frame(width: 360, height: 148).background(.black.opacity(0.96), in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.18)))
    }
}
