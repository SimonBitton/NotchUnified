import Foundation

enum AIProvider: String, Codable, CaseIterable {
    case codex, claude, gemini, chatgpt
    var label: String {
        switch self {
        case .codex: "Codex"
        case .claude: "Claude"
        case .gemini: "Gemini"
        case .chatgpt: "ChatGPT"
        }
    }
}

struct AIEvent: Codable, Identifiable, Equatable {
    enum State: String, Codable { case attention, resolved, heartbeat }
    var id: String
    var provider: AIProvider
    var session: String
    var state: State
    var title: String
    var message: String
    var createdAt: Date
    var url: String?
    var source: String
    var request: String? = nil

    var sessionKey: String { "\(provider.rawValue):\(source):\(session)" }
    var requestKey: String { "\(sessionKey):\(request ?? "")" }
    var safeURL: URL? {
        guard let url, let parsed = URL(string: url), parsed.scheme == "https",
              let host = parsed.host, ["chatgpt.com", "chat.openai.com", "claude.ai", "gemini.google.com"].contains(host),
              parsed.user == nil, parsed.password == nil, parsed.port == nil else { return nil }
        var components = URLComponents(url: parsed, resolvingAgainstBaseURL: false)
        components?.query = nil
        components?.fragment = nil
        return components?.url
    }

    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/NotchUnified/AI", isDirectory: true)
    }
    static func decode(_ data: Data, now: Date = Date()) throws -> AIEvent {
        var value = try JSONDecoder().decode(AIEvent.self, from: data)
        guard value.createdAt > now.addingTimeInterval(-86400), value.createdAt < now.addingTimeInterval(60),
              !value.session.isEmpty, value.session.utf8.count <= 256, value.id.utf8.count <= 128,
              ["terminal", "browser", "test"].contains(value.source) else { throw CocoaError(.coderInvalidValue) }
        value.title = String(value.title.prefix(100))
        value.message = String(value.message.prefix(240))
        value.url = value.safeURL?.absoluteString
        return value
    }
}

/// Session-scoped replacement prevents one agent from dismissing another agent's request.
struct AIRequestReducer {
    private(set) var pending: [AIEvent] = []
    mutating func apply(_ event: AIEvent) -> Bool {
        guard event.state != .heartbeat else { return false }
        if event.state == .resolved {
            pending.removeAll { $0.sessionKey == event.sessionKey && (event.request == nil || $0.request == event.request) }
            return false
        }
        let isNew = !pending.contains { $0.requestKey == event.requestKey && $0.title == event.title }
        pending.removeAll { $0.requestKey == event.requestKey }
        pending.insert(event, at: 0)
        pending = Array(pending.prefix(50))
        return isNew
    }
    mutating func dismiss(_ id: String) { pending.removeAll { $0.id == id } }
    mutating func expire(now: Date = Date()) { pending.removeAll { now.timeIntervalSince($0.createdAt) > 86400 } }
}
