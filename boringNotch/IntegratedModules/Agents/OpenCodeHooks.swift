import Foundation

enum OpenCodeHooks {
    static var connectionReady: Bool {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AgentConnectors/opencode.json")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 4096,
              let data = try? Data(contentsOf: file), let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return value["phase"] as? String == "ready"
    }
    static var connectionSummary: String {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/AgentConnectors/opencode.json")
        guard let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 4096,
              let data = try? Data(contentsOf: file), let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return "Chargement non confirmé · reconnectez le plugin puis relancez OpenCode."
        }
        switch value["phase"] as? String {
        case "ready": return "Chargement confirmé · moteur OpenCode \(String((value["version"] as? String ?? "2.x").prefix(30)))"
        case "stopped": return "Connecteur arrêté · relancez la session OpenCode."
        case "bridge-error": return "Plugin chargé, mais bridge Notch inaccessible · reconnectez."
        default: return "Flux OpenCode interrompu · relancez la session."
        }
    }
    static var desktopMajorVersion: Int? {
        let paths = AgentApplicationRegistry.load().filter { $0.id == "opencode" }.map(\.path) + ["/Applications/OpenCode.app"]
        for path in paths {
            if let bundle = Bundle(url: URL(fileURLWithPath: path)), let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
               let major = Int(version.split(separator: ".").first ?? "") { return major }
        }
        return nil
    }
    static func pluginV2(helper: String) throws -> String {
        let literal = String(decoding: try JSONEncoder().encode(helper), as: UTF8.self)
        return """
        // Notch Unified local events · OpenCode 2.x public plugin API · metadata only.
        import { spawn } from "node:child_process";
        import { mkdir, writeFile } from "node:fs/promises";
        import { homedir } from "node:os";
        import { join } from "node:path";
        export default {
          id: "notch-unified",
          async setup(ctx) {
            const controller = new AbortController();
            const folder = join(homedir(), "Library/Application Support/NotchUnified/AgentConnectors");
            const file = join(folder, "opencode.json");
            let lastEventAt;
            async function health(phase) {
              try {
                await mkdir(folder, { recursive: true, mode: 0o700 });
                await writeFile(file, JSON.stringify({ phase, protocol: 2, version: ctx.app.version, updatedAt: new Date().toISOString(), lastEventAt }), { mode: 0o600 });
              } catch {}
            }
            const last = new Map();
            function send(session, state, directory) {
              const now = Date.now(), previous = last.get(session);
              if (state === "working" && previous?.state === state && now - previous.at < 30000) return;
              last.set(session, { state, at: now });
              if (last.size > 128) last.delete(last.keys().next().value);
              try {
                const child = spawn(\(literal), ["opencode", state], { stdio: ["pipe", "ignore", "ignore"] });
                child.on("error", () => void health("bridge-error"));
                child.stdin.on("error", () => {});
                child.stdin.end(JSON.stringify({ session_id: session, cwd: directory || "" }));
                const timeout = setTimeout(() => child.kill(), 2000); timeout.unref();
                child.on("exit", code => {
                  clearTimeout(timeout);
                  if (code === 0) { lastEventAt = new Date().toISOString(); void health("ready"); }
                  else void health("bridge-error");
                });
              } catch { void health("bridge-error"); }
            }
            const types = ["session.execution.started", "session.shell.started", "session.shell.ended", "session.execution.succeeded", "session.execution.failed", "session.execution.interrupted", "session.status", "session.idle", "session.tool.called", "session.text.delta", "session.reasoning.delta", "permission.asked", "permission.replied", "form.created", "form.replied", "form.cancelled", "session.deleted"];
            const stream = ctx.event.subscribe({ signal: controller.signal, types });
            await health("ready");
            void (async () => {
              try {
                for await (const event of stream) {
                  const p = event.data || {};
                  const session = p.sessionID || p.form?.sessionID;
                  if (typeof session !== "string") continue;
                  let state;
                  if (["permission.asked", "form.created"].includes(event.type)) state = "waiting";
                  else if (event.type === "session.status") state = p.status?.type === "idle" ? "completed" : ["busy", "retry"].includes(p.status?.type) ? "working" : undefined;
                  else if (["session.execution.started", "session.shell.started", "session.tool.called", "session.text.delta", "session.reasoning.delta", "permission.replied", "form.replied", "form.cancelled"].includes(event.type)) state = "working";
                  else if (["session.execution.succeeded", "session.shell.ended", "session.idle"].includes(event.type)) state = "completed";
                  else if (event.type === "session.execution.failed") state = "failed";
                  else if (["session.execution.interrupted", "session.deleted"].includes(event.type)) state = "ended";
                  if (state) send(session, state, event.location?.directory || ctx.location?.directory);
                }
              } catch { if (!controller.signal.aborted) await health("stream-error"); }
            })();
            return () => { controller.abort(); return health("stopped"); };
          }
        };
        """
    }
    static func migrateIfInstalled() throws {
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/opencode/plugins/notch-unified.js")
        guard let content = try? String(contentsOf: file, encoding: .utf8), content.hasPrefix("// Notch Unified local events") else { return }
        try connect()
    }
    static func disconnect(home: URL = FileManager.default.homeDirectoryForCurrentUser) throws {
        let file = home.appendingPathComponent(".config/opencode/plugins/notch-unified.js")
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let old = try String(contentsOf: file, encoding: .utf8)
        guard old.hasPrefix("// Notch Unified local events") else { throw CocoaError(.fileWriteFileExists) }
        try FileManager.default.moveItem(at: file, to: file.appendingPathExtension("disabled-" + UUID().uuidString))
    }
    static func plugin(helper: String) throws -> String {
        let literal = String(decoding: try JSONEncoder().encode(helper), as: UTF8.self)
        return """
        // Notch Unified local events · OpenCode 1.x plugin API · no prompts or answers retained.
        import { spawn } from "node:child_process";
        export const NotchUnified = async ({ directory }) => ({
          event: async ({ event }) => {
            const p = event.properties || {};
            const session = p.sessionID || p.info?.id;
            if (typeof session !== "string") return;
            let state;
            if (event.type === "session.status") state = p.status?.type === "idle" ? "completed" : ["busy", "retry"].includes(p.status?.type) ? "working" : undefined;
            else if (["permission.asked", "permission.updated", "question.asked"].includes(event.type)) state = "waiting";
            else if (["permission.replied", "question.replied", "question.rejected"].includes(event.type)) state = "working";
            else if (event.type === "session.idle") state = "completed";
            else if (event.type === "session.error") state = "failed";
            else if (event.type === "session.deleted") state = "ended";
            if (!state) return;
            try {
              const child = spawn(\(literal), ["opencode", state], { stdio: ["pipe", "ignore", "ignore"] });
              child.on("error", () => {});
              child.stdin.on("error", () => {});
              child.stdin.end(JSON.stringify({ session_id: session, cwd: directory || "" }));
              const timeout = setTimeout(() => child.kill(), 2000);
              timeout.unref();
              child.on("exit", () => clearTimeout(timeout));
            } catch {}
          }
        });
        """
    }
    static func connect(home: URL = FileManager.default.homeDirectoryForCurrentUser, helper: String = AgentHooks.helper) throws {
        guard FileManager.default.isExecutableFile(atPath: helper) else { throw CocoaError(.fileNoSuchFile) }
        let directory = home.appendingPathComponent(".config/opencode/plugins")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("notch-unified.js")
        let value: String
        if (desktopMajorVersion ?? 1) >= 2 { value = try pluginV2(helper: helper) }
        else { value = try plugin(helper: helper) }
        if FileManager.default.fileExists(atPath: file.path) {
            let old = try String(contentsOf: file, encoding: .utf8)
            guard old.hasPrefix("// Notch Unified local events") else { throw CocoaError(.fileWriteFileExists) }
            if old == value { return }
            try Data(old.utf8).write(to: file.appendingPathExtension("backup-" + UUID().uuidString), options: .withoutOverwriting)
        }
        try value.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
