import AppKit

/// Only the power utility's documented v1 CLI, never the API client with the same name.
@MainActor struct InsomniaPowerService {
    static let bundleID = "com.kgarg.insomnia"
    let runner: any IntegrationCommandRunning
    var locate: () -> URL? = { discover() }
    var launch: (URL) async throws -> Void = { url in
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        for _ in 0..<20 {
            try Task.checkCancellation()
            if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains(where: { $0.bundleURL == url && $0.isFinishedLaunching }) { return }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    static func compatibleExecutable(in url: URL, systemVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> URL? {
        guard let bundle = Bundle(url: url), bundle.bundleIdentifier == bundleID,
              bundle.object(forInfoDictionaryKey: "InsomniaSessionCommandVersion") as? Int == 1,
              let executable = bundle.executableURL,
              FileManager.default.isExecutableFile(atPath: executable.path) else { return nil }
        if let minimum = bundle.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String {
            let current = "\(systemVersion.majorVersion).\(systemVersion.minorVersion).\(systemVersion.patchVersion)"
            guard current.compare(minimum, options: .numeric) != .orderedAscending else { return nil }
        }
        return executable
    }
    static func discover() -> URL? {
        var candidates = [URL]()
        let custom = UserDefaults.standard.string(forKey: "integrations.insomniaPath") ?? ""
        if !custom.isEmpty { candidates.append(URL(fileURLWithPath: NSString(string: custom).expandingTildeInPath)) }
        candidates += NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).compactMap(\.bundleURL)
        if let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) { candidates.append(registered) }
        candidates += [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Insomnia.app"), URL(fileURLWithPath: "/Applications/Insomnia.app")]
        return candidates.first { compatibleExecutable(in: $0) != nil }
    }
    func status(_ app: URL) async throws -> InsomniaActivity {
        guard let executable = Self.compatibleExecutable(in: app) else { throw IntegrationError.invalidData }
        return try InsomniaActivity.decode(await runner.run(executable, arguments: ["--session", "status"], timeout: 5))
    }
    func sleepDisabled() async throws -> Bool {
        let text = String(decoding: try await runner.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["-g"], timeout: 5), as: UTF8.self)
        guard let match = text.range(of: "(?m)^\\s*SleepDisabled\\s+[01]\\s*$", options: .regularExpression) else { throw IntegrationError.invalidData }
        return text[match].trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("1")
    }
    func command(_ action: String, minutes: Double?, app: URL) async throws {
        guard ["start", "extend", "end"].contains(action),
              let executable = Self.compatibleExecutable(in: app) else { throw IntegrationError.invalidData }
        var arguments = ["--session", action]
        if action != "end" {
            guard let minutes, minutes.isFinite, (1...1440).contains(minutes) else {
                throw IntegrationError.insomniaRefusal("Insomnia demande une durée de 1 minute à 24 heures ; les sessions illimitées ne sont pas prises en charge par son interface.")
            }
            arguments.append(String(Int(minutes * 60)))
        }
        try await launch(app)
        do { _ = try await runner.run(executable, arguments: arguments, timeout: 65) }
        catch IntegrationError.commandFailed(_, let data) {
            throw IntegrationError.insomniaRefusal(InsomniaCommandFailure.reason(data) ?? "Insomnia n’a pas confirmé la commande. Vérifiez son menu et ses autorisations ; aucune autre session n’a été démarrée.")
        }
    }
}

/// A read-only snapshot, never a promise that a hardware action succeeded.
/// Missing keys stay unknown: defaults and migrations belong to Insomnia.
struct InsomniaPowerProfile: Decodable, Equatable {
    let darkenDisplayOnLidClose: Bool?
    let muteOnLidClose: Bool?
    let lowPowerOnLidClose: Bool?
    let lockScreenOnLidClose: Bool?
    let keepScreenAwake: Bool?
    let freezeAllApps: Bool?
    let freezeList: [String]?
    let agentList: [String]?
    let lowPowerFloor: Int?
    let endFloor: Int?
    let thermalRules: Bool?

    static func read(from url: URL) throws -> Self {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, size <= 262144 else { throw IntegrationError.invalidData }
        let data = try Data(contentsOf: url)
        guard data.count <= 262144 else { throw IntegrationError.invalidData }
        return try JSONDecoder().decode(Self.self, from: data)
    }
    static var configURL: URL {
        if let root = ProcessInfo.processInfo.environment["INSOMNIA_HOME"], !root.isEmpty {
            return URL(fileURLWithPath: root).appendingPathComponent("config.json")
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Insomnia/config.json")
    }
    func protectsAgent(_ bundleID: String) -> Bool? {
        agentList.map { $0.contains(bundleID) }
    }
}
