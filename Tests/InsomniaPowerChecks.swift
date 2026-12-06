import AppKit

// Standalone coordinator dependencies: no real agent monitor or privileged setup.
@MainActor final class AgentMonitor {
    static let shared = AgentMonitor()
    func reconcilePower() {}
}
@MainActor enum PowerGuardInstaller {
    static let helper = URL(fileURLWithPath: "/test/NotchPowerGuard")
    static let available = true
    static var recoveryInstalls = 0
    static func ensureRecovery() async throws { recoveryInstalls += 1 }
}

actor PowerRunner: IntegrationCommandRunning {
    var nativeActive = false
    var insomniaActive = false
    var disabled = false
    var refuses = false
    var statusUnavailable = false
    var calls: [[String]] = []
    func configure(native: Bool = false, insomnia: Bool = false, disabled: Bool = false, refuses: Bool = false) {
        nativeActive = native; insomniaActive = insomnia; self.disabled = disabled; self.refuses = refuses
    }
    func history() -> [[String]] { calls }
    func failLegacyStatus() { statusUnavailable = true }
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        try Task.checkCancellation()
        calls.append([executable.lastPathComponent] + arguments)
        if executable.lastPathComponent == "pmset" { return Data(" SleepDisabled \(disabled ? 1 : 0)\n".utf8) }
        if arguments.first == "--session" {
            if arguments[1] == "status" && statusUnavailable { throw IntegrationError.invalidData }
            if arguments[1] != "status" {
                if refuses { throw IntegrationError.commandFailed(1, Data("a session is already running; use extend".utf8)) }
                insomniaActive = arguments[1] != "end"; disabled = insomniaActive
            }
            let status = insomniaActive ? "running until \(ISO8601DateFormatter().string(from: Date().addingTimeInterval(1800))) (30m left)" : "no session is running"
            return Data(status.utf8)
        }
        if arguments[0] == "start" { nativeActive = true }
        if arguments[0] == "end" { nativeActive = false }
        return Data("{\"active\":\(nativeActive),\"verified\":\(nativeActive),\"needsRecovery\":false}".utf8)
    }
}

@main struct InsomniaPowerChecks {
    @MainActor static func fixture(_ root: URL, id: String = "com.kgarg.insomnia", version: Int = 1, minimum: String = "15.0") throws -> URL {
        let app = root.appendingPathComponent(UUID().uuidString + ".app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleExecutable": "Insomnia", "InsomniaSessionCommandVersion": version, "LSMinimumSystemVersion": minimum]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
        let executable = app.appendingPathComponent("Contents/MacOS/Insomnia")
        try Data("#!/bin/sh\nexit 99\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        return app
    }
    @MainActor static func settle(_ session: LidAwakeSession) async throws {
        for _ in 0..<100 {
            if !session.busy { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        preconditionFailure("command did not complete")
    }
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        // Only persisted values are reported; missing keys are not invented defaults.
        let config = root.appendingPathComponent("config.json")
        try Data(#"{"darkenDisplayOnLidClose":true,"muteOnLidClose":false,"endFloor":10,"agentList":["com.openai.codex"],"futureOption":true}"#.utf8).write(to: config)
        let profile = try InsomniaPowerProfile.read(from: config)
        precondition(profile.darkenDisplayOnLidClose == true && profile.muteOnLidClose == false)
        precondition(profile.lowPowerOnLidClose == nil && profile.thermalRules == nil)
        precondition(profile.protectsAgent("com.openai.codex") == true)
        precondition(profile.protectsAgent("some.other.agent") == false)
        let original = try Data(contentsOf: config)
        _ = try InsomniaPowerProfile.read(from: config)
        let unchanged = try Data(contentsOf: config)
        precondition(unchanged == original)
        let linked = root.appendingPathComponent("linked.json")
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: config)
        do { _ = try InsomniaPowerProfile.read(from: linked); preconditionFailure() } catch {}
        try Data(#"{"muteOnLidClose":"yes"}"#.utf8).write(to: config)
        do { _ = try InsomniaPowerProfile.read(from: config); preconditionFailure() } catch {}
        let app = try fixture(root)
        precondition(InsomniaPowerService.compatibleExecutable(in: app) != nil)
        for incompatible in [try fixture(root, id: "com.insomnia.app"), try fixture(root, version: 0), try fixture(root, minimum: "999.0")] {
            precondition(InsomniaPowerService.compatibleExecutable(in: incompatible) == nil)
        }
        let mac15 = OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0)
        let newerApp = try fixture(root, minimum: "26.0")
        precondition(InsomniaPowerService.compatibleExecutable(in: newerApp, systemVersion: mac15) == nil)
        let runner = PowerRunner()
        var installed: URL? = app
        var launches = 0
        let service = InsomniaPowerService(runner: runner, locate: { installed }, launch: { _ in launches += 1 })
        let session = LidAwakeSession(runner: runner, insomnia: service, readProfile: { profile })
        await session.refresh()
        precondition(!session.usesInsomnia && session.supportsUnlimited && !session.active)
        precondition(session.profile == nil, "An installation must not select the legacy backend")
        session.command("start", minutes: 30)
        try await settle(session)
        precondition(session.active && session.verified && PowerGuardInstaller.recoveryInstalls == 1)
        session.command("extend", minutes: 15)
        try await settle(session)
        var history = await runner.history()
        precondition(history.contains(["NotchPowerGuard", "start", "1800"]))
        precondition(history.contains(["NotchPowerGuard", "extend", "900"]))
        precondition(!history.contains { $0.first == "Insomnia" && $0.contains("start") })
        precondition(launches == 0, "Native sessions must never launch Insomnia")
        session.command("end")
        try await settle(session)
        precondition(!session.running && !session.usesInsomnia)
        session.command("start")
        try await settle(session)
        precondition(session.active && !session.usesInsomnia && PowerGuardInstaller.recoveryInstalls == 2)
        session.command("end")
        try await settle(session)
        history = await runner.history()
        precondition(history.contains(["NotchPowerGuard", "start", "infinite"]))
        // Preserve an already-running legacy owner until its settings are restored.
        await runner.configure(insomnia: true, disabled: true)
        await session.refresh()
        precondition(session.usesInsomnia && session.active && session.profile == profile)
        let beforeOpen = await runner.history()
        session.openInsomnia()
        try await settle(session)
        precondition(launches == 1)
        let afterOpen = await runner.history()
        precondition(beforeOpen == afterOpen, "Opening settings must not issue a session command")
        session.command("start", minutes: 15)
        try await settle(session)
        precondition(session.message?.contains("existe déjà") == true)
        session.command("extend", minutes: 15)
        try await settle(session)
        history = await runner.history()
        precondition(history.contains(["Insomnia", "--session", "extend", "900"]))
        installed = nil
        session.command("end")
        try await settle(session)
        precondition(!session.running && !session.usesInsomnia && session.profile == nil)
        installed = app
        await runner.configure(insomnia: true, disabled: false)
        await session.refresh()
        precondition(session.running && !session.verified && session.needsRecovery && !session.active)
        await runner.configure(disabled: true)
        await session.refresh()
        precondition(!session.running && session.needsRecovery)
        session.command("end")
        try await settle(session)
        precondition(!session.needsRecovery && !session.running && !session.usesInsomnia)
        let missingProfile = LidAwakeSession(runner: runner, insomnia: service, readProfile: { throw IntegrationError.invalidData })
        await runner.configure(insomnia: true, disabled: true)
        await missingProfile.refresh()
        precondition(missingProfile.usesInsomnia && missingProfile.profile == nil)
        missingProfile.command("end")
        try await settle(missingProfile)
        precondition(!missingProfile.usesInsomnia && !missingProfile.active)
        // A broken optional installation cannot prevent a new native session.
        await runner.failLegacyStatus()
        let independent = LidAwakeSession(runner: runner, insomnia: service)
        independent.command("start", minutes: 15)
        try await settle(independent)
        precondition(independent.active && independent.verified && !independent.usesInsomnia)
        independent.command("end")
        try await settle(independent)
        precondition(!independent.active)
        print("InsomniaPowerChecks: bundle/protocol/OS checks, autonomous native routing, unlimited duration, legacy ownership/restoration, read-only profile and open-without-start passed (fake system)")
    }
}
