import Foundation

/// Methods documented for the bundled 0.61.0 engine; listing a method is not an auth check.
enum ProviderConnection {
    enum Kind { case accountCLI, local, browser, apiKey, advanced }
    static func commandID(_ id: String) -> String {
        ["azureopenai": "azure-openai", "alibaba": "alibaba-coding-plan", "alibabatokenplan": "alibaba-token-plan", "qwencloud": "qwen-cloud", "abacus": "abacusai", "groq": "groqcloud"][id] ?? id
    }
    static func same(_ left: String, _ right: String) -> Bool { commandID(left) == commandID(right) }
    static func kind(_ id: String) -> Kind {
        if ["codex", "claude"].contains(id) { return .accountCLI }
        if ["gemini", "antigravity", "jetbrains", "zed", "kiro", "augment", "amp", "grok", "vertexai", "muse", "coderabbit", "nous"].contains(id) { return .local }
        if ["cursor", "opencode", "opencodego", "alibaba", "alibabatokenplan", "qwencloud", "manus", "devin", "t3chat", "windsurf", "perplexity", "mimo", "abacus", "mistral", "commandcode", "notion", "replicate", "zoommate", "sakana", "poe"].contains(id) { return .browser }
        if ["openai", "azureopenai", "factory", "zai", "minimax", "kimi", "kilo", "moonshot", "ollama", "synthetic", "warp", "openrouter", "elevenlabs", "deepseek", "deepinfra", "codebuff", "crof", "venice", "groq", "llmproxy", "litellm", "deepgram", "chutes", "clinepass", "fireworks", "neuralwatt", "clawrouter", "zenmux", "aiand", "xai", "ibmbob", "huggingface", "doubao"].contains(id) { return .apiKey }
        return .advanced
    }
    static func title(_ id: String) -> String {
        switch kind(id) { case .accountCLI: return "Compte via CLI officiel"; case .local: return "Session locale existante"; case .browser: return "Compte web / session existante"; case .apiKey: return "Clé API ou token"; case .advanced: return "Configuration du fournisseur" }
    }
    static func instructions(_ id: String) -> String {
        if id == "codex" { return "Le bouton ci-dessous ouvre Terminal et lance codex login. Choisissez votre compte ChatGPT dans le navigateur, validez, puis revenez ici et cliquez sur Vérifier l’accès. Si Terminal indique déjà une connexion active, vérifiez simplement l’accès. Aucun notify ni clé API à copier pour ce mode. Le suivi des tâches dans Salle IA est automatique et indépendant." }
        if id == "claude" { return "Connectez Claude Code avec claude auth login, puis vérifiez l’accès. Le suivi des tâches utilise séparément les hooks Claude." }
        if id == "gemini" { return "Connectez le CLI Gemini officiel. Le moteur réutilise ses identifiants locaux ; ajouter ce fournisseur ne lance aucune conversation." }
        if id == "cursor" { return "Connectez votre compte dans Cursor ou sur son tableau de bord. Le moteur essaie les sources Cursor disponibles. Une session web n’est pas une clé API ; n’entrez pas votre mot de passe ici." }
        if id == "copilot" { return "Ce moteur utilise un token Copilot existant/configuré. Consultez le guide Copilot pour le flux de connexion pris en charge par cette version." }
        switch kind(id) {
        case .local: return "Connectez d’abord l’application ou le CLI officiel. Le moteur consulte ensuite la source locale documentée. Vérifier confirme les données réellement accessibles."
        case .browser: return "Connectez-vous au tableau de bord officiel. Le moteur peut réutiliser une session existante selon ce fournisseur ; les accès au navigateur ou au trousseau restent soumis aux permissions macOS. Le guide décrit les alternatives manuelles."
        case .apiKey: return "Utilisez une clé ou un token du fournisseur, jamais un mot de passe. Certains fournisseurs exigent aussi un compte, un projet ou une URL : configurez ces champs selon le guide avant de vérifier."
        default: return "Suivez le guide du fournisseur pour les identifiants et les champs complémentaires. Aucune connexion OAuth générique n’est inventée."
        }
    }
    static let costProviders: Set<String> = ["codex", "claude", "cursor", "openai", "mistral", "bedrock", "vertexai", "opencodego"]
    static let probeProviders: Set<String> = ["azureopenai", "azure-openai", "doubao"]
}
