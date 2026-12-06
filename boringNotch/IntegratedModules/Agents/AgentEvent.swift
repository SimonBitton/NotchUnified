import Foundation

/// Deliberately excludes prompts, tool arguments, replies and credentials.
struct AgentEvent: Codable, Identifiable, Equatable, Sendable {
    enum Status: String, Codable, Sendable { case working, waiting, completed, failed, ended }
    let id: String
    let provider: String
    let project: String
    let status: Status
    let updatedAt: Date
    var threadID: String? = nil
    let eventID: UUID
    var detail: AgentEventDetail? = nil
    var agentState: AgentState { detail?.state ?? AgentState(from: status) }
    var isSupported: Bool {
        (["codex", "claude", "cursor", "opencode", "gemini", "copilot"].contains(provider) || provider.range(of: "^app-[a-f0-9]{24}$", options: .regularExpression) != nil) && !id.isEmpty && id.count <= 128 && project.count <= 160 && (detail?.isValid ?? true)
    }
    var liveDeadline: Date? {
        guard status == .working || status == .waiting else { return nil }
        return updatedAt.addingTimeInterval(600)
    }

    func isLive(at date: Date) -> Bool {
        liveDeadline.map { date < $0 } ?? false
    }
    static func decode(_ data: Data, now: Date = Date()) -> AgentEvent? {
        guard data.count <= 16384, let value = try? JSONDecoder().decode(Self.self, from: data),
              value.isSupported, value.updatedAt <= now.addingTimeInterval(60),
              value.updatedAt > now.addingTimeInterval(-604800) else { return nil }
        return value
    }
}

/// Notify on a transition into a fresh waiting state, never on every heartbeat or at startup.
enum AgentAttentionPolicy {
    static func requests(previous: [AgentEvent], current: [AgentEvent], now: Date = Date()) -> [AgentEvent] {
        current.filter { event in
            event.isSupported && event.status == .waiting && event.isLive(at: now) &&
            !previous.contains { $0.id == event.id && $0.status == .waiting && $0.isLive(at: now) }
        }
    }
}

/// Activity excludes recent completions; those belong to history even within the same project.
enum AgentActivityPresentation {
    static func visible(_ events: [AgentEvent], history: Bool, now: Date) -> [AgentEvent] {
        events.filter { history || $0.isLive(at: now) }
    }
}

/// Completion acknowledgement is per discussion and per turn, never per provider.
enum AgentRoomSection: String, CaseIterable {
    case working = "En cours"
    case attention = "À vérifier"
    case unread = "Terminés"

    static let completionLifetime: TimeInterval = 24 * 60 * 60

    static func completionDeadline(for event: AgentEvent) -> Date? {
        guard event.status == .completed else { return nil }
        return event.updatedAt.addingTimeInterval(completionLifetime)
    }

    func contains(_ event: AgentEvent, now: Date, readAt: Date?, codexUnread: Set<String>?) -> Bool {
        switch self {
        case .working: return event.status == .working && event.isLive(at: now)
        case .attention:
            return event.status == .waiting || event.status == .failed || (event.status == .working && !event.isLive(at: now))
        case .unread:
            guard let deadline = Self.completionDeadline(for: event), now < deadline else { return false }
            // A successful explicit opening acknowledges this response even if the
            // client's persisted unread snapshot is delayed or unavailable.
            if let readAt, readAt.timeIntervalSince1970 >= event.updatedAt.timeIntervalSince1970 { return false }
            if event.provider == "codex", let thread = event.threadID, let codexUnread {
                return codexUnread.contains(thread)
            }
            return readAt.map { $0.timeIntervalSince1970 < event.updatedAt.timeIntervalSince1970 } ?? true
        }
    }
}

/// Initial snapshots hydrate the UI silently; only events produced since listening began can alert.
enum AgentAlertPolicy {
    static func canAlert(_ event: AgentEvent, since startedAt: Date, now: Date = Date()) -> Bool {
        event.updatedAt.timeIntervalSince1970 >= startedAt.timeIntervalSince1970 && event.updatedAt <= now.addingTimeInterval(60)
    }
}

enum AgentState: String, Codable, CaseIterable, Sendable, Equatable {
    case idle                 = "idle"
    case thinking             = "thinking"
    case working              = "working"
    case reading              = "reading"
    case editing              = "editing"
    case executing            = "executing"
    case waitingPermission    = "waiting_permission"
    case waitingInput         = "waiting_input"
    case completed            = "completed"
    case failed               = "failed"
    case disconnected         = "disconnected"

    /// L'état implique une activité en cours (à l'exclusion de idle/terminal).
    var isActive: Bool {
        switch self {
        case .idle, .completed, .failed, .disconnected:
            return false
        case .thinking, .working, .reading, .editing, .executing, .waitingPermission, .waitingInput:
            return true
        }
    }

    /// L'état requiert l'attention immédiate de l'utilisateur.
    var requiresAttention: Bool {
        switch self {
        case .waitingPermission, .waitingInput, .failed:
            return true
        default:
            return false
        }
    }

    /// Titre localisé pour l'affichage.
    var localizedTitle: String {
        switch self {
        case .idle:             return NSLocalizedString("Inactif", comment: "Agent state: idle")
        case .thinking:         return NSLocalizedString("Réflexion", comment: "Agent state: thinking")
        case .working:          return NSLocalizedString("En cours", comment: "Agent state: working")
        case .reading:          return NSLocalizedString("Lecture", comment: "Agent state: reading")
        case .editing:          return NSLocalizedString("Édition", comment: "Agent state: editing")
        case .executing:        return NSLocalizedString("Exécution", comment: "Agent state: executing")
        case .waitingPermission: return NSLocalizedString("En attente d'autorisation", comment: "Agent state: waiting for permission")
        case .waitingInput:     return NSLocalizedString("En attente d'entrée", comment: "Agent state: waiting for input")
        case .completed:        return NSLocalizedString("Terminé", comment: "Agent state: completed")
        case .failed:           return NSLocalizedString("Échec", comment: "Agent state: failed")
        case .disconnected:     return NSLocalizedString("Déconnecté", comment: "Agent state: disconnected")
        }
    }

    /// Nom du symbole SFML pour l'icône.
    var systemSymbol: String {
        switch self {
        case .idle:             return "circle"
        case .thinking:         return "brain"
        case .working:          return "bolt.fill"
        case .reading:          return "doc.text.magnifyingglass"
        case .editing:          return "pencil"
        case .executing:        return "play.fill"
        case .waitingPermission: return "hand.raised.fill"
        case .waitingInput:     return "keyboard"
        case .completed:        return "checkmark.circle.fill"
        case .failed:           return "exclamationmark.triangle.fill"
        case .disconnected:     return "wifi.slash"
        }
    }
}

// MARK: - Mapping vers l'ancien AgentEvent.Status (rétro-compatibilité)

extension AgentState {
    init(from status: AgentEvent.Status) {
        switch status {
        case .working:   self = .working
        case .waiting:   self = .waitingInput
        case .completed: self = .completed
        case .failed:    self = .failed
        case .ended:     self = .disconnected
        }
    }

    var legacyStatus: AgentEvent.Status {
        switch self {
        case .working:   return .working
        case .waitingInput, .waitingPermission: return .waiting
        case .completed: return .completed
        case .failed:    return .failed
        case .thinking, .reading, .editing, .executing: return .working
        case .idle, .disconnected: return .ended
        }
    }
}

/// Sanitized optional metadata; no commands, prompts or replies are persisted.
struct AgentEventDetail: Codable, Equatable, Sendable {
    var state: AgentState?
    var cwd: String?
    var model: String?
    var action: String?
    var file: String?
    var tokens: Int?
    var added: Int?
    var removed: Int?
    var isValid: Bool {
        (cwd.map { $0.hasPrefix("/") && $0.utf8.count <= 4096 && !$0.contains("\0") } ?? true) &&
        (model?.count ?? 0) <= 128 && (action?.count ?? 0) <= 128 && (file?.count ?? 0) <= 4096 &&
        [tokens, added, removed].allSatisfy { $0.map { $0 >= 0 && $0 < 1_000_000_000 } ?? true }
    }
}
