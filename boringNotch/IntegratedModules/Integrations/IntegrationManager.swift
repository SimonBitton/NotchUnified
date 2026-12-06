import AppKit
import Combine

enum IntegrationScope: String { case all, codex, insomnia }

@MainActor
final class IntegrationManager: ObservableObject {
    static let shared = IntegrationManager()
    @Published private(set) var aiStatus = IntegrationStatus.idle
    @Published private(set) var providers: [AIProviderUsage] = []
    @Published private(set) var cost: CodexCostSnapshot?
    @Published private(set) var costStatus = IntegrationStatus.idle
    @Published private(set) var aiSyncedAt: Date?
    private var refreshing = false
    private var aiKey = ""
    private var lastRefreshKey = ""
    private var lastRefreshAt = Date.distantPast
    let codexBar: CodexBarService
    init(codexBar: CodexBarService? = nil) {
        self.codexBar = codexBar ?? CodexBarService()
    }
    /// Reuse the explicit account check instead of repeating the network request on success.
    func acceptVerifiedUsage(_ values: [AIProviderUsage], settings: IntegrationSettings) {
        let matching = values.filter { ProviderConnection.same($0.provider, settings.selectedProvider) }
        guard matching.contains(where: { $0.usage != nil }) else { return }
        if aiKey != settings.refreshKey { cost = nil; costStatus = .idle }
        aiKey = settings.refreshKey
        providers = matching; aiSyncedAt = Date(); aiStatus = .ready
    }
    func refresh(settings: IntegrationSettings, scope: IntegrationScope = .all) async {
        while refreshing {
            do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
        }
        guard !Task.isCancelled else { return }
        guard lastRefreshKey != settings.refreshKey + scope.rawValue || Date().timeIntervalSince(lastRefreshAt) >= 2 else { return }
        let requestKey = settings.refreshKey + scope.rawValue
        refreshing = true
        defer {
            refreshing = false
            if !Task.isCancelled { lastRefreshKey = requestKey; lastRefreshAt = Date() }
        }
        if scope != .insomnia {
            if aiKey != settings.refreshKey { providers = []; cost = nil; aiSyncedAt = nil; aiKey = settings.refreshKey }
            if settings.codexBarEnabled {
                if codexBar.executable(settings: settings) == nil {
                    providers = []; cost = nil; costStatus = .unavailable("Moteur de quotas absent")
                    aiSyncedAt = nil
                    aiStatus = .unavailable("Moteur de quotas absent. Réinstallez la version complète de Notch.")
                } else {
                    aiStatus = .refreshing
                    do {
                        let result = try await codexBar.usage(settings: settings)
                        try Task.checkCancellation()
                        providers = result.filter { ProviderConnection.same($0.provider, settings.selectedProvider) }; aiSyncedAt = Date()
                        aiStatus = providers.contains(where: { $0.usage != nil }) ? .ready : .unavailable("Quotas indisponibles. Connectez votre compte depuis le bouton Connexion.")
                    } catch is CancellationError { aiStatus = .idle; return }
                    catch { aiStatus = .failed(error.localizedDescription) }
                    guard !Task.isCancelled else { return }
                    guard ProviderConnection.costProviders.contains(settings.selectedProvider) else {
                        cost = nil; costStatus = .unavailable("Historique de coût non fourni par ce moteur pour ce fournisseur."); return
                    }
                    costStatus = .refreshing
                    do {
                        let result = try await codexBar.cost(settings: settings)
                        try Task.checkCancellation()
                        cost = result; costStatus = .ready
                    } catch is CancellationError { costStatus = .idle; return }
                    catch { costStatus = .failed(error.localizedDescription) }
                }
            } else { providers = []; cost = nil; aiSyncedAt = nil; aiStatus = .idle; costStatus = .idle }
        }
        guard !Task.isCancelled else { return }
    }
    func freshAI(settings: IntegrationSettings, now: Date) -> AIProviderUsage? {
        guard settings.codexBarEnabled, aiKey == settings.refreshKey, aiStatus == .ready,
              let sync = aiSyncedAt, now.timeIntervalSince(sync) < settings.interval * 2,
              let provider = providers.first(where: { ProviderConnection.same($0.provider, settings.selectedProvider) }),
              let updated = provider.usage?.updatedAt, now.timeIntervalSince(updated) < settings.interval * 2,
              updated.timeIntervalSince(now) < 60 else { return nil }
        return provider
    }
}
