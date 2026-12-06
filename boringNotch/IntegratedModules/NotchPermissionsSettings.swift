import AppKit
import AVFoundation
import EventKit
import Speech
import SwiftUI
import UserNotifications

struct NotchPermissionsSettings: View {
    enum Access: String, CaseIterable, Identifiable {
        case camera, microphone, speech, calendar, reminders, accessibility, capture, notifications

        var id: Self { self }

        var title: String {
            switch self {
            case .camera: "Caméra"
            case .microphone: "Microphone"
            case .speech: "Reconnaissance vocale"
            case .calendar: "Calendrier"
            case .reminders: "Rappels"
            case .accessibility: "Accessibilité"
            case .capture: "Capture d’écran"
            case .notifications: "Notifications"
            }
        }

        var symbol: String {
            switch self {
            case .camera: "web.camera"
            case .microphone: "mic"
            case .speech: "waveform"
            case .calendar: "calendar"
            case .reminders: "checklist"
            case .accessibility: "accessibility"
            case .capture: "macwindow"
            case .notifications: "bell"
            }
        }

        var purpose: String {
            switch self {
            case .camera: "Afficher le miroir dans la notch."
            case .microphone: "Écouter la voix dans le téléprompteur."
            case .speech: "Suivre les mots dans le téléprompteur."
            case .calendar: "Lire vos événements."
            case .reminders: "Lire et modifier vos rappels."
            case .accessibility: "Afficher les indicateurs système et ouvrir les menus des icônes rangées."
            case .capture: "Afficher les vraies images des icônes rangées."
            case .notifications: "Recevoir les alertes macOS de Notch."
            }
        }

        var privacyPane: String {
            switch self {
            case .camera: "Privacy_Camera"
            case .microphone: "Privacy_Microphone"
            case .speech: "Privacy_SpeechRecognition"
            case .calendar: "Privacy_Calendars"
            case .reminders: "Privacy_Reminders"
            case .accessibility: "Privacy_Accessibility"
            case .capture: "Privacy_ScreenCapture"
            case .notifications: ""
            }
        }

        func status() async -> AccessStatus {
            switch self {
            case .camera, .microphone:
                switch AVCaptureDevice.authorizationStatus(for: self == .camera ? .video : .audio) {
                case .authorized: .granted
                case .notDetermined: .undecided
                case .denied: .denied
                case .restricted: .restricted
                @unknown default: .unknown
                }
            case .speech:
                switch SFSpeechRecognizer.authorizationStatus() {
                case .authorized: .granted
                case .notDetermined: .undecided
                case .denied: .denied
                case .restricted: .restricted
                @unknown default: .unknown
                }
            case .calendar, .reminders:
                switch EKEventStore.authorizationStatus(for: self == .calendar ? .event : .reminder) {
                case .fullAccess: .granted
                case .writeOnly: .limited
                case .notDetermined: .undecided
                case .denied: .denied
                case .restricted: .restricted
                default: .unknown
                }
            case .accessibility: NUMenuPermissions.hasAccessibility ? .granted : .needsSettings
            case .capture: NUMenuPermissions.hasScreenRecording ? .granted : .needsSettings
            case .notifications:
                switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
                case .authorized: .granted
                case .provisional, .ephemeral: .limited
                case .notDetermined: .undecided
                case .denied: .denied
                @unknown default: .unknown
                }
            }
        }

        @MainActor
        func request() async throws {
            switch self {
            case .camera, .microphone:
                _ = await AVCaptureDevice.requestAccess(for: self == .camera ? .video : .audio)
            case .speech:
                _ = await withCheckedContinuation { continuation in
                    SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
                }
            case .calendar:
                _ = try await EKEventStore().requestFullAccessToEvents()
            case .reminders:
                _ = try await EKEventStore().requestFullAccessToReminders()
            case .accessibility:
                NUMenuPermissions.requestAccessibility()
            case .capture:
                NUMenuPermissions.requestScreenRecording()
            case .notifications:
                _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            }
        }

        @MainActor
        func openSettings() {
            let path = self == .notifications
                ? "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                : "x-apple.systempreferences:com.apple.preference.security?\(privacyPane)"
            if let url = URL(string: path) { NSWorkspace.shared.open(url) }
        }
    }

    enum AccessStatus {
        case granted, undecided, denied, restricted, limited, needsSettings, unknown

        var label: String {
            switch self {
            case .granted: "Autorisé"
            case .undecided, .needsSettings: "À autoriser"
            case .denied: "Refusé"
            case .restricted: "Restreint"
            case .limited: "Limité"
            case .unknown: "À vérifier"
            }
        }

        var symbol: String { self == .granted ? "checkmark.circle.fill" : "circle.dashed" }
    }

    @ObservedObject private var lid = LidAwakeSession.shared
    @State private var states: [Access: AccessStatus] = [:]
    @State private var requesting: Access?
    @State private var refreshID = UUID()

    var body: some View {
        Form {
            Section {
                Text("Choisissez les accès dont vous avez besoin. Pour ajouter Notch manuellement, utilisez le bouton + dans le panneau macOS, puis sélectionnez Notch dans Applications.")
                    .foregroundStyle(.secondary)
                Button("Actualiser les autorisations") { refreshID = UUID() }
                Text("État réel actualisé chaque seconde pendant l’ouverture de cette page.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Caméra et voix") {
                permissionRow(.camera)
                permissionRow(.microphone)
                permissionRow(.speech)
            }
            Section("Calendrier et rappels") {
                permissionRow(.calendar)
                permissionRow(.reminders)
            }
            Section("Barre des menus et alertes") {
                permissionRow(.accessibility)
                permissionRow(.capture)
                permissionRow(.notifications)
            }
            Section("Application autorisée") {
                LabeledContent("Identifiant", value: Bundle.main.bundleIdentifier ?? "Indisponible")
                Text(Bundle.main.bundleURL.path).font(.caption).textSelection(.enabled)
                Text(NotchPermissionDiagnostics.identitySummary)
                    .font(.caption).foregroundStyle(.secondary)
                let otherInstances = NotchPermissionDiagnostics.otherInstances
                if !otherInstances.isEmpty {
                    Label("Une autre instance de Notch fonctionne.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    ForEach(otherInstances, id: \.processIdentifier) { app in
                        Text(app.bundleURL?.path ?? "Chemin inconnu").font(.caption)
                    }
                }
            }
            Section("Anti-veille capot fermé") {
                LabeledContent("Autorisation du moteur Notch", value: powerStatus)
                Text("La configuration macOS est nécessaire pour les nouvelles sessions capot fermé.")
                    .font(.caption).foregroundStyle(.secondary)
                if lid.available && !lid.usesInsomnia && lid.authorizationAvailable != true {
                    Button("Configurer l’autorisation…") { PowerGuardInstaller.openAuthorization() }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Autorisations")
        .task(id: refreshID) {
            // SwiftUI cancels this task when this page disappears. The native
            // window can also close while its content stays mounted.
            while !Task.isCancelled {
                guard SettingsWindowController.shared.window?.isVisible == true,
                      SettingsWindowController.shared.window?.isMiniaturized == false else { return }
                for access in Access.allCases {
                    let state = await access.status()
                    guard !Task.isCancelled else { return }
                    states[access] = state
                }
                NotchPermissionDiagnostics.writeReport(states.reduce(into: [:]) { $0[$1.key.rawValue] = $1.value.label })
                await lid.refreshAuthorization()
                do { try await Task.sleep(for: .seconds(1)) }
                catch { return }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { event in
            if (event.object as? NSWindow)?.identifier?.rawValue == "BoringNotchSettingsWindow" {
                refreshID = UUID()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .notchSettingsShown)) { _ in
            refreshID = UUID()
        }

        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshID = UUID()
        }
    }

    private var powerStatus: String {
        if lid.usesInsomnia { return "Session Insomnia en cours" }
        if !lid.available { return "Moteur indisponible" }
        guard let available = lid.authorizationAvailable else { return "À vérifier" }
        return available ? "Configurée" : "À configurer"
    }

    private func permissionRow(_ access: Access) -> some View {
        let status = states[access]
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label(access.title, systemImage: access.symbol)
                Spacer(minLength: 8)
                if let status {
                    Label(status.label, systemImage: status.symbol)
                        .font(.caption)
                        .foregroundStyle(status == .granted ? Color.green : Color.secondary)
                } else {
                    ProgressView().controlSize(.small).accessibilityLabel("Vérification")
                }
                if status == .undecided || status == .needsSettings {
                    Button("Autoriser…") { request(access) }.disabled(requesting != nil)
                        .accessibilityLabel("Autoriser \(access.title)")
                }
                Button("Réglages macOS…") { access.openSettings() }
                    .accessibilityLabel("Réglages macOS pour \(access.title)")
            }
            Text(access.purpose).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }

    private func request(_ access: Access) {
        requesting = access
        Task { @MainActor in
            defer { requesting = nil }
            do { try await access.request() }
            catch { access.openSettings() }
            let updated = await access.status()
            states[access] = updated
            if updated == .needsSettings { access.openSettings() }
        }
    }
}
