import SwiftUI

struct AwakeModuleView: View {
    @ObservedObject private var lid = LidAwakeSession.shared
    @AppStorage("unified.awake.lidMode") private var lidMode = false
    @ObservedObject private var session = AwakeSession.shared
    @State private var duration = 30.0
    @AppStorage("unified.awake.customMinutes") private var customMinutes = 45.0
    @Environment(\.notchModuleHeight) private var moduleHeight
    private var selectedMinutes: Double? { duration == 0 ? nil : duration == -1 ? customMinutes : duration }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    NotchModeButton(title: "Capot ouvert", selected: !lidMode, accent: .mint) { lidMode = false }
                    NotchModeButton(title: "Capot fermé", selected: lidMode, accent: .mint) { lidMode = true }
                }
                .disabled(lid.busy)

                if lidMode && session.active {
                    otherSession("Capot ouvert actif", icon: "eye.fill", show: { lidMode = false }, stop: { session.stop() })
                } else if !lidMode && (lid.running || lid.needsRecovery) {
                    otherSession(lid.needsRecovery ? "Capot fermé · restauration requise" : "Capot fermé actif",
                                 icon: "laptopcomputer", show: { lidMode = true }, stop: { lid.command("end") })
                }

                if lidMode {
                    lidControls
                } else {
                    macOSControls
                }
            }
            .padding(.trailing, 4)
        }
        .frame(height: moduleHeight)
        .foregroundStyle(.primary)
        .buttonStyle(NotchActionStyle(accent: .mint))
        .tint(.mint)
        .notchPanel()
        .onAppear {
            if lid.active || lid.needsRecovery { lidMode = true }
            else if session.active { lidMode = false }
        }
        .onChange(of: lid.usesInsomnia) { _, usesInsomnia in
            if usesInsomnia && duration == 0 { duration = 30 }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard lidMode else { return }
            Task { await lid.refreshAuthorization(force: true) }
        }
        .task(id: lidMode) {
            guard lidMode else { return }
            while !Task.isCancelled {
                await lid.refresh()
                do { try await Task.sleep(for: .seconds(10)) } catch { break }
            }
        }
    }

    private func otherSession(_ title: String, icon: String, show: @escaping () -> Void, stop: @escaping () -> Void) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.caption.weight(.medium))
            Spacer(minLength: 4)
            Button("Voir", action: show)
            Button("Arrêter", role: .destructive, action: stop).disabled(lid.busy)
        }
        .controlSize(.small)
        .padding(6)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private var macOSControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            stateCard(
                title: session.active ? "Mac maintenu éveillé" : "Prêt à démarrer",
                detail: session.active
                    ? session.automatic ? "Session automatique · capot ouvert" : session.keepDisplayAwake ? "Mac et écran éveillés" : "L’écran peut s’éteindre"
                    : session.onAC ? "Capot ouvert · Sur secteur" : "Capot ouvert · Sur batterie",
                icon: session.active ? "checkmark.shield.fill" : "moon.zzz",
                tint: session.active ? .green : .secondary, active: session.active, end: session.endDate
            )
            if session.active {
                HStack {
                    Toggle("Écran éveillé", isOn: $session.keepDisplayAwake)
                    Spacer(minLength: 4)
                    Button("+15 min") { session.extend(minutes: 15) }.disabled(session.endDate == nil)
                    Button("Arrêter", role: .destructive) { session.stop() }.buttonStyle(NotchActionStyle(accent: .red))
                }
            } else {
                HStack {
                    durationPicker(unlimited: true)
                    Toggle("Écran éveillé", isOn: $session.keepDisplayAwake)
                    Spacer(minLength: 4)
                    Button("Démarrer") { session.start(minutes: selectedMinutes) }
                        .buttonStyle(NotchActionStyle(accent: .mint, prominent: true))
                        .disabled(lid.active || lid.busy || !validDuration)
                }
                customDuration
            }
            DisclosureGroup("Règles et automatisation") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Seulement sur secteur", isOn: $session.requireAC)
                    HStack {
                        Text("Arrêt batterie ≤ \(Int(session.minimumBattery)) %").font(.caption)
                        Slider(value: $session.minimumBattery, in: 5...50, step: 5)
                    }
                    Toggle("Déclencher sur secteur", isOn: $session.triggerAC)
                    Menu("Déclencher avec une app") {
                        Button("Aucune") { session.triggerApplicationID = "" }
                        ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                            if let id = app.bundleIdentifier { Button(app.localizedName ?? id) { session.triggerApplicationID = id } }
                        }
                    }
                    if !session.triggerApplicationID.isEmpty { Text(session.triggerApplicationID).font(.caption).lineLimit(1) }
                    Text("Capot fermé et veille manuelle : les règles macOS restent applicables. La session continue si vous fermez la notch ; quitter Notch la termine.").font(.caption).foregroundStyle(.secondary)
                }.padding(.top, 4)
            }.font(.caption)
            if session.automatic { Text("Déclenchement automatique · activité IA ou règle configurée").font(.caption).foregroundStyle(.mint) }
            if let reason = session.lastStopReason { Text(reason).font(.caption).foregroundStyle(.secondary) }
            if let error = session.error { Text(error).font(.caption).foregroundStyle(.orange) }
        }
    }

    private var lidControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            stateCard(
                title: closedLidStatus,
                detail: lid.usesInsomnia ? "Session gérée par Insomnia" : "Moteur Notch · Capot fermé",
                icon: lid.needsRecovery ? "exclamationmark.triangle.fill" : lid.active && lid.verified ? "checkmark.shield.fill" : "laptopcomputer",
                tint: lid.needsRecovery ? .orange : lid.active && lid.verified ? .green : .secondary,
                active: lid.active, end: lid.endsAt
            )
            if lid.running || lid.needsRecovery {
                HStack {
                    Spacer()
                    Button("+15 min") { lid.command("extend", minutes: 15) }
                        .disabled(!lid.active || !lid.verified || lid.endsAt == nil)
                    Button(lid.needsRecovery ? "Restaurer la veille" : "Arrêter", role: .destructive) { lid.command("end") }
                        .buttonStyle(NotchActionStyle(accent: .red))
                }
                .disabled(lid.busy || !lid.available)
            } else if lid.available && lid.authorizationAvailable == false {
                Button("Configurer l’autorisation macOS…") { SettingsWindowController.shared.showPermissions() }
            } else if lid.available {
                HStack {
                    durationPicker(unlimited: lid.supportsUnlimited)
                    Spacer()
                    Button("Démarrer") { lid.command("start", minutes: selectedMinutes) }
                        .buttonStyle(NotchActionStyle(accent: .mint, prominent: true))
                        .disabled(lid.busy || (session.active && !session.automatic) || !validDuration)
                }
                customDuration
            }
            if let message = lid.message {
                Label(message, systemImage: "info.circle").font(.caption).foregroundStyle(.orange)
            }
            if lid.usesInsomnia || lid.hasCompatibleInsomnia == true {
                DisclosureGroup("Insomnia") {
                    VStack(alignment: .leading, spacing: 7) {
                        if lid.usesInsomnia { insomniaBehavior }
                        else {
                            Text("Insomnia est installé. Les nouvelles sessions lancées ici utilisent le moteur Notch.")
                                .foregroundStyle(.secondary)
                        }
                        Button("Ouvrir Insomnia…") { lid.openInsomnia() }.disabled(lid.busy)
                    }
                    .font(.caption)
                    .padding(.vertical, 4)
                }
            }
            DisclosureGroup("Conditions et sécurité") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Avec le moteur Notch, la protection s’arrête à 10 % de batterie ou à température critique. La restauration reste active après avoir quitté Notch.")
                    Text("Posez le Mac sur une surface ventilée avant de fermer le capot.")
                }
                .font(.caption).foregroundStyle(.secondary).padding(.top, 4)
            }
            .font(.caption)
        }
    }

    private var closedLidStatus: String {
        if lid.busy { return "Commande en cours…" }
        if lid.needsRecovery { return "Restauration à effectuer" }
        if lid.active { return lid.verified ? "Protection confirmée par macOS" : "Protection à vérifier" }
        if !lid.available { return "Moteur indisponible" }
        if lid.authorizationAvailable == false { return "Autorisation requise" }
        return "Prêt à démarrer"
    }

    private var validDuration: Bool { selectedMinutes.map { $0.isFinite && (1...1440).contains($0) } ?? true }

    private func durationPicker(unlimited: Bool) -> some View {
        Picker("Durée", selection: $duration) {
            Text("15 min").tag(15.0)
            Text("30 min").tag(30.0)
            Text("1 h").tag(60.0)
            Text("2 h").tag(120.0)
            if unlimited { Text("Illimitée").tag(0.0) }
            Text("Personnalisée").tag(-1.0)
        }
        .frame(width: 170)
    }

    private func stateCard(title: String, detail: String, icon: String, tint: Color, active: Bool, end: Date?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if active {
                if let end {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(end, style: .timer).monospacedDigit().font(.headline)
                        Text("Temps restant").font(.caption2).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Illimitée").font(.caption.weight(.semibold))
                }
            }
        }
        .padding(7)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine)
    }

    private var insomniaBehavior: some View {
        DisclosureGroup("À la fermeture du capot · réglages Insomnia") {
            VStack(alignment: .leading, spacing: 5) {
                Text("Voici les options enregistrées par Insomnia. Leur exécution dépend de la session en cours.")
                    .foregroundStyle(.secondary)
                behaviorRow("Écran et clavier à 0 %", enabled: lid.profile?.darkenDisplayOnLidClose)
                behaviorRow("Son coupé", enabled: lid.profile?.muteOnLidClose)
                behaviorRow("Économie d’énergie", enabled: lid.profile?.lowPowerOnLidClose)
                behaviorRow("Verrouillage de l’écran", enabled: lid.profile?.lockScreenOnLidClose)
                behaviorRow("Suspendre les autres apps", enabled: lid.profile?.freezeAllApps)
                if let apps = lid.profile?.freezeList {
                    Text("Liste de suspension : \(apps.count) app(s), sous réserve des exclusions d’Insomnia.")
                }
                behaviorRow("Codex dans les apps à maintenir actives", enabled: lid.profile?.protectsAgent("com.openai.codex"))
                if let floor = lid.profile?.lowPowerFloor, (0...100).contains(floor) {
                    Text(floor == 0 ? "Économie sur batterie : seuil désactivé" : "Économie sur batterie : sous \(floor) %")
                } else { Text("Seuil d’économie sur batterie : à vérifier") }
                if let floor = lid.profile?.endFloor, (0...100).contains(floor) {
                    Text(floor == 0 ? "Arrêt batterie faible : désactivé" : "Arrêt sur batterie : sous \(floor) %")
                } else { Text("Seuil d’arrêt batterie : à vérifier") }
                behaviorRow("Protection thermique", enabled: lid.profile?.thermalRules)
                Text("À la réouverture ou à l’arrêt, Insomnia restaure les réglages qu’il a modifiés et reprend les apps suspendues. Un verrouillage reste à déverrouiller manuellement.")
                    .foregroundStyle(.secondary)
                Text("Mac ouvert : luminosité et son restent inchangés ; les règles batterie et température peuvent activer l’économie d’énergie. Le Wi-Fi reste géré par macOS.")
                    .foregroundStyle(.secondary)
                if lid.profile == nil {
                    Text("Configuration indisponible. Vérifiez les options dans Insomnia ; aucune valeur par défaut n’est présumée.")
                        .foregroundStyle(.orange)
                }
            }.padding(.top, 4)
        }.font(.caption)
    }

    private func behaviorRow(_ title: String, enabled: Bool?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer(minLength: 8)
            Text(enabled.map { $0 ? "Activé" : "Désactivé" } ?? "À vérifier")
                .foregroundStyle(.secondary)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private var customDuration: some View {
        if duration == -1 {
            HStack {
                Text("Durée personnalisée")
                TextField("Minutes", value: $customMinutes, format: .number.precision(.fractionLength(0)))
                    .textFieldStyle(.roundedBorder).frame(width: 70)
                Text("min · 1 à 1 440")
            }.font(.caption).disabled((session.active && !session.automatic) || lid.active || lid.busy)
        }
    }

}
