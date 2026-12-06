import AppKit

@MainActor enum PowerGuardInstaller {
    static let label = "local.simon.notchunified.powerguard"
    static var directory: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/NotchUnified/PowerGuard") }
    static var helper: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/NotchPowerGuard") }
    static var stableHelper: URL { directory.appendingPathComponent("NotchPowerGuard") }
    static var available: Bool { FileManager.default.isExecutableFile(atPath: helper.path) }
    static func ensureRecovery() async throws {
        guard available else { throw IntegrationError.invalidData }
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let bytes = try Data(contentsOf: helper)
        if (try? Data(contentsOf: stableHelper)) != bytes {
            try bytes.write(to: stableHelper, options: .atomic)
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stableHelper.path)
        }
        let agents = manager.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        try manager.createDirectory(at: agents, withIntermediateDirectories: true)
        let plist = agents.appendingPathComponent(label + ".plist")
        let content: [String: Any] = ["Label": label, "ProgramArguments": [stableHelper.path, "recover"], "RunAtLoad": true, "StartInterval": 15,
                                     "WatchPaths": [directory.appendingPathComponent("session.json").path], "ProcessType": "Background"]
        try PropertyListSerialization.data(fromPropertyList: content, format: .xml, options: 0).write(to: plist, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: plist.path)
        let runner = IntegrationProcess(), domain = "gui/\(getuid())"
        do { _ = try await runner.run(URL(fileURLWithPath: "/bin/launchctl"), arguments: ["print", domain + "/" + label], timeout: 5) }
        catch { _ = try await runner.run(URL(fileURLWithPath: "/bin/launchctl"), arguments: ["bootstrap", domain, plist.path], timeout: 5) }
        _ = try await runner.run(URL(fileURLWithPath: "/bin/launchctl"), arguments: ["print", domain + "/" + label], timeout: 5)
    }
    static func openAuthorization() {
        let script = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/PowerAuthorization.command")
        NSWorkspace.shared.open(script)
    }
}
