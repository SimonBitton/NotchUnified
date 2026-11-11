import AppKit
import SwiftUI
import Combine

@MainActor
final class AIActionMonitor: ObservableObject {
    static let shared = AIActionMonitor()
    @Published private(set) var pending: [AIEvent] = []
    @Published private(set) var connections: [String: Date] = [:]
    @Published var status = ""
    @Published private(set) var requestFocus = 0
    @Published var popupsEnabled: Bool = UserDefaults.standard.object(forKey: "aiPopupsEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(popupsEnabled, forKey: "aiPopupsEnabled") }
    }
    @Published var soundEnabled: Bool = UserDefaults.standard.bool(forKey: "aiSoundEnabled") {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: "aiSoundEnabled") }
    }
    private var reducer = AIRequestReducer()
    private var timer: Timer?
    private var toast: NSPanel?
    private var toastID: String?
    private var hideTask: Task<Void, Never>?
    private var helperTask: Process?
    private var sleeping = false
    private let fm = FileManager.default

    func start() {
        guard timer == nil else { return }
        do {
            try fm.createDirectory(at: AIEvent.directory.appendingPathComponent("inbox"), withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            if let data = try? Data(contentsOf: AIEvent.directory.appendingPathComponent("pending.json")),
               let events = try? JSONDecoder().decode([AIEvent].self, from: data) {
                for event in events.reversed() {
                    if let checked = try? AIEvent.decode(JSONEncoder().encode(event)) { _ = reducer.apply(checked) }
                }
                reducer.expire()
                pending = reducer.pending
            }
            poll()
            timer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.poll() }
            }
        } catch { status = "Impossible de lire les alertes : \(error.localizedDescription)" }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func willSleep() { sleeping = true; hidePopup() }
    @objc private func didWake() { sleeping = false }

    func stop() {
        timer?.invalidate(); timer = nil
        hidePopup()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func poll() {
        let inbox = AIEvent.directory.appendingPathComponent("inbox")
        guard let files = try? fm.contentsOfDirectory(at: inbox, includingPropertiesForKeys: [.fileSizeKey, .isSymbolicLinkKey]) else { return }
        var latest: AIEvent?
        for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }).prefix(100) {
            defer { try? fm.removeItem(at: file) }
            guard let resource = try? file.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey]),
                  resource.isSymbolicLink != true, (resource.fileSize ?? Int.max) < 16384,
                  let data = try? Data(contentsOf: file), let event = try? AIEvent.decode(data) else { continue }
            connections["\(event.provider.label) · \(event.source == "browser" ? "web" : event.source == "test" ? "test" : "terminal")"] = event.createdAt
            if reducer.apply(event) { latest = event }
        }
        reducer.expire()
        if pending != reducer.pending {
            pending = reducer.pending
            save()
        }
        if let id = toastID, !pending.contains(where: { $0.id == id }) { hidePopup() }
        if let latest, popupsEnabled, !sleeping { showPopup(latest) }
    }

    private func save() {
        do {
            let url = AIEvent.directory.appendingPathComponent("pending.json")
            try JSONEncoder().encode(pending.filter { $0.source != "test" }).write(to: url, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { status = "Les demandes restent visibles, mais leur enregistrement a échoué." }
    }

    func dismiss(_ event: AIEvent) {
        reducer.dismiss(event.id); pending = reducer.pending; save()
        if toastID == event.id { hidePopup() }
    }

    func showRequests() {
        hidePopup()
        requestFocus &+= 1
        UnifiedModuleHost.shared.show(.ai)
    }

    func open(_ event: AIEvent) {
        hidePopup()
        if let url = event.safeURL { NSWorkspace.shared.open(url) }
        else if event.provider == .codex {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.openai.codex") {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
        } else if let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") {
            NSWorkspace.shared.openApplication(at: terminal, configuration: NSWorkspace.OpenConfiguration())
        }
        // Opening is not approval: the request remains until an event resolves it or the user dismisses it.
    }

    func showTest() {
        let event = AIEvent(id: UUID().uuidString, provider: .codex, session: "notch-test", state: .attention,
                            title: "Test · ton action est attendue", message: "Le pop-up fonctionne. Ouvre l’onglet IA ou ferme cet exemple.",
                            createdAt: Date(), source: "test")
        _ = reducer.apply(event); pending = reducer.pending
        showPopup(event)
    }

    private func showPopup(_ event: AIEvent) {
        hidePopup()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 148),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.sharingType = .none
        panel.contentView = NSHostingView(rootView: AIPopupView(event: event, monitor: self).preferredColorScheme(.dark))
        let frame = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: frame.midX - 180, y: frame.maxY - 160))
        toast = panel; toastID = event.id
        panel.orderFrontRegardless()
        if soundEnabled { NSSound(named: "Glass")?.play() }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled else { return }
            self?.hidePopup()
        }
    }

    func hidePopup() {
        hideTask?.cancel(); hideTask = nil
        toast?.orderOut(nil); toast = nil; toastID = nil
    }

    func runSetup(_ mode: String) {
        guard helperTask == nil, let helper = Bundle.main.url(forResource: "notch-ai-bridge", withExtension: nil) else {
            status = "Le connecteur est indisponible ou une installation est déjà en cours."; return
        }
        let process = Process()
        process.executableURL = helper
        process.arguments = [mode, Bundle.main.bundleURL.path]
        let output = Pipe(); process.standardOutput = output; process.standardError = output
        process.terminationHandler = { [weak self] process in
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8) ?? "Installation terminée."
            Task { @MainActor in self?.helperTask = nil; self?.status = String(message.prefix(800)) }
        }
        do { helperTask = process; try process.run(); status = "Connexion en cours…" }
        catch { helperTask = nil; status = error.localizedDescription }
    }

    func revealBrowserConnector() {
        guard let folder = Bundle.main.url(forResource: "BrowserBridge", withExtension: nil) else { return }
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder.path)
        status = "Dans Chrome → Extensions, active le mode développeur, puis « Charger l’extension non empaquetée » et sélectionne ce dossier."
    }
}
