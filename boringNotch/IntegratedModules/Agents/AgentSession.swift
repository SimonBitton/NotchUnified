import Foundation
import Combine

struct AgentSession: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let provider: String
    let providerName: String
    var project: String
    var events: [AgentEvent] = []
    var firstObservedAt: Date? = nil
    var updatedAt: Date { events.first?.updatedAt ?? .distantPast }
    var startedAt: Date { firstObservedAt ?? events.last?.updatedAt ?? updatedAt }
    var workingDirectory: String? { events.lazy.compactMap { $0.detail?.cwd }.first }
    var model: String? { events.lazy.compactMap { $0.detail?.model }.first }
    var tokens: Int? { events.lazy.compactMap { $0.detail?.tokens }.first }
    func state(at now: Date) -> AgentState {
        guard let event = events.first else { return .disconnected }
        if event.agentState.isActive && now.timeIntervalSince(updatedAt) >= 600 { return .disconnected }
        return event.agentState
    }
    var state: AgentState { state(at: Date()) }
    var isActive: Bool { state.isActive }
    var requiresAttention: Bool { state.requiresAttention }
    var modifiedFiles: [ModifiedFile] {
        var paths = Set<String>()
        return events.compactMap { event in
            guard let path = event.detail?.file, paths.insert(path).inserted else { return nil }
            return ModifiedFile(path: path, linesAdded: event.detail?.added, linesRemoved: event.detail?.removed)
        }
    }
    var linesAdded: Int? { let values = events.compactMap { $0.detail?.added }; return values.isEmpty ? nil : values.reduce(0, +) }
    var linesRemoved: Int? { let values = events.compactMap { $0.detail?.removed }; return values.isEmpty ? nil : values.reduce(0, +) }
    mutating func append(_ event: AgentEvent) {
        firstObservedAt = min(firstObservedAt ?? event.updatedAt, event.updatedAt)
        if let index = events.firstIndex(where: { $0.eventID == event.eventID }) {
            events[index] = event
            return
        }
        events.append(event)
        events.sort { $0.updatedAt > $1.updatedAt }
        events = Array(events.prefix(64))
        if events.first?.eventID == event.eventID { project = event.project }
    }

}
struct ModifiedFile: Codable, Equatable, Sendable, Identifiable {
    var id: String { path }
    let path: String
    var name: String { URL(fileURLWithPath: path).lastPathComponent }
    var linesAdded: Int?
    var linesRemoved: Int?
}

/// One actor owns the registry. No nested DispatchQueue touching Published properties.
@MainActor final class AgentRegistry: ObservableObject {
    @Published private(set) var sessions: [AgentSession] = []
    private var values: [String: AgentSession] = [:]
    func ingest(_ event: AgentEvent) {
        guard event.isSupported else { return }
        let key = event.provider + ":" + event.id
        var session = values[key] ?? AgentSession(id: key, provider: event.provider, providerName: ["codex":"Codex", "claude":"Claude Code", "cursor":"Cursor", "opencode":"OpenCode", "gemini":"Gemini CLI", "copilot":"GitHub Copilot CLI"][event.provider] ?? "Agent local", project: event.project)
        session.append(event)
        values[key] = session
        trim()
    }
    func trim(now: Date = Date()) {
        values = values.filter { now.timeIntervalSince($0.value.updatedAt) < 86400 }
        let sorted = values.values.sorted { $0.updatedAt > $1.updatedAt }
        sessions = Array(sorted.prefix(128))
        values = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
    }
    func clear() { values = [:]; sessions = [] }
    func remove(provider: String) { values = values.filter { $0.value.provider != provider }; trim() }
    func restore(_ sessions: [AgentSession]) {
        for session in sessions.prefix(128) {
            guard session.events.count <= 64, session.events.allSatisfy({ $0.isSupported && $0.provider == session.provider && session.id == $0.provider + ":" + $0.id }) else { continue }
            var restored = session
            restored.events.sort { $0.updatedAt > $1.updatedAt }
            values[restored.id] = restored
        }
        trim()
    }
}


/// Small opt-in metadata snapshot. Never includes a command, question or diff content.
enum SessionHistory {
    static var url: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AIAgents/history.json") }
    static func load(from url: URL = url) -> [AgentSession] {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attributes[.size] as? Int ?? Int.max) <= 2_097_152,
              attributes[.type] as? FileAttributeType == .typeRegular,
              let data = try? Data(contentsOf: url), let sessions = try? JSONDecoder().decode([AgentSession].self, from: data) else { return [] }
        return sessions.prefix(128).compactMap { session in
            guard session.events.count <= 64, session.events.allSatisfy(\.isSupported) else { return nil }
            return session
        }
    }
    static func save(_ sessions: [AgentSession], to url: URL = url) {
        guard let data = try? JSONEncoder().encode(Array(sessions.prefix(128))), data.count <= 2_097_152 else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { /* No sensitive data logged. */ }
    }
    static func clear(at url: URL = url) { try? FileManager.default.removeItem(at: url) }
}

