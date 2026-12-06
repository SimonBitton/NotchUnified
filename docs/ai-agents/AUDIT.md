# Audit préalable — 5 décembre 2026

## Sources inspectées avant modification

Clones isolés dans `/tmp/notch-agent-audit.ivUjXR/` : Coucou `ff88a07` (Louis-CFM/coucou), SlimIA `a4bf3ed` (TraspJorge/SlimIA). Historique récent consulté avec git log ; cette comparaison concerne ces révisions, pas toutes les branches.

Coucou : `HookServer.swift` (socket, getpeereid, limites, file de permissions), `PillSessionRegistry.swift` (sessions multiples et expiration), `ClaudeHookDetection.swift`, relais et tests. SlimIA : `windows/hook/src/{unix,normalize,reply}.rs`, `windows/src-tauri/src/hooks.rs` et code du transport local. SlimIA est ici un fork Rust/Tauri/Linux/Windows, pas une bibliothèque Swift macOS.

## Architecture de la Notch

App SwiftUI/AppKit macOS 15 ; AppDelegate possède les fenêtres multi-écrans, BoringViewCoordinator/NotchViews la navigation, ContentView les surfaces. IntegratedModules est un groupe Xcode synchronisé. UnifiedModuleHost arrête les modules système. Les packages Teleprompter et WhatCable restent indépendants. Les moteurs CodexBar, Handy, Lumio et Insomnia appartiennent aux intégrations existantes ; aucune récupération de quota ou transcription n'est à ajouter.

Agents existants : AgentMonitor (collecteur de fichiers, alertes, maintien éveillé), CodexSessionObserver (FSEvents, curseurs incrémentaux, réconciliation 15 s), AgentHooks/OpenCodeHooks (configurations), NotchAgentBridge (projection sans prompts). AgentModuleView propose En cours/À vérifier/Terminés avec accusé de consultation persistant. Il faut préserver ce comportement.

Six fichiers AIAgents existaient déjà, non suivis par Git : ne pas considérer leur documentation comme preuve de fonctionnement. Défauts observés : registre qui modifie une copie sans la réinsérer ; états fins jamais reçus ; fournisseurs toujours connectés ; lecture de terminationStatus avant fin de Process ; réglages constants ou vides ; décisions supprimées sans livraison ; Gemini écrit un mauvais schéma et écrase les hooks ; fichier Copilot non chargé par le CLI ; aucune mesure démontrée.

## Réutilisation et simplification

Composants Swift techniquement réutilisables de Coucou : transport Unix et authentification par UID de HookServer, modèle de sessions et expiration de PillSessionRegistry, détection conservatrice de hooks. Ils dépendent toutefois d'AppState, des pills, du routage et des modules Coucou : les importer directement créerait une seconde architecture. Choix : implémentation propre dans la Notch, inspirée de ces mécanismes, sans copie de leur moteur monolithique.

SlimIA apporte une séparation nette relais/normalisation/réponse, vérification bilatérale d'identité locale, prévisualisation des configurations et retour aux permissions natives en l'absence de décision. Aucun Rust, Node, WebView ou Tauri ajouté à l'app. Le plugin OpenCode existant reste du JavaScript exécuté par OpenCode, aucun moteur embarqué dans Notch.

## Sécurité et limites

Socket Unix privé, UID vérifié des deux côtés, tailles et connexions bornées. Aucun endpoint HTTP, compte ou secret ajouté. Un autre processus du même utilisateur peut agir comme cet utilisateur : ce canal n'isole pas un compte macOS déjà compromis. Les événements legacy de fichiers ne peuvent jamais fournir un canal d'approbation. Commandes/questions affichées uniquement en mémoire ; aucune exécution shell par la Notch. Pas d'approbation automatique ou persistante.

Permissions interactives : Claude PermissionRequest seulement au départ. Cursor/OpenCode/Gemini/Codex : monitoring et ouverture de la source, pas de prétendue réponse interactive. Copilot : schéma officiel à adapter séparément ; aucune déduction à partir du seul exécutable gh.

## Licences

Les deux LICENSE inspectés sont MIT, © 2026 Louis Raillé. LICENSE-ASSETS exclut noms, personnages, icônes, sons et médias de la licence de code. Aucun de ces assets n'est importé. La Notch conserve sa GPL et toutes ses notices existantes. Aucune conclusion juridique supplémentaire n'est déduite.

## Validation à effectuer

Tests purs, transport Unix réel avec données de test, configurations dans un HOME temporaire, build complet macOS. Mesures CPU/RSS/latence à distinguer du rendu écran et des agents réels. Ne pas modifier les configurations réelles sans aperçu et consentement explicite. Caméra, microphone, capot et périphériques ne sont pas actionnés pour cet audit.
