import Foundation
import Combine

@MainActor
final class IntegrationSettings: ObservableObject {
    static let shared = IntegrationSettings()
    @Published var codexBarEnabled: Bool { didSet { save() } }
    @Published var insomniaEnabled: Bool { didSet { save() } }
    @Published var compactEnabled: Bool { didSet { save() } }
    @Published var compactPriority: String { didSet { save() } }
    @Published var refreshSeconds: Double { didSet { save() } }
    @Published var enabledProviders: [String] { didSet { save() } }
    @Published var sources: [String: String] { didSet { save() } }
    @Published var provider: String { didSet { save() } }
    @Published var codexBarPath: String { didSet { save() } }
    @Published var insomniaPath: String { didSet { save() } }
    @Published var cliPath: String { didSet { save() } }
    private let defaults: UserDefaults
    static func validProviderID(_ id: String) -> Bool { id.range(of: "^[a-z0-9][a-z0-9-]{0,63}$", options: .regularExpression) != nil }
    var selectedProvider: String { Self.validProviderID(provider) ? provider : "codex" }
    func enableProvider(_ id: String) {
        guard Self.validProviderID(id) else { return }
        if !enabledProviders.contains(id) { enabledProviders.append(id) }
    }
    func disableProvider(_ id: String) {
        guard enabledProviders.count > 1 else { return }
        enabledProviders.removeAll { $0 == id }
        if provider == id { provider = enabledProviders.first ?? "codex" }
    }
    var providerName: String { selectedProvider.capitalized }
    var selectedSource: String {
        let source = sources[selectedProvider] ?? (["codex", "claude"].contains(selectedProvider) ? "oauth" : "auto")
        return ["auto", "oauth", "api", "cli", "web"].contains(source) ? source : "auto"
    }
    var interval: Double { refreshSeconds.isFinite ? min(3600, max(60, refreshSeconds)) : 300 }
    var refreshKey: String { "\(codexBarEnabled)|\(insomniaEnabled)|\(interval)|\(provider)|\(selectedSource)|\(codexBarPath)|\(insomniaPath)|\(cliPath)" }
    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String) -> Bool { defaults.bool(forKey: "integrations.\(key)") }
        func string(_ key: String, _ fallback: String = "") -> String { defaults.string(forKey: "integrations.\(key)") ?? fallback }
        // Initialize all stored properties first
        codexBarEnabled = bool("codexBarEnabled")
        insomniaEnabled = bool("insomniaEnabled")
        compactEnabled = bool("compactEnabled")
        compactPriority = string("compactPriority", "ai")
        refreshSeconds = defaults.object(forKey: "integrations.refreshSeconds") as? Double ?? 300
        sources = defaults.dictionary(forKey: "integrations.sources") as? [String: String] ?? [:]
        provider = string("provider", "codex")
        enabledProviders = defaults.stringArray(forKey: "integrations.enabledProviders") ?? ["codex", "claude"]
        codexBarPath = string("codexBarPath")
        insomniaPath = string("insomniaPath")
        cliPath = string("cliPath")
        // Then perform logic that uses self
        if !enabledProviders.contains(provider) { enabledProviders.append(provider) }
    }
    private func save() {
        for (key, value) in ["codexBarEnabled": codexBarEnabled, "insomniaEnabled": insomniaEnabled,
                             "compactEnabled": compactEnabled, "compactPriority": compactPriority,
                             "refreshSeconds": refreshSeconds, "sources": sources, "provider": provider, "enabledProviders": enabledProviders, "codexBarPath": codexBarPath,
                             "insomniaPath": insomniaPath, "cliPath": cliPath] as [String: Any] {
            defaults.set(value, forKey: "integrations.\(key)")
        }
    }
}
