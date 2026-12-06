# Fournisseurs et limites vérifiées dans le code

| Agent | Source | Champs supplémentaires | Contrôle |
|---|---|---|---|
| Codex | Observateur JSONL/FSEvents existant, réconciliation des reprises ; notify facultatif | cwd, modèle turn_context, total_token_usage.total_tokens lorsque présents | Ouverture de la discussion UUID ; décisions dans Codex |
| Claude Code | Hooks ~/.claude/settings.json → helper → socket | Outil, état fin, cwd, modèle si fourni, chemin de fichier si fourni | PermissionRequest : accord unique/refus ; AskUserQuestion à choix validés ; retour au terminal sinon |
| Cursor | Hooks ~/.cursor/hooks.json | État, outil, cwd et chemins si fournis | Ouverture de Cursor ; aucune fausse capacité d'approbation |
| OpenCode | Plugin existant ~/.config/opencode/plugins/notch-unified.js, 1.x/2.x selon installation | cwd et états projetés par le plugin | Ouverture de la source, décisions dans OpenCode |
| Gemini CLI | Hooks ~/.gemini/settings.json, événements SessionStart/BeforeAgent/BeforeTool/AfterTool/AfterAgent/SessionEnd | cwd, outil, modèle/fichiers si fournis | Monitoring uniquement |
| Copilot CLI | Hooks personnels ~/.copilot/hooks/notch-unified.json ; sessionStart/userPromptSubmitted/preToolUse/postToolUse/agentStop/errorOccurred/sessionEnd | sessionId, cwd, outil | Monitoring uniquement ; détection de copilot, pas de simple gh |
| Agents ajoutés | Registre legacy AgentApplicationRegistry | Métadonnées projetées disponibles | Ouverture de l'application enregistrée |

Le modèle expose les états Idle, Thinking, Working, Reading, Editing, Executing, Waiting for permission, Waiting for input, Completed, Failed, Disconnected. Chaque source fournit seulement les distinctions dont elle dispose.

Les hooks sont planifiés et testés dans un HOME temporaire. Aucune session réelle Claude/Cursor/Gemini/Copilot n'a été exécutée ni modifiée pour activer ces hooks pendant cette intervention. Le test du helper réel utilise une fixture et un refus, sans exécuter de commande d'agent. L'installation des CLI et la version de leurs hooks doivent être confirmées sur la machine cible.

Les lignes ajoutées/supprimées par session restent absentes si l'agent ne les fournit pas. Le panneau Git lit l'état actuel du projet entier, incluant les autres auteurs ; les diffs ne sont pas attribués à l'agent. Les fichiers Git non suivis sont exclus de ce panneau.

Sources de schémas consultées le 5 décembre 2026 :
- https://code.claude.com/docs/en/hooks
- https://geminicli.com/docs/hooks/reference/
- https://docs.github.com/en/copilot/reference/hooks-reference
- Sources clonées Coucou ff88a07 et SlimIA a4bf3ed, voir AUDIT.md.
