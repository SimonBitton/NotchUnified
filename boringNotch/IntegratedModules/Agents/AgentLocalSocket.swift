import Foundation
import Darwin

/// Local account boundary, deliberately independent of AppKit and the app lifecycle.
/// Peer UID and a private, non-symlink directory are checked on both ends.
enum AgentSocketIO {
    static var directory: String { "/private/tmp/notch-agents-\(getuid())" }
    static var path: String { directory + "/events.sock" }
    static func privateDirectory(_ path: String, create: Bool) -> Bool {
        if create { _ = mkdir(path, 0o700) }
        var info = stat()
        guard lstat(path, &info) == 0 else { return false }
        return info.st_mode & S_IFMT == S_IFDIR && info.st_uid == getuid() && info.st_mode & 0o077 == 0
    }
    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: addr.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, byte) in bytes.enumerated() { raw[i] = UInt8(bitPattern: byte) }
        }
        return addr
    }
    static func sameUser(_ fd: Int32) -> Bool {
        var uid: uid_t = 0, gid: gid_t = 0
        return getpeereid(fd, &uid, &gid) == 0 && uid == getuid()
    }
    static func prepare(_ fd: Int32, timeout: Int) {
        // Darwin may inherit O_NONBLOCK from the listener on accepted sockets.
        // Worker reads use SO_RCVTIMEO and must wait for the first frame.
        _ = fcntl(fd, F_SETFL, 0)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout.size(ofValue: one)))
        var tv = timeval(tv_sec: timeout, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout.size(ofValue: tv)))
        tv.tv_sec = 2
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout.size(ofValue: tv)))
    }
    static func write(_ data: Data, to fd: Int32) -> Bool {
        data.withUnsafeBytes { bytes in
            var offset = 0
            while offset < bytes.count {
                let n = send(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset, 0)
                if n < 0 && errno == EINTR { continue }
                guard n > 0 else { return false }
                offset += n
            }
            return true
        }
    }
    static func line(_ fd: Int32, limit: Int = 32768, deadlineSeconds: TimeInterval = 120) -> Data? {
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
        let deadline = Date().addingTimeInterval(deadlineSeconds)
        while Date() < deadline {
            let n = recv(fd, &buffer, buffer.count, 0)
            if n < 0 && errno == EINTR { continue }
            guard n > 0 else { return nil }
            if let newline = buffer.prefix(n).firstIndex(of: 10) {
                data.append(contentsOf: buffer[..<newline])
                return data.count <= limit ? data : nil
            }
            data.append(contentsOf: buffer.prefix(n))
            if data.count > limit { return nil }
        }
        return nil
    }
    static func connect(path: String = path) -> Int32? {
        guard privateDirectory(URL(fileURLWithPath: path).deletingLastPathComponent().path, create: false),
              var addr = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        prepare(fd, timeout: 118)
        // Bound connect even when the listener's backlog is saturated.
        _ = fcntl(fd, F_SETFL, O_NONBLOCK)
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard result == 0, sameUser(fd) else { close(fd); return nil }
        _ = fcntl(fd, F_SETFL, 0)
        return fd
    }
    static func exchange(_ data: Data, path: String = path) -> Data? {
        guard data.count <= 32768, let fd = connect(path: path) else { return nil }
        defer { close(fd) }
        guard write(data + Data([10]), to: fd) else { return nil }
        return line(fd)
    }
}

/// Up to sixteen concurrent clients. Only genuine permission clients wait for a click.
/// stop() closes the listener and shuts down all workers; no periodic polling task.
final class AgentLocalServer: @unchecked Sendable {
    typealias Handler = @Sendable (AgentWireMessage, @escaping @Sendable (AgentWireReply) -> Void) -> Void
    private let queue = DispatchQueue(label: "Notch.Agents.Socket")
    private var source: DispatchSourceRead?
    private var listener: Int32 = -1
    private let lock = NSLock()
    private var clients = Set<Int32>()
    private let path: String
    init(path: String = AgentSocketIO.path) { self.path = path }
    func start(handler: @escaping Handler) throws {
        try queue.sync {
            guard source == nil else { return }
            guard AgentSocketIO.privateDirectory(URL(fileURLWithPath: path).deletingLastPathComponent().path, create: true),
                  var addr = AgentSocketIO.address(path) else { throw CocoaError(.fileWriteNoPermission) }
            // Never replace a live instance or an unrelated file.
            if let existing = AgentSocketIO.connect(path: path) { close(existing); throw CocoaError(.fileWriteFileExists) }
            let connectionError = errno
            var info = stat()
            if lstat(path, &info) == 0 {
                guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == getuid(), connectionError == ECONNREFUSED else { throw CocoaError(.fileWriteNoPermission) }
                guard unlink(path) == 0 else { throw CocoaError(.fileWriteNoPermission) }
            }
            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
            AgentSocketIO.prepare(fd, timeout: 2)
            let rc = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            guard rc == 0 else { close(fd); throw CocoaError(.fileWriteUnknown) }
            guard chmod(path, 0o600) == 0, listen(fd, 16) == 0 else {
                close(fd); unlink(path); throw CocoaError(.fileWriteUnknown)
            }
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            listener = fd
            let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
            source.setEventHandler { [weak self] in self?.acceptClients(handler: handler) }
            source.setCancelHandler { close(fd) }
            self.source = source
            source.resume()
        }
    }
    func stop() {
        queue.sync {
            guard source != nil else { return }
            source?.cancel(); source = nil; listener = -1
            unlink(path)
            lock.lock()
            for fd in clients { shutdown(fd, SHUT_RDWR) }
            lock.unlock()
        }
    }
    private func acceptClients(handler: @escaping Handler) {
        while true {
            let fd = accept(listener, nil, nil)
            guard fd >= 0 else { return }
            lock.lock()
            let allowed = clients.count < 16 && AgentSocketIO.sameUser(fd)
            if allowed { clients.insert(fd) }
            lock.unlock()
            guard allowed else { close(fd); continue }
            DispatchQueue.global(qos: .utility).async { [self] in
                var sourceOwnsDescriptor = false
                defer {
                    if !sourceOwnsDescriptor {
                        lock.lock(); clients.remove(fd); close(fd); lock.unlock()
                    }
                }
                AgentSocketIO.prepare(fd, timeout: 2)
                guard let data = AgentSocketIO.line(fd, deadlineSeconds: 2), let message = AgentWireMessage.decode(data) else { return }
                let response = AgentReplyBox()
                let disconnect = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .global(qos: .utility))
                disconnect.setEventHandler { response.resolve(.init(decision: .ask)) }
                disconnect.setCancelHandler { [self] in
                    lock.lock(); clients.remove(fd); close(fd); lock.unlock()
                }
                sourceOwnsDescriptor = true
                disconnect.resume()
                defer { disconnect.cancel() }
                handler(message) { response.resolve($0) }
                let timeout: Double = message.permission == nil ? 2 : 115
                _ = response.ready.wait(timeout: .now() + timeout)
                let reply = response.value ?? .init(decision: .ask)
                if let data = try? JSONEncoder().encode(reply) { _ = AgentSocketIO.write(data + Data([10]), to: fd) }
                // A cancellation message cannot grant an action.
                var ended = message; ended.cancelled = true
                handler(ended) { _ in }
            }
        }
    }
    deinit { stop() }
}

private final class AgentReplyBox: @unchecked Sendable {
    private let lock = NSLock()
    private var reply: AgentWireReply?
    let ready = DispatchSemaphore(value: 0)
    var value: AgentWireReply? { lock.lock(); defer { lock.unlock() }; return reply }
    func resolve(_ value: AgentWireReply) { lock.lock(); defer { lock.unlock() }; if reply == nil { reply = value; ready.signal() } }
}

enum PermissionDecision: String, Codable, Sendable { case allow, deny, ask }
struct AgentWireReply: Codable, Sendable {
    var decision: PermissionDecision
    var answers: [String: [String]]? = nil
}
struct AgentQuestion: Codable, Equatable, Sendable, Identifiable {
    var id: String { text }
    var text: String
    var options: [String]
    var multiple: Bool
    var isValid: Bool {
        !text.isEmpty && text.count <= 2000 && (1...8).contains(options.count) &&
        Set(options).count == options.count && options.allSatisfy { !$0.isEmpty && $0.count <= 1000 }
    }
}
struct AgentPermissionPayload: Codable, Equatable, Sendable {
    var command: String
    var tool: String
    var questions: [AgentQuestion] = []
    var isValid: Bool { !command.isEmpty && command.utf8.count <= 8192 && tool.count <= 128 && questions.count <= 4 && questions.allSatisfy(\.isValid) && Set(questions.map(\.text)).count == questions.count }
    func accepts(_ answers: [String: [String]]) -> Bool {
        !questions.isEmpty && answers.count == questions.count && questions.allSatisfy { question in
            guard let picks = answers[question.text], !picks.isEmpty, question.multiple || picks.count == 1 else { return false }
            return Set(picks).count == picks.count && picks.allSatisfy { question.options.contains($0) }
        }
    }
}
struct AgentWireMessage: Codable, Sendable {
    var version = 1
    var event: AgentEvent
    var permission: AgentPermissionPayload? = nil
    var cancelled = false
    static func decode(_ data: Data) -> Self? {
        guard data.count <= 32768, let value = try? JSONDecoder().decode(Self.self, from: data), value.version == 1,
              value.event.isSupported, abs(value.event.updatedAt.timeIntervalSinceNow) < 60,
              !value.cancelled,
              value.permission.map({ value.event.provider == "claude" && value.event.agentState == .waitingPermission && $0.isValid }) ?? true else { return nil }
        return value
    }
}
