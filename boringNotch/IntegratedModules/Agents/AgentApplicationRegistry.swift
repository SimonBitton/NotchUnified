import Foundation
import CryptoKit

struct AgentApplication: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let bundleID: String
    let path: String
}

enum AgentApplicationRegistry {
    static var file: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/agent-applications.json") }
    static func providerID(bundleID: String) -> String {
        if bundleID == "ai.opencode.desktop" { return "opencode" }
        if bundleID == "com.openai.codex" { return "codex" }
        if bundleID == "com.todesktop.230313mzl4w4u92" { return "cursor" }
        return "app-" + SHA256.hash(data: Data(bundleID.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
    }
    static func load(from url: URL = file) -> [AgentApplication] {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 65536,
              let bytes = try? Data(contentsOf: url), let values = try? JSONDecoder().decode([AgentApplication].self, from: bytes) else { return [] }
        return Array(values.filter { !$0.name.isEmpty && $0.name.count <= 120 && $0.path.hasSuffix(".app") && $0.id == providerID(bundleID: $0.bundleID) }.prefix(64))
    }
    static func save(_ apps: [AgentApplication], to url: URL = file) throws {
        guard apps.count <= 64 else { throw CocoaError(.fileWriteOutOfSpace) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(apps).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
