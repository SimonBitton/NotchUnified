import Foundation

// A small local-only relay. It never returns permission decisions or copies tool input.
let fm = FileManager.default
let arguments = Array(CommandLine.arguments.dropFirst())
#if NOTCH_AI_TESTING
let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["NOTCH_AI_TEST_HOME"]!)
#else
let home = fm.homeDirectoryForCurrentUser
#endif
let root = home.appendingPathComponent("Library/Application Support/NotchUnified/AI", isDirectory: true)
let browserID = "ppenepaoicjpkpilomfmbokkbdcmkdpp"

func writeEvent(provider: String, session: String, state: String, title: String, message: String,
                source: String, url: String? = nil, request: String? = nil) throws {
    guard ["codex", "claude", "gemini", "chatgpt"].contains(provider), !session.isEmpty else { return }
    let inbox = root.appendingPathComponent("inbox", isDirectory: true)
    try fm.createDirectory(at: inbox, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var event: [String: Any] = ["id": UUID().uuidString, "provider": provider, "session": String(session.prefix(256)),
        "state": state, "title": String(title.prefix(100)), "message": String(message.prefix(240)),
        "source": source, "createdAt": Date().timeIntervalSinceReferenceDate]
    if let url, let parsed = URL(string: url), parsed.scheme == "https",
       ["chatgpt.com", "chat.openai.com", "claude.ai", "gemini.google.com"].contains(parsed.host ?? ""),
       parsed.user == nil, parsed.password == nil, parsed.port == nil {
        var components = URLComponents(url: parsed, resolvingAgainstBaseURL: false)
        components?.query = nil; components?.fragment = nil
        event["url"] = components?.url?.absoluteString
    }
    if let request { event["request"] = String(request.prefix(100)) }
    let file = inbox.appendingPathComponent("\(Int64(Date().timeIntervalSince1970 * 1000000))-\(UUID().uuidString).json")
    try JSONSerialization.data(withJSONObject: event).write(to: file, options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
}

func readJSON() throws -> [String: Any] {
    var buffer = Data()
    while let chunk = try FileHandle.standardInput.read(upToCount: 8192), !chunk.isEmpty {
        buffer.append(chunk)
        guard buffer.count <= 1048576 else { throw CocoaError(.fileReadTooLarge) }
    }
    return (try JSONSerialization.jsonObject(with: buffer)) as? [String: Any] ?? [:]
}

func handleHook() throws {
    guard arguments.count >= 3 else { return }
    let provider = arguments[1], kind = arguments[2], input = try readJSON()
    guard let session = input["session_id"] as? String, !session.isEmpty else { return }
    let tool = input["tool_name"] as? String ?? ""
    let notification = input["notification_type"] as? String ?? ""
    var state = "heartbeat", title = "", request: String?
    switch kind {
    case "PermissionRequest": state = "attention"; title = "Autorisation demandée"; request = tool
    case "PreToolUse":
        if ["AskUserQuestion", "request_user_input", "functions.request_user_input"].contains(tool) {
            state = "attention"; title = "Une réponse est attendue"; request = tool
        } else { return }
    case "Notification":
        guard ["permission_prompt", "elicitation_dialog", "ToolPermission"].contains(notification) else { return }
        state = "attention"; title = "Ton action est attendue"; request = tool.isEmpty ? nil : tool
    case "PostToolUse", "AfterTool": state = "resolved"; request = tool.isEmpty ? nil : tool
    case "UserPromptSubmit", "BeforeAgent", "SessionEnd", "Stop", "AfterAgent", "Interrupt": state = "resolved"
    case "SessionStart": break
    default: return
    }
    let workspace = (input["cwd"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? ""
    let detail = workspace.isEmpty ? "Reviens dans l’outil pour continuer." : "Projet \(workspace) · reviens dans l’outil pour continuer."
    try writeEvent(provider: provider, session: session, state: state, title: title, message: detail, source: "terminal", request: request)
}

func readExactly(_ count: Int) throws -> Data {
    var result = Data()
    while result.count < count {
        guard let data = try FileHandle.standardInput.read(upToCount: count - result.count), !data.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        result.append(data)
    }
    return result
}

func handleBrowser() throws {
    guard arguments.first == "chrome-extension://\(browserID)/" else { throw CocoaError(.fileReadNoPermission) }
    let header = try readExactly(4)
    let length = header.enumerated().reduce(UInt32(0)) { $0 | (UInt32($1.element) << ($1.offset * 8)) }
    guard length > 0, length <= 16384 else { throw CocoaError(.fileReadTooLarge) }
    let data = try readExactly(Int(length))
    guard let input = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let provider = input["provider"] as? String, let session = input["session"] as? String,
          let state = input["state"] as? String, ["attention", "resolved", "heartbeat"].contains(state) else { return }
    try writeEvent(provider: provider, session: session, state: state, title: "Une action est attendue dans le navigateur",
                   message: "Ouvre la conversation pour répondre ou vérifier la demande.", source: "browser", url: input["url"] as? String)
    let response = Data("{\"ok\":true}".utf8)
    var responseLength = UInt32(response.count).littleEndian
    try FileHandle.standardOutput.write(contentsOf: withUnsafeBytes(of: &responseLength) { Data($0) })
    try FileHandle.standardOutput.write(contentsOf: response)
}

func shellQuote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }

func installHooks(app: URL) throws {
    let binary = app.appendingPathComponent("Contents/Resources/notch-ai-bridge").path
    let configs: [(String, String, [String: String])] = [
        ("codex", ".codex/hooks.json", ["PermissionRequest": "", "PreToolUse": "^(request_user_input|functions\\.request_user_input)$", "PostToolUse": "", "UserPromptSubmit": "", "SessionStart": "", "SessionEnd": "", "Stop": "", "Interrupt": ""]),
        ("claude", ".claude/settings.json", ["PermissionRequest": "", "PreToolUse": "^AskUserQuestion$", "PostToolUse": "", "Notification": "permission_prompt|elicitation_dialog", "UserPromptSubmit": "", "SessionStart": "", "SessionEnd": "", "Stop": ""]),
        ("gemini", ".gemini/settings.json", ["Notification": "ToolPermission", "AfterTool": ".*", "BeforeAgent": "", "AfterAgent": "", "SessionStart": "", "SessionEnd": ""])
    ]
    for (provider, path, definitions) in configs {
        let file = home.appendingPathComponent(path)
        var config: [String: Any] = [:]
        if fm.fileExists(atPath: file.path) {
            let data = try Data(contentsOf: file)
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CocoaError(.coderReadCorrupt) }
            config = parsed
            let backup = file.appendingPathExtension("notch-ai-backup")
            if !fm.fileExists(atPath: backup.path) {
                try fm.copyItem(at: file, to: backup)
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
        }
        if let hooks = config["hooks"], !(hooks is [String: Any]) { throw CocoaError(.coderReadCorrupt) }
        var hooks = config["hooks"] as? [String: Any] ?? [:]
        for (event, matcher) in definitions {
            if let existing = hooks[event], !(existing is [[String: Any]]) { throw CocoaError(.coderReadCorrupt) }
            var groups = hooks[event] as? [[String: Any]] ?? []
            // Remove only our previous hook, preserving third-party commands even in a shared group.
            groups = groups.compactMap { group in
                var copy = group
                if let handlers = group["hooks"] as? [[String: Any]] {
                    let kept = handlers.filter { !(($0["command"] as? String ?? "").contains("notch-ai-bridge' --hook ")) }
                    if kept.isEmpty { return nil }
                    copy["hooks"] = kept
                }
                return copy
            }
            let command = "\(shellQuote(binary)) --hook \(provider) \(event)"
            let handler: [String: Any] = ["type": "command", "command": command, "timeout": provider == "gemini" ? 3000 : 3]
            groups.append(["matcher": matcher, "hooks": [handler]])
            hooks[event] = groups
        }
        config["hooks"] = hooks
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]).write(to: file, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    print("Codex, Claude Code et Gemini CLI connectés. Recharge les sessions. Dans Codex, vérifie et approuve les hooks si demandé. Les réglages et notifications existants sont conservés.")
}

func installBrowser(app: URL) throws {
    let file = home.appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts/local.simon.notch_ai.json")
    let manifest: [String: Any] = ["name": "local.simon.notch_ai", "description": "Alertes IA locales dans Notch",
        "path": app.appendingPathComponent("Contents/Resources/notch-ai-bridge").path,
        "type": "stdio", "allowed_origins": ["chrome-extension://\(browserID)/"]]
    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: file, options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    print("Relais Chrome prêt. Charge l’extension du dossier BrowserBridge dans Chrome → Extensions → Mode développeur → Charger l’extension non empaquetée. Puis recharge les pages IA.")
}

do {
    if arguments.first == "--hook" { try handleHook() }
    else if arguments.first == "--install-hooks", arguments.count == 2 { try installHooks(app: URL(fileURLWithPath: arguments[1])) }
    else if arguments.first == "--install-browser", arguments.count == 2 { try installBrowser(app: URL(fileURLWithPath: arguments[1])) }
    else { try handleBrowser() }
} catch {
    // A notification failure must never change the agent's approval behavior.
    if arguments.first?.hasPrefix("--install-") == true {
        print("Connexion interrompue : \(error.localizedDescription). Aucun réglage illisible n’a été remplacé.")
        exit(1)
    }
    exit(0)
}
