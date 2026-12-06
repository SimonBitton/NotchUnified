import Foundation

// No real power session or agent application is started by these checks.
@MainActor final class AwakeSession {
    static let shared = AwakeSession()
    var agentActivity = false
}
@MainActor final class LidAwakeSession {
    static let shared = LidAwakeSession()
    var active = false
    var busy = false
}
extension AgentEvent { var providerName: String { provider } }

@main struct AgentInboxChecks {
    @MainActor static func main() {
        let suite = "Notch.AgentInboxChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var callback: (@MainActor (Bool) -> Void)?
        var target: URL?
        let monitor = AgentMonitor(defaults: defaults) { url, result in
            target = url; callback = result
        }
        let now = Date(), thread = UUID().uuidString.lowercased()
        let response = AgentEvent(id: "discussion", provider: "codex", project: "Test", status: .completed, updatedAt: now, threadID: thread, eventID: UUID())
        let nextDay = now.addingTimeInterval(24 * 60 * 60)
        precondition(AgentRoomSection.unread.contains(response, now: nextDay.addingTimeInterval(-1), readAt: nil, codexUnread: [thread]))
        precondition(!AgentRoomSection.unread.contains(response, now: nextDay, readAt: nil, codexUnread: [thread]))
        precondition(!AgentRoomSection.unread.contains(response, now: nextDay.addingTimeInterval(1), readAt: nil, codexUnread: nil))
        precondition(!AgentRoomSection.allCases.contains { $0.rawValue == "Sessions" })
        let key = response.provider + ":" + response.id
        let working = AgentEvent(id: response.id, provider: response.provider, project: response.project, status: .working, updatedAt: now, threadID: thread, eventID: UUID())
        monitor.openDiscussion(working)
        callback?(true)
        precondition(monitor.readCompletions[key] == nil, "Opening an active discussion must not acknowledge a future reply")
        monitor.openDiscussion(response)
        precondition(target?.absoluteString == "codex://threads/" + thread)
        precondition(monitor.readCompletions[key] == nil, "Do not acknowledge before the opening succeeds")
        callback?(false)
        precondition(monitor.readCompletions[key] == nil && monitor.message != nil, "An opening failure must leave the reply unread")
        monitor.openDiscussion(response)
        callback?(true)
        precondition(monitor.readCompletions[key] == now.timeIntervalSince1970 && monitor.message == nil)
        let readAt = Date(timeIntervalSince1970: monitor.readCompletions[key]!)
        precondition(!AgentRoomSection.unread.contains(response, now: now, readAt: readAt, codexUnread: [thread]), "A stale client flag must not resurrect the opened response")
        // Foundation Date loses sub-microsecond precision through epoch persistence.
        for offset in 0..<128 {
            let time = now.addingTimeInterval(Double(offset) * 0.000123)
            let sample = AgentEvent(id: response.id, provider: response.provider, project: response.project, status: .completed, updatedAt: time, threadID: thread, eventID: UUID())
            let restored = Date(timeIntervalSince1970: time.timeIntervalSince1970)
            precondition(!AgentRoomSection.unread.contains(sample, now: time, readAt: restored, codexUnread: [thread]), "Persisted dates must acknowledge the same response without rounding errors")
        }
        let restarted = AgentMonitor(defaults: defaults) { _, _ in preconditionFailure("No application should be opened on initialization") }
        precondition(restarted.readCompletions[key] == monitor.readCompletions[key], "Acknowledgement must survive a relaunch")
        let next = AgentEvent(id: response.id, provider: response.provider, project: response.project, status: .completed, updatedAt: now.addingTimeInterval(10), threadID: thread, eventID: UUID())
        precondition(AgentRoomSection.unread.contains(next, now: next.updatedAt, readAt: readAt, codexUnread: [thread]), "A later reply in the same discussion must be unread")
        monitor.markConsulted(next)
        callback?(true) // A delayed callback from the previous reply must not overwrite this receipt.
        precondition(monitor.readCompletions[key] == next.updatedAt.timeIntervalSince1970)
        print("PASS: targeted discussion opening, failure preservation, stale native flags, persistent consultation, new replies, delayed callbacks and 24-hour expiry")
    }
}
