import Foundation
import Darwin

@main struct NotchAgentBridge {
    static func main() {
        // Gemini requires a JSON acknowledgement even for observational hooks.
        // An empty object leaves its native permissions unchanged.
        let isGemini = CommandLine.arguments.dropFirst().first == "gemini"
        defer { if isGemini { FileHandle.standardOutput.write(Data("{}\n".utf8)) } }
        // Hook failures yield no approval. Native agent permissions remain authoritative.
        do { try record() } catch { }
    }
    static func record() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count >= 2,
              AgentHookProjection.builtins.contains(args[0]) || AgentApplicationRegistry.load().contains(where: { $0.id == args[0] }) else { return }
        let state = AgentState(rawValue: args[1]) ?? AgentEvent.Status(rawValue: args[1]).map { AgentState(from: $0) }
        guard let state else { return }
        let data: Data
        if args[0] == "codex", let json = args.dropFirst(2).first { data = Data(json.utf8) }
        else { data = FileHandle.standardInput.readData(ofLength: 262145) }
        guard data.count <= 262144, let input = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = AgentHookProjection.message(provider: args[0], state: state, input: input),
              let encoded = try? JSONEncoder().encode(message) else { return }
        if let response = AgentSocketIO.exchange(encoded), let reply = try? JSONDecoder().decode(AgentWireReply.self, from: response) {
            if let output = AgentHookProjection.output(reply: reply, message: message, input: input) {
                FileHandle.standardOutput.write(output + Data([10]))
            }
            return
        }
        // Compatibility path: metadata only. Files cannot create actionable permissions.
        // A blocking request is never persisted, approved, or replayed after relaunch.
        guard message.permission == nil else { return }
        let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AgentEvents", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard AgentSocketIO.privateDirectory(directory.path, create: false) else { return }
        let url = directory.appendingPathComponent(message.event.id + ".json")
        try JSONEncoder().encode(message.event).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
            .filter { $0.pathExtension == "json" }
            .sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) > ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for old in files.dropFirst(128) { try? FileManager.default.removeItem(at: old) }
    }
}
