import Foundation

/// Explicit user action, additive JSON merge, backup, and removal of only our own commands.
enum AgentHooks {
    static func isConfigured(provider: String, home: URL = FileManager.default.homeDirectoryForCurrentUser, helperPath: String = helper) -> Bool {
        guard ["claude", "cursor"].contains(provider), FileManager.default.isExecutableFile(atPath: helperPath) else { return false }
        let file = home.appendingPathComponent(provider == "claude" ? ".claude/settings.json" : ".cursor/hooks.json")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 524288,
              let data = try? Data(contentsOf: file), let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hooks = root["hooks"] as? [String: Any] else { return false }
        let quoted = "'" + helperPath.replacingOccurrences(of: "'", with: "'\\''") + "' " + provider + " "
        let required = provider == "claude" ? [("UserPromptSubmit", "working"), ("Stop", "completed")] : [("beforeSubmitPrompt", "working"), ("stop", "completed")]
        return required.allSatisfy { event, state in
            let entries = hooks[event] as? [[String: Any]] ?? []
            if provider == "cursor" { return entries.contains { $0["command"] as? String == quoted + state } }
            return entries.contains { entry in
                (entry["hooks"] as? [[String: Any]] ?? []).contains { $0["command"] as? String == quoted + state }
            }
        }
    }
    static var helper: String { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/NotchAgentBridge").path }
    static func configuration(provider: String, connect: Bool, home: URL = FileManager.default.homeDirectoryForCurrentUser, helperPath: String = helper) throws {
        let helper = helperPath
        guard ["claude", "cursor"].contains(provider), FileManager.default.isExecutableFile(atPath: helper) else { throw CocoaError(.fileNoSuchFile) }
        let relative = provider == "claude" ? ".claude/settings.json" : ".cursor/hooks.json"
        let url = home.appendingPathComponent(relative)
        let original = try? Data(contentsOf: url)
        if FileManager.default.fileExists(atPath: url.path), original == nil { throw CocoaError(.fileReadNoPermission) }
        var root: [String: Any] = [:]
        if let original {
            guard let parsed = try JSONSerialization.jsonObject(with: original) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
            root = parsed
            let backup = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".notch-backup-" + UUID().uuidString)
            try original.write(to: backup, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        }
        if let value = root["hooks"], !(value is [String: Any]) { throw CocoaError(.fileReadCorruptFile) }
        var hooks = root["hooks"] as? [String: Any] ?? [:]
        let states = provider == "claude" ? ["UserPromptSubmit": "working", "PreToolUse": "working", "PostToolUse": "working", "PermissionRequest": "waiting", "Stop": "completed", "StopFailure": "failed", "SessionEnd": "ended"] : ["beforeSubmitPrompt": "working", "preToolUse": "working", "postToolUse": "working", "stop": "completed", "sessionEnd": "ended"]
        for (event, state) in states {
            if let value = hooks[event], !(value is [[String: Any]]) { throw CocoaError(.fileReadCorruptFile) }
            var entries = hooks[event] as? [[String: Any]] ?? []
            let command = "'" + helper.replacingOccurrences(of: "'", with: "'\\''") + "' " + provider + " " + state
            // Only remove exact command entries created by this integration. Preserve sibling hooks.
            entries = entries.compactMap { entry in
                var entry = entry
                if provider == "cursor" {
                    if (entry["command"] as? String) == command { return nil }
                } else if let children = entry["hooks"] as? [[String: Any]] {
                    let kept = children.filter { ($0["command"] as? String) != command }
                    if kept.count != children.count {
                        if kept.isEmpty { return nil }
                        entry["hooks"] = kept
                    }
                }
                return entry
            }
            if connect {
                if provider == "claude" { entries.append(["hooks": [["type": "command", "command": command, "timeout": 3]]]) }
                else { entries.append(["command": command]) }
            }
            hooks[event] = entries
        }
        root["hooks"] = hooks
        if provider == "cursor" {
            if let version = root["version"] as? Int, version != 1 { throw CocoaError(.fileReadCorruptFile) }
            root["version"] = 1
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    static func connectCodex(home: URL = FileManager.default.homeDirectoryForCurrentUser, helperPath: String = helper) throws -> Bool {
        let codexSnippet = snippet(helperPath)
        guard FileManager.default.isExecutableFile(atPath: helperPath) else { throw CocoaError(.fileNoSuchFile) }
        let url = home.appendingPathComponent(".codex/config.toml")
        let original: Data
        if FileManager.default.fileExists(atPath: url.path) { original = try Data(contentsOf: url) }
        else { original = Data() }
        guard let text = String(data: original, encoding: .utf8) else { throw CocoaError(.fileReadCorruptFile) }
        if text.hasPrefix(codexSnippet + "\n") { return true }
        // Conservatively preserve every existing notify, including profile-specific definitions.
        guard text.range(of: "(?m)^\\s*notify\\s*=", options: .regularExpression) == nil else { return false }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !original.isEmpty {
            let backup = url.appendingPathExtension("notch-backup-" + UUID().uuidString)
            try original.write(to: backup, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        }
        try Data((codexSnippet + "\n" + text).utf8).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return true
    }
    static func disconnectCodex(home: URL = FileManager.default.homeDirectoryForCurrentUser, helperPath: String = helper) throws {
        let codexSnippet = snippet(helperPath)
        let url = home.appendingPathComponent(".codex/config.toml")
        let text = try String(contentsOf: url, encoding: .utf8)
        let prefix = codexSnippet + "\n"
        guard text.hasPrefix(prefix) else { return }
        try Data(text.dropFirst(prefix.count).utf8).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    static var codexSnippet: String { snippet(helper) }
    private static func snippet(_ helperPath: String) -> String {
        let path = helperPath.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "notify = [\"\(path)\", \"codex\", \"completed\"]"
    }
}
