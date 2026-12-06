import Foundation

struct AIUsageWindow: Decodable, Sendable {
    let usedPercent: Double?
    let windowMinutes: Int?
    let resetsAt: Date?
    var title: String? = nil
    var quotaLimit: Double? = nil
    var quotaUnit: String? = nil
    var isSyntheticPlaceholder: Bool? = nil
    var validPercent: Double? {
        guard isSyntheticPlaceholder != true, let usedPercent, usedPercent.isFinite, usedPercent >= 0 else { return nil }
        return usedPercent
    }
}

struct AIUsageSnapshot: Decodable, Sendable {
    let primary: AIUsageWindow?
    let secondary: AIUsageWindow?
    let tertiary: AIUsageWindow?
    let updatedAt: Date?
    let accountEmail: String?
    var identity: AIAccountIdentity? = nil
    var loginMethod: String? = nil
    var accountOrganization: String? = nil
    var dataConfidence: String? = nil
    var details: [AIDetailSection]? = nil
    var providerCost: AIProviderBalance? = nil
    var windows: [(String, AIUsageWindow)] {
        [("Session", primary), ("Hebdomadaire", secondary), ("Période tertiaire", tertiary)]
            .compactMap { name, window in window.map { (name, $0) } }
    }
}

struct AIProviderUsage: Decodable, Sendable {
    let provider: String
    let usage: AIUsageSnapshot?
    var error: AIProviderError? = nil
    var source: String? = nil
    var status: AIProviderStatus? = nil
    var pace: AIPaceWindows? = nil
    var credits: AICredits? = nil
    static func decode(_ data: Data) throws -> [Self] {
        let decoder = IntegrationJSON.decoder()
        if let array = try? decoder.decode([Self].self, from: data) { return array }
        return [try decoder.decode(Self.self, from: data)]
    }
}

enum IntegrationStatus: Equatable {
    case idle, refreshing, ready, unavailable(String), failed(String)
    var text: String {
        switch self {
        case .idle: "En attente"
        case .refreshing: "Synchronisation…"
        case .ready: "Synchronisé"
        case .unavailable(let text), .failed(let text): text
        }
    }
}

enum IntegrationError: LocalizedError {
    case invalidData, timeout, outputLimit, authenticationRequired(String), commandFailed(Int32, Data = Data()), insomniaRefusal(String)
    var errorDescription: String? {
        switch self {
        case .authenticationRequired(let provider): "Connexion \(provider) nécessaire. Cliquez sur Connexion puis sur Actualiser. Réessayez aussi après une erreur réseau."
        case .invalidData: "Réponse non reconnue. Vérifiez la version et la configuration de l’application."
        case .timeout: "Délai dépassé. Vérifiez l’état dans l’application avant de réessayer."
        case .outputLimit: "Réponse trop volumineuse."
        case .insomniaRefusal(let reason): reason
        case .commandFailed(let code, _): "Commande refusée (code \(code)). Consultez l’application concernée."
        }
    }
}

struct InsomniaActivity: Equatable, Sendable {
    let endsAt: Date?
    static func decode(_ data: Data) throws -> Self {
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text == "no session is running" { return Self(endsAt: nil) }
        let prefix = "running until "
        guard text.hasPrefix(prefix), let dateText = text.dropFirst(prefix.count).split(separator: " ").first,
              let date = ISO8601DateFormatter().date(from: String(dateText)) else { throw IntegrationError.invalidData }
        return Self(endsAt: date)
    }
}

struct AIAccountIdentity: Decodable, Sendable {
    let accountEmail: String?
    let loginMethod: String?
    let accountOrganization: String?
}
struct AIProviderStatus: Decodable, Sendable {
    let indicator: String?
    let description: String?
    let updatedAt: Date?
}
struct AIPaceWindows: Decodable, Sendable {
    let primary: AIPace?
    let secondary: AIPace?
    let tertiary: AIPace?
    func window(_ index: Int) -> AIPace? {
        switch index { case 0: primary; case 1: secondary; default: tertiary }
    }
}
struct AIPace: Decodable, Sendable {
    let summary: String?
    let deltaPercent: Double?
    let expectedUsedPercent: Double?
    let willLastToReset: Bool?
    let etaSeconds: Double?
}
struct AICredits: Decodable, Sendable {
    let remaining: Double?
    let updatedAt: Date?
    let creditsAvailable: Bool?
    let balanceReadSucceeded: Bool?
    var validRemaining: Double? {
        guard creditsAvailable != false, balanceReadSucceeded != false,
              let remaining, remaining.isFinite, remaining >= 0 else { return nil }
        return remaining
    }
}
struct AIProviderBalance: Decodable, Sendable {
    let used: Double?
    let limit: Double?
    let balance: Double?
    let currencyCode: String?
    let period: String?
}
struct AIDetailSection: Decodable, Sendable {
    let title: String?
    let rows: [Row]?
    struct Row: Decodable, Sendable {
        let label: String
        let value: String
        let secondaryValue: String?
    }
}

struct CodexCostSnapshot: Decodable, Sendable {
    let provider: String
    let updatedAt: Date?
    let currencyCode: String?
    let sessionTokens: Int?
    let sessionCostUSD: Double?
    let last30DaysTokens: Int?
    let last30DaysCostUSD: Double?
    let historyDays: Int?
    let historyLabel: String?
    let historyCoverageIsEstablished: Bool?
    let provenance: String?
    let incompleteRequestCount: Int?
    let daily: [CodexCostDay]?
    let totals: CodexTokenTotals?
    let projects: [CodexCostProject]?
    let error: CodexCostError?
    static func decode(_ data: Data, provider: String = "codex") throws -> Self {
        let decoder = IntegrationJSON.decoder()
        let entries: [Self]
        if let array = try? decoder.decode([Self].self, from: data) { entries = array }
        else { entries = [try decoder.decode(Self.self, from: data)] }
        guard let codex = entries.first(where: { $0.provider == provider }), codex.error == nil else { throw IntegrationError.invalidData }
        return codex
    }
    /// Aggregate only supplied per-model token subtotals. Unknown token counts stay unknown.
    var models: [(name: String, tokens: Int?)] {
        let names = Set((daily ?? []).flatMap { ($0.modelsUsed ?? []) + ($0.modelBreakdowns ?? []).map(\.modelName) })
        return names.sorted().map { name in
            let rows = (daily ?? []).flatMap { $0.modelBreakdowns ?? [] }.filter { $0.modelName == name }
            let counts = rows.compactMap(\.totalTokens)
            var sum = 0
            let completeDays = (daily ?? []).filter { ($0.modelsUsed ?? []).contains(name) || ($0.modelBreakdowns ?? []).contains { $0.modelName == name } }
                .allSatisfy { day in (day.modelBreakdowns ?? []).contains { $0.modelName == name && $0.totalTokens != nil } }
            var valid = completeDays && !rows.isEmpty && counts.count == rows.count && counts.allSatisfy { $0 >= 0 }
            for count in counts {
                let result = sum.addingReportingOverflow(count)
                if result.overflow { valid = false; break }
                sum = result.partialValue
            }
            return (name, valid ? sum : nil)
        }.sorted { ($0.tokens ?? -1) > ($1.tokens ?? -1) }
    }
}
struct CodexCostError: Decodable, Sendable { let kind: String? }
struct CodexCostDay: Decodable, Sendable {
    let date: String
    let totalTokens: Int?
    let totalCost: Double?
    let modelsUsed: [String]?
    let modelBreakdowns: [CodexModelCost]?
}
struct CodexModelCost: Decodable, Sendable {
    let modelName: String
    let totalTokens: Int?
    let cost: Double?
}
struct CodexTokenTotals: Decodable, Sendable {
    let inputTokens: Int?
    let outputTokens: Int?
    let cacheReadTokens: Int?
    let cacheCreationTokens: Int?
    let reasoningTokens: Int?
    let totalTokens: Int?
}
struct CodexCostProject: Decodable, Sendable {
    let name: String
    let totalTokens: Int?
    let totalCost: Double?
}
enum IntegrationJSON {
    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            let format = ISO8601DateFormatter()
            format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = format.date(from: value) { return date }
            format.formatOptions = [.withInternetDateTime]
            guard let date = format.date(from: value) else { throw IntegrationError.invalidData }
            return date
        }
        return decoder
    }
}

/// Only known protocol refusals are translated. Never surface arbitrary process output or paths.
enum InsomniaCommandFailure {
    static func reason(_ output: Data) -> String? {
        let text = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        switch text {
        case "a session is already running; use extend": return "Une session est déjà active. Utilisez +15 min pour la prolonger."
        case "no session is running": return "Aucune session active à prolonger. Choisissez une durée puis Démarrer."
        case "Insomnia is not running", "Insomnia is not running; open the app first": return "Ouvrez Insomnia avant de piloter une session."
        default: return nil
        }
    }
}

struct AIProviderError: Decodable, Sendable {
    let kind: String?
    let message: String?
}
