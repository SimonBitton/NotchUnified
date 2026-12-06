import AppKit
import Combine

@MainActor final class AgentMonitor: ObservableObject {
    static let shared = AgentMonitor()
    @Published private(set) var events: [AgentEvent] = []
    @Published private(set) var message: String?
    @Published private(set) var codexStatus = "Connexion automatique Codex…"
    private let codexObserver = CodexSessionObserver()
    private var bridgeEvents: [AgentEvent] = []
    private var codexEvents: [AgentEvent] = []
    private var codexPrimed = false
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey: "agents.enabled"); enabled ? start() : stop() } }
    @Published var keepAwake: Bool { didSet { defaults.set(keepAwake, forKey: "agents.keepAwake"); updateAwake() } }
    @Published var showAlerts: Bool { didSet { defaults.set(showAlerts, forKey: "agents.alerts") } }
    @Published var notifyOnCompletion: Bool { didSet { defaults.set(notifyOnCompletion, forKey: "agents.notifyOnCompletion") } }
    @Published private(set) var unread = 0
    @Published private(set) var codexUnread: Set<String>?
    @Published private(set) var readCompletions: [String: Double]
    private let launchDiscussion: (URL, @escaping @MainActor (Bool) -> Void) -> Void
    func roomEvents(_ section: AgentRoomSection, now: Date = Date()) -> [AgentEvent] {
        events.filter { section.contains($0, now: now, readAt: readCompletions[$0.provider + ":" + $0.id].map(Date.init(timeIntervalSince1970:)), codexUnread: codexUnread) }
    }
    func markConsulted(_ event: AgentEvent) {
        guard event.status == .completed else { return }
        let key = event.provider + ":" + event.id
        readCompletions[key] = max(readCompletions[key] ?? 0, event.updatedAt.timeIntervalSince1970)
        readCompletions = readCompletions.filter { $0.value > Date().addingTimeInterval(-604800).timeIntervalSince1970 }
        defaults.set(readCompletions, forKey: "agents.readCompletions")

    }
    func refreshReadState() async {
        let state = await Task.detached(priority: .utility) { CodexReadState.load() }.value
        guard !Task.isCancelled, let state else { return }
        // A transient busy database must not resurrect previously read responses.
        if codexUnread != state { codexUnread = state }
    }
    func openDiscussion(_ event: AgentEvent) {
        if event.provider == "codex", let id = event.threadID, UUID(uuidString: id) != nil,
           let url = URL(string: "codex://threads/" + id) {
            launchDiscussion(url) { [weak self] succeeded in
                guard let self else { return }
                if succeeded { self.message = nil; self.markConsulted(event) }
                else { self.message = "Impossible d’ouvrir cette discussion dans Codex." }
            }
        } else { openProvider(event.provider) }
    }
    @Published private(set) var attention: AgentEvent?
    var onAttention: ((AgentEvent) -> Void)?
    @Published var openOnAttention: Bool { didSet { defaults.set(openOnAttention, forKey: "agents.openOnAttention") } }
    @Published var attentionSound: Bool { didSet { defaults.set(attentionSound, forKey: "agents.attentionSound") } }
    private let defaults: UserDefaults
    private var source: DispatchSourceFileSystemObject?
    private var refreshTask: Task<Void, Never>?
    private var expiryTimer: Timer?
    private var seen = Set<UUID>()
    private var primed = false
    private var alertsStartedAt = Date.distantFuture
    let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AgentEvents", isDirectory: true)
    init(defaults: UserDefaults = .standard, launchDiscussion: @escaping (URL, @escaping @MainActor (Bool) -> Void) -> Void = { url, completion in
        NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            Task { @MainActor in completion(error == nil) }
        }
    }) {
        self.defaults = defaults
        self.launchDiscussion = launchDiscussion
        readCompletions = defaults.dictionary(forKey: "agents.readCompletions") as? [String: Double] ?? [:]
        enabled = defaults.object(forKey: "agents.enabled") as? Bool ?? true
        keepAwake = defaults.bool(forKey: "agents.keepAwake")
        showAlerts = defaults.object(forKey: "agents.alerts") as? Bool ?? true
        notifyOnCompletion = defaults.object(forKey: "agents.notifyOnCompletion") as? Bool ?? true
        openOnAttention = defaults.object(forKey: "agents.openOnAttention") as? Bool ?? true
        attentionSound = defaults.bool(forKey: "agents.attentionSound")
    }
    func start() {
        guard enabled, source == nil else { return }
        alertsStartedAt = Date()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let fd = open(directory.path, O_EVTONLY)
            guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
            source.setEventHandler { [weak self] in Task { @MainActor in self?.reload() } }
            source.setCancelHandler { close(fd) }
            self.source = source
            source.resume()
            codexObserver.onChange = { [weak self] values, status in
                guard let self, self.enabled else { return }
                self.codexStatus = status
                self.codexEvents = values
                self.publish(notify: self.codexPrimed)
                self.codexPrimed = true
            }
            codexObserver.start()
            reload()
        } catch { message = "Impossible d’observer les événements locaux." }
    }
    func stop() {
        source?.cancel(); source = nil
        refreshTask?.cancel(); refreshTask = nil
        expiryTimer?.invalidate(); expiryTimer = nil
        codexObserver.stop(); codexEvents = []; bridgeEvents = []; codexPrimed = false
        codexStatus = "Suivi Codex désactivé"
        events = []; seen = []; primed = false; unread = 0; attention = nil
        AwakeSession.shared.agentActivity = false
    }
    private func reload() {
        refreshTask?.cancel()
        let directory = directory
        refreshTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            let read = Task.detached(priority: .utility) { () -> [AgentEvent] in
                let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])) ?? []
                return urls.prefix(512).compactMap { url -> AgentEvent? in
                    guard url.pathExtension == "json", let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
                          info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? 16385) <= 16384,
                          let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
                          (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
                          ((attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0o777) & 0o022 == 0,
                          let data = try? Data(contentsOf: url) else { return nil }
                    return AgentEvent.decode(data)
                }.sorted { $0.updatedAt > $1.updatedAt }.prefix(128).map { $0 }
            }
            let values = await read.value
            guard !Task.isCancelled, let self, self.enabled else { return }
            self.bridgeEvents = values
            self.publish(notify: self.primed)
            self.primed = true
            self.message = nil
        }
    }
    func verifyCodex() {
        guard enabled else { return }
        codexObserver.start()
        codexObserver.reload()
    }
    private func publish(notify: Bool) {
        var merged = Dictionary(bridgeEvents.map { ($0.id, $0) }, uniquingKeysWith: { a, b in a.updatedAt > b.updatedAt ? a : b })
        // Native Codex metadata takes precedence over its optional legacy notify hook.
        for event in codexEvents { merged[event.id] = event }
        let values = merged.values.sorted { $0.updatedAt > $1.updatedAt }.prefix(128).map { $0 }
        let alertable = values.filter { AgentAlertPolicy.canAlert($0, since: alertsStartedAt) }
        let requests = notify && showAlerts ? AgentAttentionPolicy.requests(previous: events, current: alertable) : []
        
        // Send macOS notifications for completed tasks
        if notify && notifyOnCompletion {
            let completed = alertable.filter { !seen.contains($0.eventID) && $0.status == .completed }
            for event in completed {
                sendCompletionNotification(event)
            }
        }
        
        if notify && showAlerts {
            unread = min(99, unread + alertable.filter { !seen.contains($0.eventID) && [.completed, .waiting, .failed].contains($0.status) }.count)
        }
        seen = Set(values.map(\.eventID)); events = values
        if let attention, !values.contains(where: { $0.id == attention.id && $0.status == .waiting && $0.isLive(at: Date()) }) {
            self.attention = nil
        }
        if let request = requests.first {
            attention = request
            if attentionSound { NSSound(named: "Glass")?.play() }
            if openOnAttention { onAttention?(request) }
        }
        updateAwake()
    }
    
    private func sendCompletionNotification(_ event: AgentEvent) {
        let notification = NSUserNotification()
        notification.title = "\(event.providerName) · \(event.project)"
        notification.subtitle = "Tour terminé"
        notification.informativeText = "Cliquez pour ouvrir l'agent"
        notification.soundName = NSUserNotificationDefaultSoundName
        notification.deliveryDate = Date()
        NSUserNotificationCenter.default.deliver(notification)
    }
    func acknowledge() { unread = 0 }
    func dismissAttention() { attention = nil }
    func reconcilePower() { updateAwake() }
    private func updateAwake() {
        let live = enabled && keepAwake && !LidAwakeSession.shared.active && !LidAwakeSession.shared.busy && events.contains { $0.isLive(at: Date()) && $0.status == .working }
        AwakeSession.shared.agentActivity = live
        expiryTimer?.invalidate(); expiryTimer = nil
        if live {
            let timer = Timer(timeInterval: 30, repeats: true) { [weak self] _ in Task { @MainActor in self?.updateAwake() } }
            expiryTimer = timer; RunLoop.main.add(timer, forMode: .common)
        }
    }
    func openProvider(_ provider: String) {
        if let app = AgentApplicationRegistry.load().first(where: { $0.id == provider }) {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) ?? (FileManager.default.fileExists(atPath: app.path) ? URL(fileURLWithPath: app.path) : nil) else { message = "Application déplacée ou supprimée : ajoutez-la à nouveau."; return }
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if provider == "opencode", let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "ai.opencode.desktop") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()); return
        }
        let bundle = provider == "cursor" ? "com.todesktop.230313mzl4w4u92" : provider == "codex" ? "com.openai.codex" : "com.apple.Terminal"
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
            message = "Application source introuvable. Ouvrez votre agent depuis son terminal."; return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            if error != nil { Task { @MainActor in self?.message = "Impossible d’ouvrir l’application source." } }
        }
    }
}
