import Foundation
import SQLite3

@main struct CodexSessionChecks {
    @MainActor static func main() async throws {
        let readID = UUID().uuidString
        let remoteID = UUID().uuidString
        let state = try JSONSerialization.data(withJSONObject: ["version": 1, "unreadByIdentity": ["test": ["local:test": [readID], "ssh:test": [remoteID]]]])
        precondition(CodexReadState.parse(state) == [readID])
        precondition(CodexReadState.parse(Data("{}".utf8)) == nil)
        precondition(CodexReadState.parse(Data("{\"version\":2,\"unreadByIdentity\":{}}".utf8)) == nil)
        precondition(CodexReadState.parse(Data("{\"version\":1,\"unreadByIdentity\":{}}".utf8)) == [])
        let stateHome = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: stateHome, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: stateHome) }
        precondition(CodexReadState.load(home: stateHome) == nil)
        var database: OpaquePointer?
        precondition(sqlite3_open(stateHome.appendingPathComponent(".codex-global-state.sqlite").path, &database) == SQLITE_OK)
        defer { sqlite3_close(database) }
        let payload = String(data: state, encoding: .utf8)!
        precondition(sqlite3_exec(database, "CREATE TABLE settings(scope TEXT,key TEXT,value TEXT); INSERT INTO settings VALUES('global','electron-thread-read-state-v1','\(payload)');", nil, nil, nil) == SQLITE_OK)
        precondition(CodexReadState.load(home: stateHome) == [readID])
        precondition(sqlite3_exec(database, "UPDATE settings SET value='{\"version\":1,\"unreadByIdentity\":{}}'", nil, nil, nil) == SQLITE_OK)
        precondition(CodexReadState.load(home: stateHome) == [])
        let id = UUID().uuidString.lowercased(), now = Date(), format = ISO8601DateFormatter()
        let meta = try JSONSerialization.data(withJSONObject: ["type":"session_meta", "payload":["id":id,"cwd":"/private/Secret/Project", "base_instructions":"private instructions"]])
        func record(_ type: String, _ time: Date) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["timestamp":format.string(from:time),"type":"event_msg","payload":["type":type,"turn_id":"turn-1", "last_agent_message":"sensitive reply"]])
        }
        var tail = try record("task_started",now); tail.append(10)
        let working = CodexSessionReader.event(metadata: meta, tail: tail, now: now)!
        precondition(working.status == .working && working.project == "Project" && working.threadID == id)
        tail.append(try record("task_complete", now.addingTimeInterval(1))); tail.append(10)
        let complete = CodexSessionReader.event(metadata: meta, tail: tail, now: now.addingTimeInterval(2))!
        precondition(complete.status == .completed && complete.id == working.id && complete.eventID != working.eventID)
        let encoded = String(data: try JSONEncoder().encode(complete), encoding: .utf8)!
        precondition(!encoded.contains("sensitive reply") && !encoded.contains("private instructions"))
        precondition(complete.detail?.cwd == "/private/Secret/Project", "Working directory is explicit requested metadata, never conversation text")
        precondition(CodexSessionReader.event(metadata: meta, tail: Data(repeating: 0, count: 2097153)) == nil)
        precondition(CodexSessionReader.event(metadata: Data("{}".utf8), tail: tail) == nil)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let day = DateFormatter(); day.dateFormat = "yyyy/MM/dd"
        let target = directory.appendingPathComponent(day.string(from: now))
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let file = target.appendingPathComponent("rollout-" + id + ".jsonl")
        var data = meta; data.append(10); data.append(try record("task_started", now)); data.append(10)
        try data.write(to:file)
        // A long conversation must not lose its start boundary when the tail exceeds 2 MiB.
        var long = data
        let unrelated = try JSONSerialization.data(withJSONObject: ["type":"response_item", "payload":["text":String(repeating:"x",count:50000)]])
        for _ in 0..<50 { long.append(unrelated); long.append(10) }
        try long.write(to:file)
        precondition(CodexSessionReader.read(file)?.status == .working)
        func inputRecord(_ kind: String, callID: String, name: String = "request_user_input") throws -> Data {
            var value = try JSONSerialization.data(withJSONObject: ["timestamp":format.string(from: now), "type":"response_item", "payload":["type":kind,"call_id":callID,"name":name,"arguments":"private question","output":"private answer"]])
            value.append(10); return value
        }
        let attentionFile = target.appendingPathComponent("input-" + id + ".jsonl")
        var inputData = data
        inputData.append(try inputRecord("function_call", callID: "question-1"))
        try inputData.write(to: attentionFile)
        let waiting = CodexSessionReader.read(attentionFile)!
        precondition(waiting.status == .waiting)
        let safe = String(decoding: try JSONEncoder().encode(waiting), as: UTF8.self)
        precondition(!safe.contains("private question") && !safe.contains("private answer") && !safe.contains("question-1"))
        inputData.append(try inputRecord("function_call_output", callID: "unrelated")); try inputData.write(to: attentionFile)
        precondition(CodexSessionReader.read(attentionFile)?.status == .waiting)
        inputData.append(try inputRecord("function_call_output", callID: "question-1")); try inputData.write(to: attentionFile)
        precondition(CodexSessionReader.read(attentionFile)?.status == .working)
        try FileManager.default.removeItem(at: attentionFile)
        data = long
        // A resumed desktop conversation may share its ID with a finished historical rollout.
        let older = target.appendingPathComponent("older-" + id + ".jsonl")
        var oldData = meta; oldData.append(10); oldData.append(try record("task_complete", now.addingTimeInterval(-60))); oldData.append(10)
        try oldData.write(to: older)
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-60)], ofItemAtPath: older.path)
        let observer = CodexSessionObserver(root: directory, reconciliationInterval: 0.4)
        var events: [AgentEvent] = []
        var publications = 0
        observer.onChange = { values, _ in events = values; publications += 1 }
        observer.start()
        // A stream of unrelated file changes must not starve the initial scan.
        for _ in 0..<10 {
            observer.reload(paths: [older.path])
            try await Task.sleep(for: .milliseconds(100))
        }
        precondition(!events.isEmpty, "Frequent filesystem updates must not cancel every publication")
        for _ in 0..<30 where events.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        precondition(events.first?.status == .working)
        data.append(try record("task_complete", now)); data.append(10); try data.write(to:file, options:.atomic)
        for _ in 0..<40 where events.first?.status != .completed { try await Task.sleep(for: .milliseconds(100)) }
        precondition(events.first?.status == .completed, "FSEvents must publish actual file updates")
        // With no filesystem event, the periodic reconciliation must still run.
        let initialPublications = publications
        for _ in 0..<30 where publications == initialPublications { try await Task.sleep(for: .milliseconds(100)) }
        precondition(publications > initialPublications, "Periodic reconciliation must recover missed filesystem notifications")
        // A new turn appended to the same historical file must become active again.
        data.append(try record("task_started", now)); data.append(10)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd(); try handle.write(contentsOf: try record("task_started", now) + Data([10])); try handle.close()
        for _ in 0..<40 where events.first?.status != .working { try await Task.sleep(for: .milliseconds(100)) }
        precondition(events.first?.status == .working, "Resuming an existing rollout must return to activity")
        observer.stop()
        let final = events
        let finalPublications = publications
        data.append(try record("task_started",now)); data.append(10); try data.write(to:file, options:.atomic)
        try await Task.sleep(for: .milliseconds(900))
        precondition(events == final && publications == finalPublications, "No filesystem or periodic publication after stopping")
        print("PASS: Codex metadata projection, privacy, bounded tail, live filesystem updates and observation shutdown")
    }
}
