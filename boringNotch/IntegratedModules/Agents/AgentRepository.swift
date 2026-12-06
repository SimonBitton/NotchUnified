import Foundation

struct AgentRepositorySnapshot: Sendable {
    let cwd: String
    let summary: String
    let files: [String]
}
/// On demand only; no shell, external diff, textconv or repository fsmonitor execution.
enum AgentRepository {
    private static func run(_ cwd: String, _ arguments: [String]) async throws -> Data {
        guard cwd.hasPrefix("/"), !cwd.contains("\0"), FileManager.default.fileExists(atPath: cwd) else { throw CocoaError(.fileNoSuchFile) }
        return try await IntegrationProcess().run(URL(fileURLWithPath: "/usr/bin/git"), arguments: ["--no-pager", "--no-optional-locks", "-c", "core.fsmonitor=false", "-c", "core.hooksPath=/dev/null", "-c", "diff.external=", "-C", cwd] + arguments, timeout: 3)
    }
    static func snapshot(cwd: String) async throws -> AgentRepositorySnapshot {
        let files = try await run(cwd, ["diff", "--no-ext-diff", "--no-textconv", "--name-only", "-z", "HEAD", "--"])
        let summary = try await run(cwd, ["diff", "--no-ext-diff", "--no-textconv", "--stat", "HEAD", "--"])
        return .init(cwd: cwd, summary: summary.isEmpty ? "Aucune modification suivie par Git (fichiers non suivis exclus)." : String(decoding: summary.prefix(65536), as: UTF8.self), files: Array(String(decoding: files, as: UTF8.self).split(separator: "\0").prefix(128).map(String.init)))
    }
    static func diff(cwd: String, path: String) async throws -> String {
        guard !path.hasPrefix("/"), !path.split(separator: "/").contains(".."), !path.contains("\0") else { throw CocoaError(.fileReadNoPermission) }
        let data = try await run(cwd, ["--literal-pathspecs", "diff", "--no-ext-diff", "--no-textconv", "HEAD", "--", path])
        let suffix = data.count > 65536 ? "\n[Diff tronqué à 64 Ko]" : ""
        return String(decoding: data.prefix(65536), as: UTF8.self) + suffix
    }
}
