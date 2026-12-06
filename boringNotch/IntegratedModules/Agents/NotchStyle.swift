import SwiftUI

@MainActor final class NotchStyle: ObservableObject {
    static let shared = NotchStyle()
    @Published var colorful: Bool { didSet { UserDefaults.standard.set(colorful, forKey: "notch.colorful") } }
    @Published var panelTheme: String { didSet { UserDefaults.standard.set(panelTheme, forKey: "notch.panelTheme") } }
    @Published var hiddenModules: [String] { didSet { UserDefaults.standard.set(hiddenModules, forKey: "notch.hiddenModules") } }
    init() {
        colorful = UserDefaults.standard.object(forKey: "notch.colorful") as? Bool ?? true
        panelTheme = UserDefaults.standard.string(forKey: "notch.panelTheme") ?? "dark"
        hiddenModules = UserDefaults.standard.stringArray(forKey: "notch.hiddenModules") ?? []
    }
    func tint(_ view: NotchViews) -> Color {
        guard colorful else { return .white }
        switch view {
        case .home: return .pink
        case .calendar: return .red
        case .shelf: return .blue
        case .teleprompter: return .purple
        case .awake: return .mint
        case .cables: return .orange
        case .reminders: return .yellow
        case .integrations: return .cyan
        case .systemMetrics: return .green
        case .camera: return .teal
        case .agents: return .indigo
        case .timeTools: return .orange
        case .gadgets: return .purple
        case .clipboardHistory: return .brown
        }
    }
    func isVisible(_ view: NotchViews) -> Bool { !hiddenModules.contains(String(describing: view)) }
    func setVisible(_ view: NotchViews, _ visible: Bool) {
        let key = String(describing: view)
        hiddenModules.removeAll { $0 == key }
        if !visible { hiddenModules.append(key) }
    }
}

struct NotchPanel: ViewModifier {
    @ObservedObject private var style = NotchStyle.shared
    func body(content: Content) -> some View {
        let scheme: ColorScheme = switch style.panelTheme {
        case "system": NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
        case "light": .light
        default: .dark
        }
        let shape = RoundedRectangle(cornerRadius: 13)
        content.padding(9)
            .background(scheme == .dark ? Color(white: 0.095) : Color(white: 0.95), in: shape)
            .overlay {
                shape.strokeBorder(scheme == .dark ? .white.opacity(0.10) : .black.opacity(0.13))
                    .allowsHitTesting(false)
            }
            .environment(\.colorScheme, scheme)
    }
}
extension View {
    func notchPanel() -> some View { modifier(NotchPanel()) }

    func notchDarkSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        return padding(.horizontal, 8)
            .background(.white.opacity(0.055), in: shape)
            .overlay { shape.strokeBorder(.white.opacity(0.09)).allowsHitTesting(false) }
    }
}

extension AgentEvent {
    var tint: Color {
        switch provider { case "claude": return .orange; case "cursor": return .purple; case "opencode": return .mint; case "gemini": return .blue; case "copilot": return .purple; default: return .cyan }
    }
    var providerSymbol: String {
        switch provider { case "codex": return "terminal.fill"; case "claude": return "asterisk"; case "cursor": return "cursorarrow.rays"; case "opencode": return "curlybraces"; case "gemini": return "sparkles"; case "copilot": return "chevron.left.forwardslash.chevron.right"; default: return "app.fill" }
    }
    var providerName: String {
        switch provider {
        case "claude": return "Claude Code"
        case "cursor": return "Cursor"
        case "codex": return "Codex"
        case "opencode": return "OpenCode"
        case "gemini": return "Gemini CLI"
        case "copilot": return "GitHub Copilot CLI"
        default: return AgentApplicationRegistry.load().first { $0.id == provider }?.name ?? "Agent local"
        }
    }
    var statusLabel: String {
        switch status { case .working: return "En cours"; case .waiting: return "Votre attention"; case .completed: return "Tour terminé"; case .failed: return "Erreur"; case .ended: return "Session fermée" }
    }
    var symbol: String {
        switch status { case .working: return "bolt.fill"; case .waiting: return "hand.raised.fill"; case .completed: return "checkmark.circle.fill"; case .failed: return "exclamationmark.triangle.fill"; case .ended: return "moon.fill" }
    }
}
