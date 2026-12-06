import Foundation
import AppKit

@MainActor class BaseMonitorProvider: AgentProvider {
    let providerId: String
    let displayName: String
    let iconSymbol: String
    let executable: String
    let bundleIDs: [String]
    init(_ id: String, _ name: String, _ symbol: String, _ executable: String, _ bundles: [String] = []) {
        providerId = id; displayName = name; iconSymbol = symbol; self.executable = executable; bundleIDs = bundles
    }
    var isInstalled: Bool {
        if bundleIDs.contains(where: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }) { return true }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init) + ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin", home + "/.bun/bin"]
        return paths.filter { $0.hasPrefix("/") }.contains { FileManager.default.isExecutableFile(atPath: $0 + "/" + executable) }
    }
    var isConnected: Bool {
        AgentSessionManager.shared.isEnabled && AgentSessionManager.shared.providerEnabled(providerId) &&
        AgentSessionManager.shared.sessions.contains { $0.provider == providerId && $0.isActive }
    }
    func hooksInstalled() -> Bool { HookManager.shared.isInstalled(for: providerId) }
    var limitation: String {
        switch providerId {
        case "codex": return "Lecture locale Codex existante, sans hook requis. Les autorisations et questions se traitent dans Codex."
        case "claude": return "Permissions et questions à choix via un hook PermissionRequest et le socket actif. À l’expiration, retour au terminal."
        case "cursor": return "Monitoring par hooks ; décisions et questions dans Cursor."
        case "opencode": return "Plugin 1.x/2.x existant ; décisions et questions dans OpenCode."
        case "gemini": return "Monitoring par hooks Gemini ; permissions et questions dans le CLI."
        case "copilot": return "Monitoring du CLI copilot par hooks personnels ; permissions dans le CLI. gh seul ne suffit pas."
        default: return "Monitoring local compatible."
        }
    }
}
@MainActor final class CodexProvider: BaseMonitorProvider {
    static let shared = CodexProvider()
    private init() { super.init("codex", "Codex", "terminal.fill", "codex", ["com.openai.codex"]) }
}
@MainActor final class ClaudeCodeProvider: BaseMonitorProvider {
    static let shared = ClaudeCodeProvider()
    private init() { super.init("claude", "Claude Code", "asterisk.circle", "claude") }
}
@MainActor final class CursorProvider: BaseMonitorProvider {
    static let shared = CursorProvider()
    private init() { super.init("cursor", "Cursor", "cursorarrow.rays", "cursor", ["com.todesktop.230313mzl4w4u92"]) }
}
@MainActor final class OpenCodeProvider: BaseMonitorProvider {
    static let shared = OpenCodeProvider()
    private init() { super.init("opencode", "OpenCode", "curlybraces", "opencode", ["ai.opencode.desktop"]) }
}
@MainActor final class GeminiCLIProvider: BaseMonitorProvider {
    static let shared = GeminiCLIProvider()
    private init() { super.init("gemini", "Gemini CLI", "sparkles", "gemini") }
}
@MainActor final class CopilotCLIProvider: BaseMonitorProvider {
    static let shared = CopilotCLIProvider()
    private init() { super.init("copilot", "GitHub Copilot CLI", "chevron.left.forwardslash.chevron.right", "copilot") }
}
