import Foundation

@main
struct IntegrationChecks {
    @MainActor
    static func main() async throws {
        let object = Data(#"{"provider":"codex","usage":{"primary":{"usedPercent":28,"windowMinutes":300,"resetsAt":"2026-11-21T19:15:00Z"},"updatedAt":"2026-11-21T18:10:22.123Z"}}"#.utf8)
        let providers = try AIProviderUsage.decode(object)
        precondition(providers[0].usage?.primary?.validPercent == 28)
        precondition(providers[0].usage?.primary?.resetsAt != nil)
        precondition(providers[0].usage?.accountEmail == nil)
        let multiple = try AIProviderUsage.decode(Data("[\(String(decoding: object, as: UTF8.self)),{\"provider\":\"unknown\"}]".utf8))
        precondition(multiple.count == 2 && multiple[1].usage == nil)
        precondition(AIUsageWindow(usedPercent: -1, windowMinutes: nil, resetsAt: nil).validPercent == nil)
        precondition(AIUsageWindow(usedPercent: 101, windowMinutes: nil, resetsAt: nil).validPercent == 101)
        precondition(AIUsageWindow(usedPercent: 0, windowMinutes: nil, resetsAt: nil).validPercent == 0)
        let synthetic = try AIProviderUsage.decode(Data(#"{"provider":"claude","usage":{"primary":{"usedPercent":0,"isSyntheticPlaceholder":true}}}"#.utf8))
        precondition(synthetic[0].usage?.primary?.validPercent == nil)
        do { _ = try AIProviderUsage.decode(Data("not json".utf8)); preconditionFailure() } catch {}
        let idle = try InsomniaActivity.decode(Data("no session is running\n".utf8))
        precondition(idle.endsAt == nil)
        let active = try InsomniaActivity.decode(Data("running until 2026-11-21T20:00:00+01:00 (30m left)\n".utf8))
        precondition(active.endsAt != nil)
        do { _ = try InsomniaActivity.decode(Data("unknown response".utf8)); preconditionFailure() } catch {}
        let runner = IntegrationProcess()
        let data = try await runner.run(URL(fileURLWithPath: "/usr/bin/printf"), arguments: ["%s", "$(touch /tmp/notch-must-never-exist)"], timeout: 2)
        precondition(String(decoding: data, as: UTF8.self) == "$(touch /tmp/notch-must-never-exist)")
        do {
            _ = try await runner.run(URL(fileURLWithPath: "/usr/bin/false"), arguments: [], timeout: 2)
            preconditionFailure()
        } catch IntegrationError.commandFailed {} 
        let start = Date()
        do {
            _ = try await runner.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 0.2)
            preconditionFailure()
        } catch IntegrationError.timeout {}
        precondition(Date().timeIntervalSince(start) < 3)
        let task = Task { try await runner.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 20) }
        try await Task.sleep(for: .milliseconds(150))
        task.cancel()
        do { _ = try await task.value; preconditionFailure() } catch is CancellationError {}
        precondition(InsomniaCommandFailure.reason(Data("a session is already running; use extend\n".utf8))?.contains("déjà active") == true)
        precondition(InsomniaCommandFailure.reason(Data("no session is running".utf8)) != nil)
        precondition(InsomniaCommandFailure.reason(Data("secret-token must not be displayed".utf8)) == nil)
        let suite = "notch-integration-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = IntegrationSettings(defaults: defaults)
        precondition(!settings.codexBarEnabled && !settings.insomniaEnabled && !settings.compactEnabled)
        settings.refreshSeconds = 1
        precondition(settings.interval == 60)
        settings.refreshSeconds = .infinity
        precondition(settings.interval == 300)
        settings.refreshSeconds = 300
        settings.codexBarPath = "/nonexistent/CodexBar.app"
        settings.insomniaPath = "/nonexistent/Insomnia.app"
        let missing = IntegrationManager()
        await missing.refresh(settings: settings)
        precondition(missing.aiStatus == .idle)
        settings.codexBarEnabled = true
        settings.insomniaEnabled = true
        settings.cliPath = "/nonexistent/codexbar"
        await missing.refresh(settings: settings)
        precondition(missing.providers.isEmpty)
        if case .unavailable = missing.aiStatus {} else { preconditionFailure() }
        settings.insomniaEnabled = false
        settings.cliPath = "/usr/bin/printf"
        let stamp = ISO8601DateFormatter().string(from: Date())
        let sample = Data("[{\"provider\":\"codex\",\"usage\":{\"primary\":{\"usedPercent\":42},\"updatedAt\":\"\(stamp)\"}}]".utf8)
        let verified = IntegrationManager()
        let checkedUsage = try AIProviderUsage.decode(sample)
        verified.acceptVerifiedUsage(checkedUsage, settings: settings)
        precondition(verified.aiStatus == .ready && verified.freshAI(settings: settings, now: Date()) != nil)
        settings.provider = "claude"
        let mismatched = IntegrationManager()
        mismatched.acceptVerifiedUsage(checkedUsage, settings: settings)
        precondition(mismatched.providers.isEmpty && mismatched.aiStatus == .idle)
        settings.provider = "codex"
        let manager = IntegrationManager(codexBar: CodexBarService(runner: FixedRunner(data: sample)))
        await manager.refresh(settings: settings)
        precondition(manager.aiStatus == .ready)
        precondition(manager.freshAI(settings: settings, now: Date()) != nil)
        precondition(manager.freshAI(settings: settings, now: Date().addingTimeInterval(601)) == nil)
        settings.provider = "claude"
        precondition(manager.freshAI(settings: settings, now: Date()) == nil)
        settings.codexBarEnabled = false
        await manager.refresh(settings: settings)
        precondition(manager.providers.isEmpty && manager.aiSyncedAt == nil)
        let costFixture = Data(#"[{"provider":"codex","sessionTokens":0,"sessionCostUSD":0,"daily":[{"date":"2026-11-21","totalTokens":30,"modelBreakdowns":[{"modelName":"gpt-test","totalTokens":30}]}]}]"#.utf8)
        let decodedCost = try CodexCostSnapshot.decode(costFixture)
        precondition(decodedCost.sessionTokens == 0 && decodedCost.models.first?.tokens == 30)
        let partial = try CodexCostSnapshot.decode(Data(#"{"provider":"codex","daily":[{"date":"2026-11-20","modelsUsed":["gpt-test"]},{"date":"2026-11-21","modelBreakdowns":[{"modelName":"gpt-test","totalTokens":30}]}]}"#.utf8))
        precondition(partial.models.first?.tokens == nil && partial.sessionTokens == nil)
        do { _ = try CodexCostSnapshot.decode(Data(#"{"provider":"claude"}"#.utf8)); preconditionFailure() } catch {}
        let creditUnavailable = try AIProviderUsage.decode(Data(#"{"provider":"codex","credits":{"remaining":0,"balanceReadSucceeded":false}}"#.utf8))
        precondition(creditUnavailable[0].credits?.validRemaining == nil)
        let recorded = RecordingRunner(usage: sample, cost: costFixture)
        let scoped = IntegrationManager(codexBar: CodexBarService(runner: recorded))
        settings.codexBarEnabled = true
        settings.provider = "codex"
        await scoped.refresh(settings: settings, scope: .insomnia)
        let before = await recorded.calls
        precondition(before.isEmpty)
        await scoped.refresh(settings: settings, scope: .codex)
        let calls = await recorded.calls
        precondition(calls.count == 2 && calls.allSatisfy { $0.contains("codex") && !$0.contains("claude") })
        precondition(scoped.providers.first?.provider == "codex" && scoped.cost?.sessionTokens == 0)
        let claudeUsage = Data("[{\"provider\":\"claude\",\"usage\":{\"primary\":{\"usedPercent\":17},\"updatedAt\":\"\(stamp)\"}}]".utf8)
        let claudeCost = Data(#"{"provider":"claude","sessionTokens":12}"#.utf8)
        let claudeRunner = RecordingRunner(usage: claudeUsage, cost: claudeCost)
        let claudeManager = IntegrationManager(codexBar: CodexBarService(runner: claudeRunner))
        settings.provider = "claude"
        await claudeManager.refresh(settings: settings, scope: .codex)
        precondition(claudeManager.providers.first?.provider == "claude" && claudeManager.cost?.provider == "claude")
        let claudeCalls = await claudeRunner.calls
        precondition(claudeCalls.allSatisfy { $0.contains("claude") && !$0.contains("codex") })
        precondition(ProviderConnection.commandID("azureopenai") == "azure-openai")
        precondition(ProviderConnection.same("groq", "groqcloud"))
        precondition(ProviderConnection.kind("cursor") == .browser)
        precondition(ProviderConnection.kind("openrouter") == .apiKey)
        precondition(ProviderConnection.kind("gemini") == .local)
        settings.provider = "openrouter"; settings.sources["openrouter"] = "api"
        precondition(settings.selectedSource == "api")
        let persisted = IntegrationSettings(defaults: defaults)
        precondition(persisted.selectedSource == "api")
        let openRouter = Data("[{\"provider\":\"openrouter\",\"usage\":{\"primary\":{\"usedPercent\":12},\"updatedAt\":\"\(stamp)\"}}]".utf8)
        let providerRunner = RecordingRunner(usage: openRouter, cost: Data())
        let providerManager = IntegrationManager(codexBar: CodexBarService(runner: providerRunner))
        await providerManager.refresh(settings: settings)
        let providerCalls = await providerRunner.calls
        precondition(providerCalls.count == 1 && providerCalls[0].contains("api"), "No unsupported cost request")
        settings.provider = "azureopenai"
        do { _ = try await CodexBarService(runner: providerRunner).usage(settings: settings); preconditionFailure("Probe must require explicit consent") } catch {}
        let afterProbe = await providerRunner.calls
        precondition(afterProbe.count == 1)
        if CommandLine.arguments.count > 1 {
            let real = try AIProviderUsage.decode(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
            precondition(real.contains { $0.usage?.primary?.validPercent != nil })
            if CommandLine.arguments.count > 2 {
                let realCost = try CodexCostSnapshot.decode(Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
                precondition(realCost.daily != nil)
                print("Real installed Codex cost JSON decoded successfully (paths omitted)")
            }
            print("Real installed CodexBar JSON decoded successfully (identity omitted)")
        }
        print("IntegrationChecks: JSON, missing/invalid data, Insomnia states, literal arguments, failure, timeout and cancellation passed")
    }
}

struct FixedRunner: IntegrationCommandRunning {
    let data: Data
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data { data }
}

actor RecordingRunner: IntegrationCommandRunning {
    let usage: Data
    let cost: Data
    var calls: [[String]] = []
    init(usage: Data, cost: Data) { self.usage = usage; self.cost = cost }
    func run(_ executable: URL, arguments: [String], timeout: TimeInterval) async throws -> Data {
        calls.append(arguments)
        return arguments.first == "cost" ? cost : usage
    }
}
