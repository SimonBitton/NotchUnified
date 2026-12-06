import SwiftUI

struct AgentModuleView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var monitor = AgentMonitor.shared
    @ObservedObject private var details = AgentSessionManager.shared
    @State private var section: AgentRoomSection = .working
    @State private var selectedSession: AgentSession?

    var body: some View {
        TimelineView(.explicit(timelineDates)) { context in
            let now = max(context.date, Date())
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(AgentRoomSection.allCases, id: \.self) { item in
                        NotchModeButton(title: "\(item.rawValue) · \(roomEvents(item, now: now).count)", selected: section == item, accent: item == .attention ? .orange : item == .unread ? .mint : .cyan) { section = item }
                    }
                    Spacer(minLength: 0)
                }
                if details.isEnabled {
                    events(at: now)
                } else {
                    empty("Suivi local en pause", detail: "Le suivi des agents se gère depuis les Réglages.", symbol: "pause.circle")
                }
            }
        }
        .frame(height: moduleHeight, alignment: .top)
        .notchPanel()
        .onAppear { details.start(); monitor.start(); monitor.verifyCodex(); monitor.acknowledge() }
        .task {
            while !Task.isCancelled {
                await monitor.refreshReadState()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .onChange(of: monitor.attention?.eventID) { _, event in
            if event != nil { section = .attention }
        }
        .sheet(item: $selectedSession) { session in
            AIAgentsDetailView(session: session).frame(minWidth: 450, minHeight: 340)
        }
    }

    private var timelineDates: [Date] {
        let now = Date()
        let deadlines = details.sessions.compactMap { session -> Date? in
            guard let event = session.events.first else { return nil }
            return AgentRoomSection.completionDeadline(for: event) ?? event.liveDeadline
        }
        return [now] + Set(deadlines.filter { $0 > now }).sorted()
    }

    private func roomEvents(_ section: AgentRoomSection, now: Date) -> [AgentEvent] {
        guard details.isEnabled else { return [] }
        // Latest session snapshot includes socket-only agents and the native Codex observer.
        return details.sessions.compactMap { $0.events.first }.filter { event in
            details.providerEnabled(event.provider) && section.contains(event, now: now,
                readAt: monitor.readCompletions[event.provider + ":" + event.id].map(Date.init(timeIntervalSince1970:)), codexUnread: monitor.codexUnread)
        }
    }

    private func events(at now: Date) -> some View {
        let visible = roomEvents(section, now: now)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if details.isEnabled { AgentPermissionCards() }
                if let message = monitor.message {
                    Label(message, systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(.orange)
                }
                if section == .unread {
                    Text("Réponses non lues des dernières 24 heures. Ouvrez-les ou marquez-les comme consultées.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if visible.isEmpty {
                    empty(section == .working ? "Aucune tâche en cours" : section == .attention ? "Tout est en ordre" : "Aucune réponse non lue sur 24 h",
                          detail: section == .working ? "Les agents apparaîtront ici pendant leur travail." : section == .attention ? "Aucun agent ne demande votre attention." : "Les prochaines réponses non lues apparaîtront ici.",
                          symbol: section == .working ? "desktopcomputer" : "checkmark.circle")
                } else {
                    ForEach(visible) { sessionCard($0, now: now) }
                }
            }
            .padding(.trailing, 3)
        }
    }

    private func empty(_ title: String, detail: String, symbol: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(.cyan)
            Text(title).font(.subheadline.weight(.semibold))
            Text(detail).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 22)
    }

    private func sessionCard(_ event: AgentEvent, now: Date) -> some View {
        let waiting = event.status == .waiting && event.isLive(at: now)
        let stale = !event.isLive(at: now) && [.working, .waiting].contains(event.status)
        let color: Color = stale ? .orange : waiting ? .orange : event.status == .failed ? .red : event.status == .completed ? .mint : event.tint
        return HStack(spacing: 8) {
            Image(systemName: event.providerSymbol)
                .font(.subheadline.weight(.semibold)).foregroundStyle(color)
                .frame(width: 29, height: 29)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.project.isEmpty ? event.providerName : event.project)
                    .font(.callout.weight(.semibold)).lineLimit(1)
                HStack(spacing: 5) {
                    Text(event.providerName)
                    Label(stale ? "Sans nouvelles" : event.agentState.localizedTitle, systemImage: stale ? "clock" : event.agentState.systemSymbol).foregroundStyle(color)
                }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if details.isEnabled, let session = details.session(id: "\(event.provider):\(event.id)") {
                Button("Détails") { selectedSession = session }.buttonStyle(NotchActionStyle(accent: .cyan))
            }
            if event.status == .completed {
                Button { monitor.markConsulted(event) } label: { Image(systemName: "checkmark") }
                    .buttonStyle(NotchActionStyle(accent: .mint)).help("Marquer comme consulté")
                    .accessibilityLabel("Marquer la réponse de \(event.providerName) comme consultée")
            }
            Button { monitor.openDiscussion(event) } label: {
                Label(waiting ? "Rejoindre" : "Ouvrir", systemImage: "arrow.up.right")
            }
            .buttonStyle(NotchActionStyle(accent: color, prominent: waiting))
            .help(event.threadID != nil ? "Ouvrir cette discussion" : "Ouvrir \(event.providerName) ; consultation à confirmer manuellement")
        }
        .controlSize(.small).padding(7)
        .background(color.opacity(0.07), in: RoundedRectangle(cornerRadius: 9))
        .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(color.opacity(0.18)).allowsHitTesting(false) }
    }
}

struct AgentSettingsSection: View {
    @ObservedObject private var monitor = AgentMonitor.shared
    @State private var result: String?
    var body: some View {
        AgentApplicationsSettings()
        Section("État des connexions") {
            AgentConnectionsView().frame(height: 220)
        }
        Section("Agents locaux · mode d’emploi") {
            Text("Les réglages ci-dessous s’appliquent à tous les agents connectés. Ouvrez une fiche ci-dessus pour les étapes propres à chaque application.").font(.caption).foregroundStyle(.secondary)
            Toggle("Suivre les événements des agents", isOn: $monitor.enabled)
            Toggle("Signaler les fins de tour et demandes d’attention dans la notch", isOn: $monitor.showAlerts)
            Toggle("Ouvrir la Salle IA lorsqu’un agent demande mon aide", isOn: $monitor.openOnAttention)
            Toggle("Son lors d’une demande d’aide", isOn: $monitor.attentionSound)
            Toggle("Notification macOS quand un tour se termine", isOn: $monitor.notifyOnCompletion)
            Text("La demande reste visible dix secondes sans prendre le clavier. Une saisie, un partage ou une fenêtre de connexion en cours est préservé. L’alerte dépend des événements transmis par l’agent.").font(.caption).foregroundStyle(.secondary)
            Toggle("Garder le Mac éveillé pendant une activité confirmée", isOn: $monitor.keepAwake)
            Text("Écoute locale même notch fermée. Aucun prompt, réponse ou secret enregistré. Après dix minutes sans événement, le statut devient ancien et l’anti-veille automatique cesse.").font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("Avancé : notify pour un CLI compatible") {
                Text("notify est facultatif. Il ne prouve pas qu’un client l’appellera ; Notch utilise en priorité les journaux locaux.").font(.caption)
                HStack {
                    Button("Ajouter notify") {
                        do { result = try AgentHooks.connectCodex() ? "notify configuré pour les CLIs compatibles." : "Un notify existe déjà : il a été conservé." }
                        catch { result = "Impossible de modifier la configuration Codex." }
                    }
                    Button("Retirer le notify de Notch") {
                        do { try AgentHooks.disconnectCodex(); result = "La ligne notify de Notch a été retirée. Le suivi automatique local reste actif." }
                        catch { result = "Configuration Codex inaccessible." }
                    }
                }
            }
            if let result { Text(result).font(.caption).textSelection(.enabled) }
        }
    }

    private func configure(_ provider: String, _ connect: Bool) {
        do { try AgentHooks.configuration(provider: provider, connect: connect); result = connect ? "Connecté. Rechargez les hooks ou redémarrez l’agent. Une sauvegarde de la configuration existante a été conservée." : "Hooks Notch retirés ; vos autres hooks sont conservés." }
        catch { result = "Configuration impossible : vérifiez le fichier de réglages et le helper embarqué. Aucun remplacement d’un fichier illisible n’a été effectué." }
    }
}

struct NotchInterfaceSettingsSection: View {
    @ObservedObject private var style = NotchStyle.shared
    var body: some View {
        Section("Interface et mini-outils") {
            Toggle("Accents colorés dans la navigation", isOn: $style.colorful)
            Picker("Apparence des panneaux Agents, Quotas et Anti-veille", selection: $style.panelTheme) {
                Text("Sombre").tag("dark"); Text("Claire").tag("light"); Text("Système").tag("system")
            }
            ForEach(tabs.filter { $0.view != .home }) { tab in
                Toggle(tab.label, isOn: Binding(get: { style.isVisible(tab.view) }, set: { visible in
                    style.setVisible(tab.view, visible)
                    if !visible && BoringViewCoordinator.shared.currentView == tab.view { BoringViewCoordinator.shared.currentView = .home }
                }))
            }
            Text("Masquer un onglet préserve ses réglages. Les sessions anti-veille volontaires continuent jusqu’à leur terme.").font(.caption).foregroundStyle(.secondary)
        }
    }
}
