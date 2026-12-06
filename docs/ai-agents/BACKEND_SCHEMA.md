# BACKEND_SCHEMA — aucun backend distant

## Flux local

Agent → hook NotchAgentBridge → socket Unix privé → AgentSessionManager (MainActor) → registre et vues. Réponse utilisateur → callback de la même connexion → stdout du hook dans le format natif Claude. Aucun serveur HTTP, réseau distant ou compte.

## Schémas

`AgentEvent` conserve id/provider/project/status/updatedAt/threadID/eventID. `detail` optionnel : state, cwd, model, action, file, tokens, added, removed. Les anciens fichiers restent décodables. Les états sont un enum Codable ; un état inconnu est refusé.

`AgentWireMessage` : version=1, event, permission optionnelle (command, tool, questions). L'indicateur cancelled est interne au serveur ; il est refusé à l'entrée. `AgentWireReply` : decision allow/deny/ask et answers optionnelles, vérifiées contre les questions et options exactes. Seul Claude PermissionRequest possède ce canal dans cette version.

## Stockage

`~/Library/Application Support/NotchUnified/AIAgents/history.json` : désactivé par défaut ; au plus 2 Mo, 128 sessions, 64 événements par session. Pas de commandes, questions, réponses, prompts ou diffs. Métadonnées effaçables ; l'effacement n'efface pas les conversations originales.

`AIAgents/backups/` : sauvegardes UUID 0600 et index des chemins ; les configurations peuvent contenir des secrets, donc elles ne sont jamais loggées. Restauration par aperçu et consentement.

`UserDefaults aiAgents.*` : activation, fournisseurs, historique, affichage fermé, notifications. Les clés agents.* héritées restent valides.

Les fichiers AgentEvents legacy sont un flux distinct conservé pour compatibilité. Ils sont bornés par le bridge existant et ne peuvent pas déclencher une approbation interactive.
