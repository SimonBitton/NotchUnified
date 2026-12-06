import Foundation
import Combine

struct AIProviderDescriptor: Decodable, Identifiable, Sendable {
    let provider: String
    let displayName: String
    var id: String { provider }
}

@MainActor
final class AIProviderCatalog: ObservableObject {
    static let shared = AIProviderCatalog()
    @Published private(set) var providers: [AIProviderDescriptor] = []
    @Published private(set) var status = ""
    @Published private(set) var loading = false
    func refresh() async {
        guard !loading else { return }; loading = true; defer { loading = false }
        guard let executable = CodexBarService().executable(settings: .shared) else { status = "Moteur absent"; return }
        do {
            let data = try await IntegrationProcess().run(executable, arguments: ["config", "providers", "--json"], timeout: 10)
            providers = try JSONDecoder().decode([AIProviderDescriptor].self, from: data).sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            status = "\(providers.count) fournisseurs pris en charge par le moteur"
        } catch {
            let fallback = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/AIUsageEngineNotices/providers.json")
            if let data = try? Data(contentsOf: fallback), let values = try? JSONDecoder().decode([AIProviderDescriptor].self, from: data) {
                providers = values.sorted { $0.displayName < $1.displayName }; status = "\(values.count) fournisseurs · catalogue embarqué"
            } else { status = "Catalogue indisponible. Réinstallez le paquet complet." }
        }
    }
    func displayName(_ id: String) -> String { providers.first { $0.id == id }?.displayName ?? id.capitalized }
}

@MainActor
struct ProviderCredentialSetup {
    func saveAPIKey(_ key: String, provider: String) async throws {
        guard AIProviderCatalog.shared.providers.contains(where: { $0.id == provider }), ProviderConnection.kind(provider) == .apiKey,
              let executable = CodexBarService().executable(settings: .shared),
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw IntegrationError.invalidData }
        _ = try await IntegrationProcess().runWithInput(executable,
            arguments: ["config", "set-api-key", "--provider", provider, "--stdin"],
            input: Data(key.utf8), timeout: 10)
    }
}
