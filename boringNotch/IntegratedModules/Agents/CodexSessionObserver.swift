import Foundation
import CoreServices
import CryptoKit
import SQLite3

/// A bounded metadata projection. Conversation text is never retained in the model or written out.
enum CodexSessionReader {
    static func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        let fractional = ISO8601DateFormatter(); fractional.formatOptions.insert(.withFractionalSeconds)
        return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
    static func event(metadata: Data, tail: Data, now: Date = Date(), previous: AgentEvent? = nil) -> AgentEvent? {
        guard metadata.count <= 131072, tail.count <= 2097152,
              let root = try? JSONSerialization.jsonObject(with: metadata) as? [String: Any],
              root["type"] as? String == "session_meta", let payload = root["payload"] as? [String: Any],
              let sessionID = payload["id"] as? String, UUID(uuidString: sessionID) != nil else { return nil }
        let cwd = payload["cwd"] as? String ?? ""
        let project = String(URL(fileURLWithPath: cwd).lastPathComponent.prefix(160))
        var state: AgentEvent.Status? = previous?.status
        var updated: Date? = previous?.updatedAt
        var changed = false
        var turn = ""
        for line in tail.split(separator: 10) {
            guard line.count <= 1048576,
                  let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  object["type"] as? String == "event_msg", let body = object["payload"] as? [String: Any],
                  let kind = body["type"] as? String, let time = date(object["timestamp"] as? String),
                  time <= now.addingTimeInterval(60) else { continue }
            switch kind {
            case "task_started": state = .working
            case "task_complete": state = .completed
            case "turn_aborted": state = .ended
            case "task_failed": state = .failed
            case "item_completed": guard state == .working else { continue }
            default: continue
            }
            changed = true
            updated = time
            if let id = body["turn_id"] as? String { turn = id }
        }
        guard changed else { return previous }
        guard let state, let updated, now.timeIntervalSince(updated) < 604800 else { return nil }
        let digest = SHA256.hash(data: Data(("codex:" + sessionID).utf8)).map { String(format: "%02x", $0) }.joined()
        let identity = SHA256.hash(data: Data((sessionID + turn + state.rawValue + updated.description).utf8))
        let bytes = Array(identity.prefix(16))
        let uuid = UUID(uuid: (bytes[0],bytes[1],bytes[2],bytes[3],bytes[4],bytes[5],bytes[6],bytes[7],bytes[8],bytes[9],bytes[10],bytes[11],bytes[12],bytes[13],bytes[14],bytes[15]))
        return AgentEvent(id: digest, provider: "codex", project: project.isEmpty ? "Session Codex" : project, status: state, updatedAt: updated, threadID: sessionID, eventID: uuid, detail: AgentEventDetail(cwd: cwd.hasPrefix("/") && cwd.utf8.count <= 4096 ? cwd : nil))
    }
    static func read(_ url: URL, now: Date = Date()) -> AgentEvent? { CodexFileCursor().read(url, now: now) }

    static func inputState(_ previous: AgentEvent, status: AgentEvent.Status, callID: String, at date: Date) -> AgentEvent {
        let bytes = Array(SHA256.hash(data: Data((previous.id + callID + status.rawValue + date.description).utf8)).prefix(16))
        let uuid = UUID(uuid: (bytes[0],bytes[1],bytes[2],bytes[3],bytes[4],bytes[5],bytes[6],bytes[7],bytes[8],bytes[9],bytes[10],bytes[11],bytes[12],bytes[13],bytes[14],bytes[15]))
        return AgentEvent(id: previous.id, provider: "codex", project: previous.project, status: status, updatedAt: date, threadID: previous.threadID, eventID: uuid, detail: previous.detail)
    }

}

/// Scans a file once, then reads only appended bytes. Keeps a sanitized metadata projection.
private final class CodexFileCursor {
    private var offset: UInt64 = 0
    private var inode: UInt64?
    private var partial = Data()
    private var skipping = false
    private var metadata: Data?
    private var latest: AgentEvent?
    private var model: String?
    private var tokens: Int?
    private var pendingInputIDs = Set<String>()
    func read(_ url: URL, now: Date = Date()) -> AgentEvent? {
        guard url.pathExtension == "jsonl", let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              info.isRegularFile == true, info.isSymbolicLink != true,
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let file = try? FileHandle(forReadingFrom: url) else { return latest }
        defer { try? file.close() }
        let number = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        if inode != number || size < offset {
            offset = 0; partial = Data(); metadata = nil; latest = nil; pendingInputIDs = []; model = nil; tokens = nil; skipping = false; inode = number
        }
        guard (try? file.seek(toOffset: offset)) != nil else { return latest }
        // A finite initial budget; large historic files remain unknown rather than inventing a state.
        let budget: UInt64 = 64 * 1024 * 1024
        let limit = min(size, offset + budget)
        while offset < limit {
            guard let chunk = try? file.read(upToCount: Int(min(65536, limit - offset))), !chunk.isEmpty else { break }
            offset += UInt64(chunk.count)
            var start = chunk.startIndex
            while let newline = chunk[start...].firstIndex(of: 10) {
                if !skipping { partial.append(contentsOf: chunk[start..<newline]) }
                if !skipping && partial.count <= 1048576 { consume(partial, now: now) }
                partial.removeAll(keepingCapacity: true); skipping = false; start = chunk.index(after: newline)
                if start == chunk.endIndex { break }
            }
            if start < chunk.endIndex && !skipping {
                partial.append(contentsOf: chunk[start...])
                if partial.count > 1048576 { partial = Data(); skipping = true }
            }
        }
        return latest
    }
    private func consume(_ line: Data, now: Date) {
        if metadata == nil {
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  object["type"] as? String == "session_meta", let payload = object["payload"] as? [String: Any],
                  let id = payload["id"] as? String, UUID(uuidString: id) != nil else { return }
            let cwd = payload["cwd"] as? String ?? ""
            metadata = try? JSONSerialization.data(withJSONObject: ["type":"session_meta","payload":["id":id,"cwd":cwd.utf8.count <= 4096 ? cwd : ""]])
            return
        }
        guard let metadata else { return }
        if line.range(of: Data("\"turn_context\"".utf8)) != nil || line.range(of: Data("\"token_count\"".utf8)) != nil,
           let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
           let payload = object["payload"] as? [String: Any] {
            if object["type"] as? String == "turn_context", let value = payload["model"] as? String,
               value.range(of: "^[a-zA-Z0-9._:/-]{1,128}$", options: .regularExpression) != nil { model = value }
            if object["type"] as? String == "event_msg", payload["type"] as? String == "token_count",
               let info = payload["info"] as? [String: Any], let usage = info["total_token_usage"] as? [String: Any],
               let count = usage["total_tokens"] as? Int, count >= 0, count < 1_000_000_000 { tokens = count }
            if var value = latest {
                var detail = value.detail ?? AgentEventDetail()
                detail.model = model; detail.tokens = tokens; value.detail = detail; latest = value
            }
        }
        if (!pendingInputIDs.isEmpty || line.range(of: Data("request_user_input".utf8)) != nil),
           line.range(of: Data("\"response_item\"".utf8)) != nil,
           let root = try? JSONSerialization.jsonObject(with: line) as? [String: Any], root["type"] as? String == "response_item",
           let item = root["payload"] as? [String: Any], let kind = item["type"] as? String,
           let time = CodexSessionReader.date(root["timestamp"] as? String), time <= now.addingTimeInterval(60),
           let callID = item["call_id"] as? String, !callID.isEmpty, callID.count <= 128,
           let previous = latest {
            // Only the structured tool name and correlation ID are retained, never its questions or answers.
            if kind == "function_call", ["request_user_input", "functions.request_user_input"].contains(item["name"] as? String ?? ""), pendingInputIDs.count < 16 {
                pendingInputIDs.insert(callID)
                latest = CodexSessionReader.inputState(previous, status: .waiting, callID: callID, at: time)
            } else if kind == "function_call_output", pendingInputIDs.remove(callID) != nil, pendingInputIDs.isEmpty {
                latest = CodexSessionReader.inputState(previous, status: .working, callID: callID, at: time)
            }
            return
        }
        guard line.range(of: Data("\"event_msg\"".utf8)) != nil else { return }
        let next = CodexSessionReader.event(metadata: metadata, tail: line, now: now, previous: latest)
        if next?.eventID != latest?.eventID { pendingInputIDs = [] }
        latest = next
        if var value = latest {
            var detail = value.detail ?? AgentEventDetail()
            detail.model = model; detail.tokens = tokens; value.detail = detail; latest = value
        }
    }
}
private actor CodexSessionStore {
    private var cursors: [URL: CodexFileCursor] = [:]
    func read(_ files: [URL]) -> [AgentEvent] {
        if cursors.count > 128 { cursors = cursors.filter { files.contains($0.key) } }
        return files.prefix(32).compactMap { url in
            let cursor = cursors[url] ?? CodexFileCursor(); cursors[url] = cursor
            return cursor.read(url)
        }
    }
    func reset() { cursors = [:] }
}

@MainActor final class CodexSessionObserver {
    private let store = CodexSessionStore()
    private var stream: FSEventStreamRef?
    private var task: Task<Void, Never>?
    private var needsReconciliation = false
    private var reconciliationTimer: Timer?
    private let reconciliationInterval: TimeInterval
    private var generation = UUID()
    private var cache: [String: AgentEvent] = [:]
    var onChange: (([AgentEvent], String) -> Void)?
    let root: URL
    init(root: URL? = nil, reconciliationInterval: TimeInterval = 15) {
        self.reconciliationInterval = max(0.1, reconciliationInterval)
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
        self.root = root ?? (home ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")).appendingPathComponent("sessions")
    }
    func start() {
        guard stream == nil else { return }
        guard FileManager.default.fileExists(atPath: root.path) else {
            onChange?([], "Journaux Codex absents. Lancez une tâche dans Codex puis cliquez sur Vérifier."); return
        }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot)
        stream = FSEventStreamCreate(nil, { _, info, _, paths, _, _ in
            guard let info else { return }
            let owner = Unmanaged<CodexSessionObserver>.fromOpaque(info).takeUnretainedValue()
            let values = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            Task { @MainActor in owner.reload(paths: values) }
        }, &context, [root.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, flags)
        guard let stream else { onChange?([], "Observation Codex indisponible."); return }
        FSEventStreamSetDispatchQueue(stream, .main)
        if !FSEventStreamStart(stream) { stop(); onChange?([], "Observation Codex refusée."); return }
        // FSEvents can coalesce or lose updates while an existing desktop rollout is
        // resumed. Reconcile all recent files as well; cursors read only appended bytes.
        let timer = Timer(timeInterval: reconciliationInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
        reconciliationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        reload()
    }
    func stop() {
        reconciliationTimer?.invalidate(); reconciliationTimer = nil
        generation = UUID(); task?.cancel(); task = nil; needsReconciliation = false
        if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) }
        stream = nil; cache = [:]
        Task { await store.reset() }
    }
    func reload(paths: [String] = []) {
        guard stream != nil else { return }
        // Do not cancel a scan when another file changes: its cursor may already
        // have advanced. Publish it, then reconcile every path received meanwhile.
        guard task == nil else { needsReconciliation = true; return }
        let token = generation, root = root, store = store
        task = Task {
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            let worker = Task.detached(priority: .utility) { () -> [URL] in
                var files: [URL] = []
                if !paths.isEmpty && paths.count <= 128 && paths.allSatisfy({ $0.hasSuffix(".jsonl") }) {
                    files = paths.filter { $0.hasPrefix(root.path + "/") }.map(URL.init(fileURLWithPath:))
                } else {
                    let format = DateFormatter(); format.dateFormat = "yyyy/MM/dd"; format.locale = Locale(identifier: "en_US_POSIX")
                    for day in 0..<7 {
                        let date = Calendar.current.date(byAdding: .day, value: -day, to: Date())!
                        let directory = root.appendingPathComponent(format.string(from: date))
                        files += (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
                    }
                    files = files.filter { $0.pathExtension == "jsonl" }.sorted {
                        ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
                    }
                }
                return Array(files.prefix(32))
            }
            let files = await worker.value
            let events = await store.read(files)
            guard !Task.isCancelled, generation == token else { return }
            // Desktop continuations can reuse the session ID in a newer rollout file.
            // Directory order must never let an older file overwrite its current state.
            for event in events where cache[event.id].map({ event.updatedAt >= $0.updatedAt }) ?? true {
                cache[event.id] = event
            }
            let values = Array(cache.values).filter { Date().timeIntervalSince($0.updatedAt) < 604800 }.sorted { $0.updatedAt > $1.updatedAt }.prefix(128).map { $0 }
            cache = Dictionary(uniqueKeysWithValues: values.map { ($0.id, $0) })
            task = nil
            if needsReconciliation { needsReconciliation = false; reload() }
            onChange?(values, values.isEmpty ? "Codex observé, aucun événement récent. Lancez une tâche dans Codex." : "Codex connecté automatiquement · \(values.count) session(s) locale(s)")
        }
    }
}

/// Reads only the desktop client's persisted unread metadata. Never modifies its database.
enum CodexReadState {
    static func parse(_ data: Data) -> Set<String>? {
        guard data.count <= 4_194_304,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["version"] as? Int == 1,
              let identities = root["unreadByIdentity"] as? [String: [String: [String]]] else { return nil }
        return Set(identities.values.flatMap { hosts in
            hosts.filter { $0.key.hasPrefix("local:") }.values.flatMap { $0 }.filter { UUID(uuidString: $0) != nil }
        })
    }
    static func load(home: URL? = nil) -> Set<String>? {
        let root = home ?? ProcessInfo.processInfo.environment["CODEX_HOME"].flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let path = root.appendingPathComponent(".codex-global-state.sqlite").path
        var database: OpaquePointer?
        guard sqlite3_open_v2(path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            if let database { sqlite3_close(database) }; return nil
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 100)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, "SELECT value FROM settings WHERE scope='global' AND key='electron-thread-read-state-v1' LIMIT 1", -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, sqlite3_column_bytes(statement, 0) <= 4_194_304,
              let bytes = sqlite3_column_text(statement, 0) else { return nil }
        return parse(Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0))))
    }
}
