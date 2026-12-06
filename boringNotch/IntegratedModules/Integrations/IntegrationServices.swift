import AppKit

@MainActor
protocol ApplicationIntegration {
    func application(customPath: String) -> URL?
}

@MainActor
struct CodexBarService {
    let runner: any IntegrationCommandRunning
    init(runner: any IntegrationCommandRunning = IntegrationProcess()) { self.runner = runner }
    func executable(settings: IntegrationSettings) -> URL? {
        let paths = settings.cliPath.isEmpty
            ? [Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/AIUsageEngine/CodexBarCLI").path]
            : [NSString(string: settings.cliPath).expandingTildeInPath]
        return paths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }).map(URL.init(fileURLWithPath:))
    }
    func usage(settings: IntegrationSettings, allowProbe: Bool = false) async throws -> [AIProviderUsage] {
        guard let executable = executable(settings: settings) else { throw IntegrationError.invalidData }
        guard allowProbe || !ProviderConnection.probeProviders.contains(settings.selectedProvider) else {
            throw IntegrationError.authenticationRequired("Validation payante potentielle : utilisez Fournisseurs et autorisez explicitement la vérification")
        }
        // Provider is a single argument, never shell text. No config or credential files are read by Notch.
        do {
            var arguments = ["usage", "--provider", ProviderConnection.commandID(settings.selectedProvider), "--format", "json", "--status"]
            arguments += ["--source", settings.selectedSource]
            return try AIProviderUsage.decode(await runner.run(executable, arguments: arguments, timeout: 30))
        } catch IntegrationError.commandFailed(let code, let data) {
            if let entries = try? AIProviderUsage.decode(data), entries.contains(where: { ProviderConnection.same($0.provider, settings.selectedProvider) && $0.error != nil }) {
                throw IntegrationError.authenticationRequired(settings.providerName)
            }
            throw IntegrationError.commandFailed(code)
        }
    }
    func cost(settings: IntegrationSettings) async throws -> CodexCostSnapshot {
        guard let executable = executable(settings: settings) else { throw IntegrationError.invalidData }
        return try CodexCostSnapshot.decode(await runner.run(executable,
            arguments: ["cost", "--provider", ProviderConnection.commandID(settings.selectedProvider), "--format", "json"], timeout: 30), provider: settings.selectedProvider)
    }
}

