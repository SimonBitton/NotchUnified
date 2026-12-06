import Foundation
import CryptoKit
import Combine

struct HookPlan: Identifiable {
    let id = UUID()
    let provider: String
    let url: URL
    let before: Data?
    let after: Data?
    let operation: String
    var summary: String {
        "\(operation) · \(provider)\n\(url.path)\n\nAVANT\n\(before.flatMap { String(data: $0, encoding: .utf8) } ?? "(absent)")\n\nAPRÈS\n\(after.flatMap { String(data: $0, encoding: .utf8) } ?? "(supprimé)")"
    }
}

/// Pure config planning, usable in a temporary HOME. No writes during preview.
enum HookConfiguration {
    static func relativePath(_ provider: String) throws -> String {
        switch provider {
        case "claude": return ".claude/settings.json"
        case "cursor": return ".cursor/hooks.json"
        case "codex": return ".codex/config.toml"
        case "opencode": return ".config/opencode/plugins/notch-unified.js"
        case "gemini": return ".gemini/settings.json"
        case "copilot": return ".copilot/hooks/notch-unified.json"
        default: throw CocoaError(.featureUnsupported)
        }
    }
    static func read(_ url: URL) throws -> Data? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw CocoaError(.fileReadNoPermission)
        }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_uid == getuid(), info.st_size <= 524288 else { throw CocoaError(.fileReadCorruptFile) }
        return try Data(contentsOf: url)
    }
    static func plan(provider: String, install: Bool, home: URL = FileManager.default.homeDirectoryForCurrentUser, helper: String = AgentHooks.helper) throws -> HookPlan {
        if install, !FileManager.default.isExecutableFile(atPath: helper) { throw CocoaError(.fileNoSuchFile) }
        let url = home.appendingPathComponent(try relativePath(provider))
        let before = try read(url)
        let after: Data?
        if provider == "codex" {
            // Passive Codex observation is preferred. Preserve any existing notify.
            let sandbox = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: sandbox) }
            let temporary = sandbox.appendingPathComponent(".codex/config.toml")
            try FileManager.default.createDirectory(at: temporary.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let before { try before.write(to: temporary) }
            if install { guard try AgentHooks.connectCodex(home: sandbox, helperPath: helper) else { throw CocoaError(.fileWriteFileExists) } }
            else if before != nil { try AgentHooks.disconnectCodex(home: sandbox, helperPath: helper) }
            after = try read(temporary)
        } else if provider == "opencode" {
            if let before, !String(decoding: before, as: UTF8.self).hasPrefix("// Notch Unified local events") { throw CocoaError(.fileWriteFileExists) }
            after = install ? Data(try ((OpenCodeHooks.desktopMajorVersion ?? 1) >= 2 ? OpenCodeHooks.pluginV2(helper: helper) : OpenCodeHooks.plugin(helper: helper)).utf8) : nil
        } else {
            after = try json(provider: provider, original: before, install: install, helper: helper)
        }
        return HookPlan(provider: provider, url: url, before: before, after: after, operation: install ? "Installer les hooks" : "Retirer les hooks Notch")
    }
    static func json(provider: String, original: Data?, install: Bool, helper: String) throws -> Data? {
        guard ["claude", "cursor", "gemini", "copilot"].contains(provider) else { throw CocoaError(.featureUnsupported) }
        var root: [String: Any] = [:]
        if let original {
            guard let object = try JSONSerialization.jsonObject(with: original) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
            root = object
        } else if !install { return nil }
        if let hooks = root["hooks"], !(hooks is [String: Any]) { throw CocoaError(.fileReadCorruptFile) }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let states: [String: String]
        switch provider {
        case "claude": states = ["SessionStart":"idle", "UserPromptSubmit":"thinking", "PreToolUse":"working", "PostToolUse":"working", "PermissionRequest":"waiting_permission", "Stop":"completed", "StopFailure":"failed", "SessionEnd":"disconnected"]
        case "cursor": states = ["beforeSubmitPrompt":"thinking", "preToolUse":"working", "postToolUse":"working", "stop":"completed", "sessionEnd":"disconnected"]
        case "gemini": states = ["SessionStart":"idle", "BeforeAgent":"thinking", "BeforeTool":"working", "AfterTool":"working", "AfterAgent":"completed", "SessionEnd":"disconnected"]
        default: states = ["sessionStart":"idle", "userPromptSubmitted":"thinking", "preToolUse":"working", "postToolUse":"working", "agentStop":"completed", "errorOccurred":"failed", "sessionEnd":"disconnected"]
        }
        let prefix = "'" + helper.replacingOccurrences(of: "'", with: "'\\''") + "' " + provider + " "
        // Exact commands only, including legacy statuses. Never delete sibling hooks.
        let commands = Set((AgentState.allCases.map(\.rawValue) + ["waiting", "ended"]).map { prefix + $0 })
        for (event, state) in states {
            if let entries = hooks[event], !(entries is [[String: Any]]) { throw CocoaError(.fileReadCorruptFile) }
            var entries = hooks[event] as? [[String: Any]] ?? []
            entries = entries.compactMap { entry in
                var value = entry
                if provider == "cursor" || provider == "copilot" {
                    if let command = value[provider == "copilot" ? "bash" : "command"] as? String, commands.contains(command) { return nil }
                } else if let children = value["hooks"] as? [[String: Any]] {
                    let kept = children.filter { !commands.contains($0["command"] as? String ?? "") }
                    if kept.count != children.count { if kept.isEmpty { return nil }; value["hooks"] = kept }
                }
                return value
            }
            if install {
                let command = prefix + state
                if provider == "cursor" { entries.append(["command":command]) }
                else if provider == "copilot" { entries.append(["type":"command", "bash":command, "timeoutSec":3]) }
                else { entries.append(["hooks":[["type":"command", "command":command, "timeout":state == "waiting_permission" ? 120 : 3]]]) }
            }
            if entries.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = entries }
        }
        root["hooks"] = hooks
        if provider == "cursor" || provider == "copilot" {
            if let version = root["version"], (version as? Int) != 1 { throw CocoaError(.fileReadCorruptFile) }
            root["version"] = 1
        }
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }
    static func apply(_ plan: HookPlan, backupRoot: URL) throws -> URL? {
        guard try read(plan.url) == plan.before else { throw CocoaError(.fileWriteFileExists) }
        let backup = try ConfigurationBackup.backup(plan.url, root: backupRoot)
        try FileManager.default.createDirectory(at: plan.url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if let data = plan.after {
            try data.write(to: plan.url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: plan.url.path)
        } else if plan.before != nil { try FileManager.default.removeItem(at: plan.url) }
        return backup
    }
}

struct HookBackupRecord: Codable, Identifiable {
    var id: String { backup.path }
    let provider: String
    let original: URL
    let backup: URL
}
@MainActor final class HookManager: ObservableObject {
    static let shared = HookManager()
    @Published private(set) var backups: [HookBackupRecord] = []
    private let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AIAgents/backups")
    private init() {
        if let data = try? Data(contentsOf: root.appendingPathComponent("index.json")) { backups = (try? JSONDecoder().decode([HookBackupRecord].self, from: data)) ?? [] }
    }
    func isInstalled(for provider: String) -> Bool {
        guard let relative = try? HookConfiguration.relativePath(provider), let data = try? HookConfiguration.read(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(relative)),
              let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains(AgentHooks.helper)
    }
    func preview(_ provider: String, install: Bool) throws -> HookPlan {
        try HookConfiguration.plan(provider: provider, install: install)
    }
    func apply(_ plan: HookPlan) throws {
        // The settings sheet supplies the explicit consent for this exact snapshot.
        if let backup = try HookConfiguration.apply(plan, backupRoot: root) {
            backups.insert(.init(provider: plan.provider, original: plan.url, backup: backup), at: 0)
            try JSONEncoder().encode(backups).write(to: root.appendingPathComponent("index.json"), options: .atomic)
        }
        objectWillChange.send()
    }
    func restorePlan(_ record: HookBackupRecord) throws -> HookPlan {
        guard record.original == FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(try HookConfiguration.relativePath(record.provider)),
              record.backup.deletingLastPathComponent() == root, let after = try HookConfiguration.read(record.backup) else { throw CocoaError(.fileReadNoPermission) }
        return HookPlan(provider: record.provider, url: record.original, before: try HookConfiguration.read(record.original), after: after, operation: "Restaurer la sauvegarde (remplace le contenu actuel)")
    }
}
