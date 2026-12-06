import Foundation
import CryptoKit

/// Provider-specific input is reduced to safe metadata before it leaves the hook process.
enum AgentHookProjection {
    static let builtins = ["codex", "claude", "cursor", "opencode", "gemini", "copilot"]
    static func message(provider: String, state: AgentState, input: [String: Any], now: Date = Date()) -> AgentWireMessage? {
        guard builtins.contains(provider) || provider.range(of: "^app-[a-f0-9]{24}$", options: .regularExpression) != nil,
              let session = (input["session_id"] ?? input["conversation_id"] ?? input["thread-id"] ?? input["sessionId"]) as? String,
              !session.isEmpty, session.utf8.count <= 512 else { return nil }
        if provider == "codex", input["type"] as? String != "agent-turn-complete" { return nil }
        let cwd = input["cwd"] as? String ?? (input["workspace_roots"] as? [String])?.first ?? ""
        let project = String(URL(fileURLWithPath: cwd).lastPathComponent.prefix(160))
        let tool = input["tool_name"] as? String ?? input["toolName"] as? String ?? ""
        let arguments = input["tool_input"] as? [String: Any] ?? input["toolArgs"] as? [String: Any] ?? [:]
        var observed = state
        if input["status"] as? String == "error" { observed = .failed }
        if input["status"] as? String == "aborted" { observed = .disconnected }
        let tools: [String: AgentState] = ["Read":.reading, "Glob":.reading, "Grep":.reading, "read_file":.reading, "view":.reading, "Edit":.editing, "Write":.editing, "write_file":.editing, "replace":.editing, "edit":.editing, "Bash":.executing, "run_shell_command":.executing, "bash":.executing]
        let hook = input["hook_event_name"] as? String ?? ""
        if state == .working, !["PostToolUse", "AfterTool", "postToolUse"].contains(hook), let finer = tools[tool] { observed = finer }
        let id = SHA256.hash(data: Data((provider + ":" + session).utf8)).map { String(format: "%02x", $0) }.joined()
        let knownTool = tools[tool] != nil || tool == "AskUserQuestion"
        var detail = AgentEventDetail(state: observed, cwd: cwd.hasPrefix("/") ? cwd : nil, action: knownTool ? tool : nil)
        if let model = input["model"] as? String, model.range(of: "^[a-zA-Z0-9._:/-]{1,128}$", options: .regularExpression) != nil { detail.model = model }
        if observed == .editing || ["Edit", "Write", "write_file", "replace", "edit"].contains(tool) {
            if let file = (arguments["file_path"] ?? arguments["path"]) as? String, file.utf8.count <= 4096, !file.contains("\0") { detail.file = file }
        }
        let event = AgentEvent(id: id, provider: provider, project: project.isEmpty ? "Session locale" : project, status: observed.legacyStatus, updatedAt: now, eventID: UUID(), detail: detail)
        guard event.isSupported else { return nil }
        var message = AgentWireMessage(event: event)
        if provider == "claude", state == .waitingPermission, hook == "PermissionRequest" {
            let command: String
            if let shell = arguments["command"] as? String { command = shell }
            else if tool == "AskUserQuestion" { command = "Répondre aux questions de Claude Code" }
            else if let bytes = try? JSONSerialization.data(withJSONObject: arguments, options: [.sortedKeys]), let text = String(data: bytes, encoding: .utf8) { command = tool + "\n" + text }
            else { return message }
            var questions: [AgentQuestion] = []
            if tool == "AskUserQuestion" {
                guard let raw = arguments["questions"] as? [[String: Any]], !raw.isEmpty, raw.count <= 4 else { return message }
                for question in raw {
                    guard let text = question["question"] as? String, let options = question["options"] as? [[String: Any]] else { return message }
                    let labels = options.compactMap { $0["label"] as? String }
                    guard labels.count == options.count else { return message }
                    questions.append(.init(text: text, options: labels, multiple: question["multiSelect"] as? Bool ?? false))
                }
            }
            let payload = AgentPermissionPayload(command: command, tool: String(tool.prefix(128)), questions: questions)
            if payload.isValid { message.permission = payload }
        }
        return message
    }
    /// A reply has meaning only for the exact blocking PermissionRequest on this connection.
    static func output(reply: AgentWireReply?, message: AgentWireMessage, input: [String: Any]) -> Data? {
        guard message.event.provider == "claude", let permission = message.permission, let reply, reply.decision != .ask else { return nil }
        var decision: [String: Any] = ["behavior":reply.decision == .allow ? "allow" : "deny"]
        if reply.decision == .allow, !permission.questions.isEmpty {
            guard let answers = reply.answers, permission.accepts(answers), var updated = input["tool_input"] as? [String: Any] else { return nil }
            var formatted: [String: Any] = [:]
            for question in permission.questions {
                let picks = answers[question.text]!
                formatted[question.text] = question.multiple ? picks as Any : picks[0] as Any
            }
            updated["answers"] = formatted; decision["updatedInput"] = updated
        } else if reply.answers != nil { return nil }
        return try? JSONSerialization.data(withJSONObject: ["hookSpecificOutput":["hookEventName":"PermissionRequest", "decision":decision]], options: [.sortedKeys])
    }
}
