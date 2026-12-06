import Foundation
import Combine

struct PermissionRequest: Identifiable, Equatable {
    let id: UUID
    let sessionId: String
    let provider: String
    let project: String
    let payload: AgentPermissionPayload
    let expiresAt: Date
}

/// Live replies only: a restored event can never become an actionable permission.
@MainActor final class PermissionManager: ObservableObject {
    static let shared = PermissionManager()
    @Published private(set) var pending: [PermissionRequest] = []
    private var replies: [UUID: @Sendable (AgentWireReply) -> Void] = [:]
    private var timers: [UUID: Timer] = [:]
    private var resolved = Set<UUID>()
    func ingest(event: AgentEvent, payload: AgentPermissionPayload, reply: @escaping @Sendable (AgentWireReply) -> Void) {
        guard event.provider == "claude", event.agentState == .waitingPermission, payload.isValid,
              pending.count < 16, !resolved.contains(event.eventID), replies[event.eventID] == nil else {
            reply(.init(decision: .ask)); return
        }
        let expiry = event.updatedAt.addingTimeInterval(110)
        guard expiry > Date() else { reply(.init(decision: .ask)); return }
        let request = PermissionRequest(id: event.eventID, sessionId: event.provider + ":" + event.id, provider: event.provider, project: event.project, payload: payload, expiresAt: expiry)
        pending.append(request); replies[event.eventID] = reply
        let timer = Timer(timeInterval: expiry.timeIntervalSinceNow, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.respond(to: event.eventID, decision: .ask) }
        }
        timers[event.eventID] = timer; RunLoop.main.add(timer, forMode: .common)
    }
    @discardableResult func respond(to id: UUID, decision: PermissionDecision, answers: [String: [String]]? = nil) -> Bool {
        guard let request = pending.first(where: { $0.id == id }), let callback = replies[id] else { return false }
        guard decision != .allow || request.expiresAt > Date() else { markResolved(id); return false }
        if decision == .allow, !request.payload.questions.isEmpty {
            guard let answers, request.payload.accepts(answers) else { return false }
        } else if answers != nil { return false }
        remove(id); callback(.init(decision: decision, answers: answers)); return true
    }
    private func remove(_ id: UUID) {
        pending.removeAll { $0.id == id }; replies[id] = nil
        timers[id]?.invalidate(); timers[id] = nil
        resolved.insert(id)
        if resolved.count > 1024 { resolved = Set(resolved.prefix(512)) }
    }
    func markResolved(_ id: UUID) {
        let callback = replies[id]; remove(id); callback?(.init(decision: .ask))
    }
    func cancel(session: String) { for request in pending.filter({ $0.sessionId == session }) { markResolved(request.id) } }
    func cancel(provider: String) { for request in pending.filter({ $0.provider == provider }) { markResolved(request.id) } }
    func stop() { for request in pending { markResolved(request.id) }; resolved = [] }
}

/// Backups fail closed; restore is a separate reviewed plan in HookManager.
enum ConfigurationBackup {
    static func backup(_ url: URL, root: URL) throws -> URL? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let data = try HookConfiguration.read(url)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let target = root.appendingPathComponent(url.lastPathComponent + "." + UUID().uuidString + ".bak")
        try data!.write(to: target, options: .withoutOverwriting)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        return target
    }
}
