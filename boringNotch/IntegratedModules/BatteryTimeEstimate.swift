import Foundation

/// System estimates use minutes; unavailable values must never appear as zero hours.
enum BatteryTimeEstimate: Equatable {
    case remaining(Int)
    case charging(Int)
    case calculating
    case full
    case paused
    case unavailable

    static func resolve(available: Bool, pluggedIn: Bool, charging: Bool,
                        percentage: Float, minutesToEmpty: Int?, minutesToFull: Int?) -> Self {
        guard available else { return .unavailable }
        if pluggedIn {
            if percentage >= 100 { return .full }
            guard charging else { return .paused }
            if let minutes = validMinutes(minutesToFull) { return .charging(minutes) }
        } else if let minutes = validMinutes(minutesToEmpty) {
            return .remaining(minutes)
        }
        return .calculating
    }

    static func validMinutes(_ minutes: Int?) -> Int? {
        guard let minutes, minutes > 0 else { return nil }
        return minutes
    }

    static func minutes(fromSeconds seconds: Double) -> Int? {
        guard seconds.isFinite, seconds > 0, seconds < Double(Int.max) else { return nil }
        return Int(ceil(seconds / 60))
    }

    private static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(remainder) min" }
        if remainder == 0 { return "\(hours) h" }
        return String(format: "%d h %02d", hours, remainder)
    }

    var compactText: String {
        switch self {
        case .remaining(let minutes): return "≈ " + Self.duration(minutes)
        case .charging(let minutes): return "100 % · ≈ " + Self.duration(minutes)
        case .calculating: return "Calcul…"
        case .full: return "Chargée"
        case .paused: return "En pause"
        case .unavailable: return "Indisponible"
        }
    }

    var detailText: String {
        switch self {
        case .remaining(let minutes): return "Autonomie estimée : " + Self.duration(minutes)
        case .charging(let minutes): return "100 % dans environ " + Self.duration(minutes)
        case .calculating: return "Estimation en cours…"
        case .full: return "Batterie chargée à 100 %"
        case .paused: return "Sur secteur · recharge en pause"
        case .unavailable: return "Estimation indisponible"
        }
    }

    var symbol: String {
        switch self {
        case .remaining: return "clock"
        case .charging: return "bolt.fill"
        case .full: return "checkmark.circle"
        case .paused: return "pause.circle"
        case .calculating, .unavailable: return "clock.badge.questionmark"
        }
    }
}
