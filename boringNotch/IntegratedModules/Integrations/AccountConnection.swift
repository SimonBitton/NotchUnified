import AppKit

/// Authentication stays in the official provider CLI; Notch never asks for a password or copies tokens.
@MainActor
enum AccountConnection {
    static func open(provider: String) throws {
        guard ["codex", "claude"].contains(provider) else { throw IntegrationError.invalidData }
        let command = provider == "claude" ? "claude auth login" : "codex login"
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Notch-Account-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let script = directory.appendingPathComponent("Connexion.command")
        let text = """
        #!/bin/zsh
        export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:$PATH"
        \(command)
        result=$?
        rm -f -- "$0"
        rmdir -- "${0:h}" 2>/dev/null
        exit $result
        """
        try text.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
        NSWorkspace.shared.open(script)
    }
}
