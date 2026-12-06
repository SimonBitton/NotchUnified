import Foundation
import Darwin

private final class ReplyRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [AgentWireReply] = []
    func append(_ value: AgentWireReply) { lock.lock(); values.append(value); lock.unlock() }
    var replies: [AgentWireReply] { lock.lock(); defer { lock.unlock() }; return values }
}
private func require(_ value: @autoclosure () throws -> Bool, _ message: String = "Check failed") rethrows {
    let passed = try value(); precondition(passed, message)
}
@main struct AIAgentsCenterChecks {
    static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("agent-center-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: root) }
        let input: [String: Any] = ["session_id":"test-session", "cwd":"/tmp/project", "tool_name":"Bash", "tool_input":["command":"printf '$HOME; `do-not-run`'"], "hook_event_name":"PermissionRequest", "prompt":"secret-prompt", "api_key":"never-store"]
        let message = AgentHookProjection.message(provider: "claude", state: .waitingPermission, input: input)!
        precondition(message.permission?.command == "printf '$HOME; `do-not-run`'")
        let eventData = try JSONEncoder().encode(message.event)
        let text = String(decoding: eventData, as: UTF8.self)
        precondition(!text.contains("secret-prompt") && !text.contains("do-not-run") && !text.contains("never-store"))
        try require(AgentWireMessage.decode(try JSONEncoder().encode(message)) != nil)
        precondition(AgentWireMessage.decode(Data("{}".utf8)) == nil)
        var forged = message; forged.event = .init(id: "x", provider:"unknown", project:"p", status:.working, updatedAt:Date(), eventID:UUID())
        try require(AgentWireMessage.decode(try JSONEncoder().encode(forged)) == nil)
        forged = message; forged.version = 2
        try require(AgentWireMessage.decode(try JSONEncoder().encode(forged)) == nil)
        precondition(AgentHookProjection.output(reply:nil, message:message, input:input) == nil)
        precondition(AgentHookProjection.output(reply:.init(decision:.ask), message:message, input:input) == nil)
        let output = AgentHookProjection.output(reply:.init(decision:.deny), message:message, input:input)!
        precondition(String(decoding:output, as:UTF8.self).contains("deny"))
        for provider in ["codex","cursor","opencode","gemini","copilot"] {
            var other = message; other.event = .init(id:"x", provider:provider, project:"p", status:.waiting, updatedAt:Date(), eventID:UUID())
            precondition(AgentHookProjection.output(reply:.init(decision:.allow), message:other, input:input) == nil)
        }
        let question = AgentPermissionPayload(command:"Question", tool:"AskUserQuestion", questions:[.init(text:"Choix ?", options:["A","B"], multiple:false)])
        precondition(question.accepts(["Choix ?":["A"]]))
        precondition(!question.accepts(["Choix ?":["C"]]))
        precondition(!question.accepts(["Choix ?":["A","B"]]))
        precondition(!question.accepts(["autre":["A"]]))
        await MainActor.run {
            let registry = AgentRegistry()
            registry.ingest(message.event); registry.ingest(message.event)
            precondition(registry.sessions.count == 1 && registry.sessions[0].events.count == 1)
            var older = message.event
            older = .init(id:older.id, provider:older.provider, project:"old", status:.completed, updatedAt:Date().addingTimeInterval(-30), eventID:UUID())
            registry.ingest(older)
            precondition(registry.sessions[0].events.first?.eventID == message.event.eventID)
            registry.ingest(.init(id:"second", provider:"claude", project:"p2", status:.working, updatedAt:Date(), eventID:UUID()))
            precondition(registry.sessions.count == 2)
            registry.ingest(.init(id:"second", provider:"gemini", project:"p3", status:.working, updatedAt:Date(), eventID:UUID()))
            precondition(registry.sessions.count == 3, "Session identity must include provider")
            precondition(registry.sessions.first { $0.id == "claude:second" }!.state(at:Date().addingTimeInterval(601)) == .disconnected)
            for i in 0..<200 { registry.ingest(.init(id:"second", provider:"claude", project:"p2", status:.working, updatedAt:Date().addingTimeInterval(Double(i)), eventID:UUID())) }
            precondition(registry.sessions.first { $0.id == "claude:second" }!.events.count == 64)
            let restored = AgentRegistry(); restored.restore(registry.sessions)
            precondition(restored.sessions == registry.sessions)
            let history = root.appendingPathComponent("history.json")
            SessionHistory.save(registry.sessions, to:history)
            precondition(SessionHistory.load(from:history) == registry.sessions)
            SessionHistory.clear(at:history)
            precondition(SessionHistory.load(from:history).isEmpty)
            let permissions = PermissionManager()
            let recorder = ReplyRecorder()
            permissions.ingest(event:message.event, payload:message.permission!) { recorder.append($0) }
            precondition(permissions.pending.count == 1 && recorder.replies.isEmpty)
            precondition(permissions.respond(to:message.event.eventID, decision:.allow))
            precondition(recorder.replies.count == 1 && recorder.replies[0].decision == .allow)
            precondition(!permissions.respond(to:message.event.eventID, decision:.allow))
            let second = AgentEvent(id:"two", provider:"claude", project:"p", status:.waiting, updatedAt:Date(), eventID:UUID(), detail:.init(state:.waitingPermission))
            permissions.ingest(event:second, payload:question) { recorder.append($0) }
            precondition(!permissions.respond(to:second.eventID, decision:.allow, answers:["Choix ?":["fake"]]))
            precondition(permissions.pending.count == 1)
            let third = AgentEvent(id:"two", provider:"claude", project:"p", status:.waiting, updatedAt:Date(), eventID:UUID(), detail:.init(state:.waitingPermission))
            permissions.ingest(event:third, payload:message.permission!) { recorder.append($0) }
            precondition(permissions.pending.count == 2, "Concurrent permissions in one session must coexist")
            permissions.stop()
            precondition(permissions.pending.isEmpty && recorder.replies.last?.decision == .ask)
            let expired = AgentEvent(id:"expired", provider:"claude", project:"p", status:.waiting, updatedAt:Date().addingTimeInterval(-120), eventID:UUID(), detail:.init(state:.waitingPermission))
            permissions.ingest(event:expired, payload:message.permission!) { recorder.append($0) }
            precondition(permissions.pending.isEmpty && recorder.replies.last?.decision == .ask)
        }
        let helper = root.appendingPathComponent("helper's path")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to:helper)
        chmod(helper.path, 0o700)
        for provider in ["claude","cursor","gemini","copilot"] {
            let file = root.appendingPathComponent(try HookConfiguration.relativePath(provider))
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(), withIntermediateDirectories:true)
            let original = Data("{\"custom\":\"preserve-me\",\"hooks\":{\"OtherEvent\":[{\"command\":\"my-own-hook\"}]}}".utf8)
            try original.write(to:file)
            let plan = try HookConfiguration.plan(provider:provider, install:true, home:root, helper:helper.path)
            try require(try Data(contentsOf:file) == original, "Preview must never write")
            let backup = try HookConfiguration.apply(plan, backupRoot:root.appendingPathComponent("backups"))!
            try require(try Data(contentsOf:backup) == original)
            let added = try Data(contentsOf:file)
            precondition(String(decoding:added, as:UTF8.self).contains("my-own-hook"))
            let remove = try HookConfiguration.plan(provider:provider, install:false, home:root, helper:helper.path)
            _ = try HookConfiguration.apply(remove, backupRoot:root.appendingPathComponent("backups"))
            let object = try JSONSerialization.jsonObject(with:Data(contentsOf:file)) as! [String:Any]
            precondition(object["custom"] as? String == "preserve-me")
            let stale = try HookConfiguration.plan(provider:provider, install:true, home:root, helper:helper.path)
            try original.write(to:file)
            do { _ = try HookConfiguration.apply(stale, backupRoot:root.appendingPathComponent("backups")); preconditionFailure("Stale plan accepted") } catch { }
        }
        // Symlinks and malformed config must be refused without overwriting anything.
        let symlink = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at:symlink, withDestinationURL:helper)
        do { _ = try HookConfiguration.read(symlink); preconditionFailure("Symlink accepted") } catch { }
        do { _ = try HookConfiguration.json(provider:"gemini", original:Data("[]".utf8), install:true, helper:helper.path); preconditionFailure("Malformed config accepted") } catch { }
        // Real IPC round trips; approvals below are fixture replies, never real agent actions.
        let socketRoot = "/private/tmp/notch-test-" + UUID().uuidString.prefix(8)
        let socketPath = socketRoot + "/s"
        defer { try? FileManager.default.removeItem(atPath:socketRoot) }
        let server = AgentLocalServer(path:socketPath)
        try server.start { message, reply in reply(.init(decision:message.permission == nil ? .ask : .deny)) }
        let bytes = try JSONEncoder().encode(message)
        // The listener is nonblocking, but accepted worker sockets must wait for a delayed first frame.
        let delayedResponse = await Task.detached { () -> Data? in
            guard let fd = AgentSocketIO.connect(path:socketPath) else { return nil }
            defer { close(fd) }
            try? await Task.sleep(for:.milliseconds(50))
            guard AgentSocketIO.write(bytes + Data([10]), to:fd) else { return nil }
            return AgentSocketIO.line(fd)
        }.value
        let delayedReply = try JSONDecoder().decode(AgentWireReply.self, from:delayedResponse!)
        precondition(delayedReply.decision == .deny)
        var latencies: [Double] = []
        for _ in 0..<20 {
            let start = Date()
            let response = await Task.detached { AgentSocketIO.exchange(bytes, path:socketPath) }.value
            let reply = try JSONDecoder().decode(AgentWireReply.self, from:response!)
            precondition(reply.decision == .deny)
            latencies.append(Date().timeIntervalSince(start) * 1000)
        }
        precondition(AgentSocketIO.exchange(Data("{}".utf8), path:socketPath) == nil)
        server.stop()
        precondition(AgentSocketIO.exchange(bytes, path:socketPath) == nil)
        try server.start { _, reply in reply(.init(decision:.ask)) }
        precondition(AgentSocketIO.exchange(bytes, path:socketPath) != nil)
        server.stop()
        try server.start { _, _ in /* fixture waits for a decision that never comes */ }
        let pendingClient = Task.detached { AgentSocketIO.exchange(bytes, path:socketPath) }
        try await Task.sleep(for:.milliseconds(50))
        server.stop()
        let interrupted = await pendingClient.value
        if let interrupted {
            let reply = try JSONDecoder().decode(AgentWireReply.self, from:interrupted)
            precondition(reply.decision != .allow)
        }
        if let bridge = CommandLine.arguments.dropFirst().first {
            let live = AgentLocalServer()
            let ownsSocket: Bool
            do {
                try live.start { _, reply in reply(.init(decision:.deny)) }
                ownsSocket = true
            } catch {
                ownsSocket = false
                print("SKIP: default socket already owned; helper end-to-end fixture not run: \(error)")
            }
            if ownsSocket {
                defer { live.stop() }
                let bridgeResult = try await Task.detached { () throws -> Data in
                    let process = Process(), stdin = Pipe(), stdout = Pipe()
                    process.executableURL = URL(fileURLWithPath:bridge)
                    process.arguments = ["claude", "waiting_permission"]
                    process.standardInput = stdin; process.standardOutput = stdout; process.standardError = FileHandle.nullDevice
                    try process.run()
                    stdin.fileHandleForWriting.write(try JSONSerialization.data(withJSONObject:input))
                    try stdin.fileHandleForWriting.close()
                    let output = stdout.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    precondition(process.terminationStatus == 0)
                    return output
                }.value
                let object = try JSONSerialization.jsonObject(with:bridgeResult) as! [String:Any]
                let hook = object["hookSpecificOutput"] as! [String:Any]
                let decision = hook["decision"] as! [String:Any]
                precondition(decision["behavior"] as? String == "deny")
                print("PASS: actual compiled NotchAgentBridge stdin → Unix socket → native Claude deny JSON (fixture, no agent command executed)")
            }
            let gemini = Process(), geminiInput = Pipe(), geminiOutput = Pipe()
            gemini.executableURL = URL(fileURLWithPath:bridge)
            gemini.arguments = ["gemini", "working"]
            gemini.standardInput = geminiInput; gemini.standardOutput = geminiOutput; gemini.standardError = FileHandle.nullDevice
            try gemini.run()
            geminiInput.fileHandleForWriting.write(Data("{}".utf8))
            try geminiInput.fileHandleForWriting.close()
            let acknowledgement = geminiOutput.fileHandleForReading.readDataToEndOfFile()
            gemini.waitUntilExit()
            let object = try JSONSerialization.jsonObject(with:acknowledgement) as! [String:Any]
            precondition(object.isEmpty && gemini.terminationStatus == 0)
            print("PASS: Gemini emits a neutral JSON acknowledgement for an ignored event, without creating any session")
        }
        print("PASS: AI Agents parsing, metadata privacy, multi-session registry, bounded history, stale states, permissions, malformed/forged events, config merge/backup/stale approval, symlinks, Unix IPC restart")
        print("IPC fixture latency: mean \(latencies.reduce(0,+)/Double(latencies.count)) ms, max \(latencies.max()!) ms (20 real local round trips, no UI rendering)")
    }
}
