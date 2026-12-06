import Foundation
import SwiftUI
import Combine
import UserNotifications

extension AgentSession {
    var accentColor: Color { events.first?.tint ?? .cyan }
    var stateColor: Color {
        switch state {
        case .failed: return .red
        case .waitingInput, .waitingPermission: return .orange
        case .completed: return .mint
        case .idle, .disconnected: return .secondary
        default: return .cyan
        }
    }
    var iconSymbol: String { events.first?.providerSymbol ?? "terminal" }
}

@MainActor protocol AgentProvider: AnyObject {
    var providerId: String { get }
    var displayName: String { get }
    var iconSymbol: String { get }
    var isInstalled: Bool { get }
    var isConnected: Bool { get }
    var limitation: String { get }
    func hooksInstalled() -> Bool
}

@MainActor final class AgentSessionManager: ObservableObject {
    static let shared = AgentSessionManager()
    @Published private(set) var sessions: [AgentSession] = []
    @Published private(set) var isEnabled: Bool
    @Published private(set) var statusMessage: String?
    @Published private(set) var revision = 0
    private let registry = AgentRegistry()
    private let server = AgentLocalServer()
    private var observation: AnyCancellable?
    private var socketEvents: [String: AgentEvent] = [:]
    private var started = false
    private var generation = 0
    private var startTime = Date.distantFuture
    private var alerted = Set<String>()
    private var expiryTimer: Timer?
    private var saveTask: Task<Void, Never>?
    private var providers: [String: any AgentProvider] = [:]
    let defaults: UserDefaults
    private init() {
        defaults = .standard
        isEnabled = defaults.object(forKey: "aiAgents.enabled") as? Bool ?? true
        for provider in [CodexProvider.shared, ClaudeCodeProvider.shared, CursorProvider.shared, OpenCodeProvider.shared, GeminiCLIProvider.shared, CopilotCLIProvider.shared] as [BaseMonitorProvider] {
            providers[provider.providerId] = provider
        }
    }
    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled; defaults.set(enabled, forKey: "aiAgents.enabled")
        enabled ? start() : stop()
    }
    func providerEnabled(_ id: String) -> Bool { defaults.object(forKey: "aiAgents.provider.\(id)") as? Bool ?? true }
    func setProvider(_ id: String, enabled: Bool) {
        defaults.set(enabled, forKey: "aiAgents.provider.\(id)")
        if !enabled {
            registry.remove(provider: id); socketEvents = socketEvents.filter { $0.value.provider != id }
            PermissionManager.shared.cancel(provider: id)
        }
        revision += 1
        refresh()
    }
    func start() {
        guard isEnabled, !started else { return }
        started = true; generation += 1
        let token = generation
        startTime = Date(); alerted = []
        if keepHistory { registry.restore(SessionHistory.load().filter { providerEnabled($0.provider) }) }
        do {
            try server.start { [weak self] message, reply in
                Task { @MainActor in
                    guard let self, self.started, self.generation == token, self.providerEnabled(message.event.provider) else { reply(.init(decision: .ask)); return }
                    if message.cancelled { PermissionManager.shared.markResolved(message.event.eventID); return }
                    self.receive(message, reply: reply)
                }
            }
            statusMessage = "IPC local actif · aucune connexion réseau"
        } catch { statusMessage = "IPC indisponible : \(error.localizedDescription) · monitoring existant conservé" }
        observation = AgentMonitor.shared.$events.sink { [weak self] events in
            // Published emits before AgentMonitor.events is assigned; use the delivered snapshot.
            self?.ingest(events)
        }
        AgentMonitor.shared.start()
        NotificationManager.shared.start()
        refresh()
    }
    func stop() {
        started = false; generation += 1
        observation = nil; expiryTimer?.invalidate(); expiryTimer = nil
        server.stop(); PermissionManager.shared.stop()
        saveTask?.cancel(); saveTask = nil
        registry.clear(); sessions = []; socketEvents = [:]
        statusMessage = "AI Agents désactivé · le suivi historique Agents locaux conserve son réglage indépendant"
    }
    private func receive(_ message: AgentWireMessage, reply: @escaping @Sendable (AgentWireReply) -> Void) {
        let event = message.event
        socketEvents[event.provider + ":" + event.id] = event
        if let payload = message.permission {
            PermissionManager.shared.ingest(event: event, payload: payload, reply: reply)
        } else {
            if [.completed, .failed, .disconnected].contains(event.agentState) {
                PermissionManager.shared.cancel(session: event.provider + ":" + event.id)
            }
            reply(.init(decision: .ask))
        }
        ingest([event]); refresh()
    }
    private func ingest(_ events: [AgentEvent]) {
        guard started else { return }
        for event in events where providerEnabled(event.provider) {
            // Legacy files cannot inject control requests. Only the authenticated live socket owns replies.
            registry.ingest(event)
            if event.provider == "codex" || !socketEvents.values.contains(where: { $0.id == event.id && $0.updatedAt > event.updatedAt }) {
                alert(event)
            }
        }
        publish()
    }
    func refresh(expire: Bool = false) {
        guard started else { return }
        registry.trim()
        socketEvents = socketEvents.filter { Date().timeIntervalSince($0.value.updatedAt) < 86400 }
        if expire {
            for session in sessions where session.state == .disconnected && session.events.first?.agentState.isActive == true {
                if let event = session.events.first { alert(event, disconnected: true) }
            }
        }
        publish()
    }
    private func publish() {
        let current = registry.sessions
        if sessions != current { sessions = current; scheduleSave() }
        revision += 1
        scheduleExpiry()
    }
    private func scheduleExpiry() {
        expiryTimer?.invalidate(); expiryTimer = nil
        let now = Date()
        let dates = sessions.map { session -> Date in
            let expiry = session.updatedAt.addingTimeInterval(600)
            return session.events.first?.agentState.isActive == true && expiry > now ? expiry : session.updatedAt.addingTimeInterval(86400)
        }
        guard let next = dates.min() else { return }
        let timer = Timer(timeInterval: max(0.1, next.timeIntervalSinceNow + 0.05), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh(expire: true) }
        }
        expiryTimer = timer; RunLoop.main.add(timer, forMode: .common)
    }
    private func alert(_ event: AgentEvent, disconnected: Bool = false) {
        guard AgentAlertPolicy.canAlert(event, since: startTime) else { return }
        // Legacy completion notifications remain owned by AgentMonitor, avoiding double delivery.
        if event.status == .completed && AgentMonitor.shared.notifyOnCompletion && !socketEvents.values.contains(where: { $0.eventID == event.eventID }) { return }
        let key = disconnected ? "disconnection" : event.agentState.rawValue
        guard defaults.object(forKey: "aiAgents.notify.\(key)") as? Bool ?? true else { return }
        let id = event.eventID.uuidString + ":" + key
        guard alerted.insert(id).inserted else { return }
        if alerted.count > 4096 { alerted.removeAll(keepingCapacity: true) }
        NotificationManager.shared.notify(event, disconnected: disconnected)
    }
    func agentProvider(for id: String) -> (any AgentProvider)? { providers[id] }
    var allProviders: [any AgentProvider] { providers.values.sorted { $0.displayName < $1.displayName } }
    var activeSessions: [AgentSession] { sessions.filter(\.isActive) }
    var attentionSessions: [AgentSession] { sessions.filter(\.requiresAttention) }
    var activeCount: Int { activeSessions.count }
    var pendingPermissionCount: Int { PermissionManager.shared.pending.count }
    func session(id: String) -> AgentSession? { sessions.first { $0.id == id } }
    func openProvider(_ id: String) { AgentMonitor.shared.openProvider(id) }
    func openSession(_ id: String) {
        if let event = session(id: id)?.events.first { AgentMonitor.shared.openDiscussion(event) }
    }
    var keepHistory: Bool { defaults.bool(forKey: "aiAgents.keepHistory") }
    func setHistory(_ enabled: Bool) {
        defaults.set(enabled, forKey: "aiAgents.keepHistory")
        if enabled { scheduleSave() } else { saveTask?.cancel(); SessionHistory.clear() }
    }
    func clearHistory() {
        saveTask?.cancel(); SessionHistory.clear(); registry.clear(); socketEvents = [:]; sessions = []
    }
    private func scheduleSave() {
        guard keepHistory else { return }
        saveTask?.cancel()
        let values = sessions
        saveTask = Task {
            do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            guard !Task.isCancelled, self.keepHistory else { return }
            SessionHistory.save(values)
        }
    }
}

@MainActor final class NotificationManager {
    static let shared = NotificationManager()
    func start() { UNUserNotificationCenter.current().delegate = NotificationDelegate.shared }
    func notify(_ event: AgentEvent, disconnected: Bool) {
        let title: String
        if disconnected { title = "Agent sans nouvelles" }
        else {
            switch event.agentState {
            case .completed: title = "Tour terminé"
            case .failed: title = "Erreur d’agent"
            case .waitingPermission: title = "Autorisation requise"
            case .waitingInput: title = "Question de l’agent"
            case .disconnected: title = "Session terminée"
            default: return
            }
        }
        let content = UNMutableNotificationContent()
        content.title = title; content.body = event.providerName + " · " + event.project
        // Passive delivery follows Focus; no time-sensitive/critical entitlement or bypass.
        content.interruptionLevel = .passive
        content.userInfo = ["sessionId": event.provider + ":" + event.id]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ai-\(event.eventID)-\(disconnected)", content: content, trigger: nil)) { _ in }
    }
}
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        if let id = response.notification.request.content.userInfo["sessionId"] as? String {
            Task { @MainActor in AgentSessionManager.shared.openSession(id) }
        }
        completionHandler()
    }
}
