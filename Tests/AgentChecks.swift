import Foundation

@main struct AgentChecks {
    @MainActor static func main() async throws {
        let now = Date()
        let event = AgentEvent(id: "test", provider: "claude", project: "Projet", status: .working, updatedAt: now, eventID: UUID())
        let finished = AgentEvent(id: "previous", provider: "codex", project: "Projet", status: .completed, updatedAt: now, eventID: UUID())
        let current = AgentEvent(id: "current", provider: "codex", project: "Projet", status: .working, updatedAt: now, eventID: UUID())
        precondition(AgentActivityPresentation.visible([finished, current], history: false, now: now) == [current])
        precondition(AgentActivityPresentation.visible([finished, current], history: true, now: now) == [finished, current])
        precondition(AgentActivityPresentation.visible([current], history: false, now: now.addingTimeInterval(600)).isEmpty)
        precondition(AgentRoomSection.working.contains(current, now: now, readAt: nil, codexUnread: nil))
        precondition(!AgentRoomSection.working.contains(finished, now: now, readAt: nil, codexUnread: nil))
        precondition(AgentRoomSection.unread.contains(finished, now: now, readAt: nil, codexUnread: nil))
        precondition(!AgentRoomSection.unread.contains(finished, now: now, readAt: now, codexUnread: nil))
        precondition(AgentRoomSection.unread.contains(finished, now: now, readAt: now.addingTimeInterval(-1), codexUnread: nil))
        precondition(AgentRoomSection.attention.contains(current, now: now.addingTimeInterval(601), readAt: nil, codexUnread: nil))
        let thread = UUID().uuidString
        var native = finished; native.threadID = thread
        precondition(AgentRoomSection.unread.contains(native, now: now, readAt: nil, codexUnread: [thread]))
        precondition(!AgentRoomSection.unread.contains(native, now: now, readAt: nil, codexUnread: []))
        // Regression: a delayed native unread bit must not override a successful opening.
        precondition(!AgentRoomSection.unread.contains(native, now: now, readAt: now, codexUnread: [thread]))
        // Regression: read state survives an unavailable database, but a new reply is unread.
        precondition(!AgentRoomSection.unread.contains(native, now: now, readAt: now, codexUnread: nil))
        precondition(AgentRoomSection.unread.contains(native, now: now, readAt: now.addingTimeInterval(-1), codexUnread: [thread]))
        precondition(AgentRoomSection.unread.contains(native, now: now, readAt: nil, codexUnread: nil))
        for status in [AgentEvent.Status.completed, .waiting, .failed] {
            let restored = AgentEvent(id: "restored", provider: "codex", project: "Test", status: status, updatedAt: now.addingTimeInterval(-1), eventID: UUID())
            precondition(!AgentAlertPolicy.canAlert(restored, since: now, now: now), "Loading old tasks at startup must remain silent")
            let fresh = AgentEvent(id: restored.id, provider: restored.provider, project: restored.project, status: status, updatedAt: now.addingTimeInterval(1), eventID: UUID())
            precondition(AgentAlertPolicy.canAlert(fresh, since: now, now: now.addingTimeInterval(1)), "New events after startup may still notify")
        }
        let data = try JSONEncoder().encode(event)
        precondition(AgentEvent.decode(data, now: now) == event)
        precondition(event.isLive(at: now.addingTimeInterval(599)))
        precondition(!event.isLive(at: now.addingTimeInterval(600)))
        let waiting = AgentEvent(id: event.id, provider: event.provider, project: event.project, status: .waiting, updatedAt: now, eventID: UUID())
        precondition(AgentAttentionPolicy.requests(previous: [event], current: [waiting], now: now) == [waiting])
        let heartbeat = AgentEvent(id: event.id, provider: event.provider, project: event.project, status: .waiting, updatedAt: now.addingTimeInterval(1), eventID: UUID())
        precondition(AgentAttentionPolicy.requests(previous: [waiting], current: [heartbeat], now: now.addingTimeInterval(1)).isEmpty)
        precondition(AgentAttentionPolicy.requests(previous: [], current: [waiting], now: now.addingTimeInterval(601)).isEmpty)
        precondition(AgentAttentionPolicy.requests(previous: [event], current: [event], now: now).isEmpty)
        precondition(AgentEvent.decode(data, now: now.addingTimeInterval(-61)) == nil)
        precondition(AgentEvent.decode(data, now: now.addingTimeInterval(604801)) == nil)
        precondition(AgentEvent.decode(Data(repeating: 0, count: 4097)) == nil)
        let unknown = AgentEvent(id: "test", provider: "untrusted", project: "x", status: .completed, updatedAt: now, eventID: UUID())
        let unknownData = try JSONEncoder().encode(unknown)
        precondition(AgentEvent.decode(unknownData) == nil)
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        for provider in ["claude", "cursor"] {
            let url = home.appendingPathComponent(provider == "claude" ? ".claude/settings.json" : ".cursor/hooks.json")
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let original: [String: Any] = provider == "claude" ? ["theme": "dark", "hooks": ["Stop": [["hooks": [["type": "command", "command": "my-hook"]]]]]] : ["version": 1, "other": true, "hooks": ["stop": [["command": "my-hook"]]]]
            try JSONSerialization.data(withJSONObject: original).write(to: url)
            try AgentHooks.configuration(provider: provider, connect: true, home: home, helperPath: "/usr/bin/true")
            precondition(AgentHooks.isConfigured(provider: provider, home: home, helperPath: "/usr/bin/true"))
            let first = try Data(contentsOf: url)
            try AgentHooks.configuration(provider: provider, connect: true, home: home, helperPath: "/usr/bin/true")
            let second = try Data(contentsOf: url)
            precondition(second == first, "Connect must be idempotent")
            try AgentHooks.configuration(provider: provider, connect: false, home: home, helperPath: "/usr/bin/true")
            precondition(!AgentHooks.isConfigured(provider: provider, home: home, helperPath: "/usr/bin/true"))
            let disconnected = String(data: try Data(contentsOf: url), encoding: .utf8)!
            precondition(disconnected.contains("my-hook") && !disconnected.contains("/usr/bin/true"))
            precondition(disconnected.contains(provider == "claude" ? "theme" : "other"))
            let corrupt = Data("invalid JSON".utf8)
            try corrupt.write(to: url)
            do {
                try AgentHooks.configuration(provider: provider, connect: true, home: home, helperPath: "/usr/bin/true")
                preconditionFailure("Must reject invalid config")
            } catch { let preserved = try Data(contentsOf: url); precondition(preserved == corrupt) }
        }
        let codexURL = home.appendingPathComponent(".codex/config.toml")
        let codexOriginal = "model = \"test\"\n[profiles.personal]\nmodel = \"other\"\n"
        try FileManager.default.createDirectory(at: codexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(codexOriginal.utf8).write(to: codexURL)
        let connected = try AgentHooks.connectCodex(home: home, helperPath: "/usr/bin/true")
        precondition(connected)
        let codexFirst = try Data(contentsOf: codexURL)
        let connectedAgain = try AgentHooks.connectCodex(home: home, helperPath: "/usr/bin/true")
        let codexSecond = try Data(contentsOf: codexURL)
        precondition(connectedAgain && codexFirst == codexSecond)
        try AgentHooks.disconnectCodex(home: home, helperPath: "/usr/bin/true")
        let restored = try String(contentsOf: codexURL, encoding: .utf8)
        precondition(restored == codexOriginal)
        let customNotify = "notify = [\"my-program\"]\n" + codexOriginal
        try Data(customNotify.utf8).write(to: codexURL)
        let refused = try AgentHooks.connectCodex(home: home, helperPath: "/usr/bin/true")
        let untouched = try String(contentsOf: codexURL, encoding: .utf8)
        precondition(!refused && untouched == customNotify)
        let timer = FocusTimer()
        timer.start(minutes: 0); precondition(timer.endDate == nil)
        timer.start(minutes: .infinity); precondition(timer.endDate == nil)
        if timer.enabled {
            timer.start(minutes: 1); precondition(timer.endDate != nil && !timer.finished)
            timer.cancel(); precondition(timer.endDate == nil && !timer.finished)
            timer.start(minutes: 0.002)
            try await Task.sleep(for: .milliseconds(350))
            precondition(timer.finished && timer.endDate == nil)
            timer.cancel()
        }
        print("PASS: agent event validation, stale state, bounded payload, additive/idempotent hook connection, disconnect preservation, corrupt config protection, focus timer")
    }
}
