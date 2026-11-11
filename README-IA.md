# Notch 2.7.9 — Mes IA

Le huitième onglet, IA, centralise les demandes d’action. Un compteur reste visible tant qu’une demande attend une réponse. Un pop-up sous la notch s’affiche pendant 12 secondes, sans voler le clavier ; il permet d’ouvrir l’IA ou la liste. Le son est facultatif. Ouvrir une demande ne l’approuve pas et ne la supprime pas. La croix de la liste permet de la retirer manuellement.

## Connexion

Dans Notch → IA → Connexions :

- **Connecter les outils de code** ajoute des hooks à Codex (`~/.codex/hooks.json`), Claude Code (`~/.claude/settings.json`) et Gemini CLI (`~/.gemini/settings.json`). Les réglages et hooks existants sont conservés, avec une copie initiale `.notch-ai-backup` des fichiers existants. Les appels répétés n’ajoutent pas de doublons. Recharge les sessions ; Codex peut demander de vérifier et approuver la définition des hooks. La ligne `notify` existante de Codex reste intacte. Un environnement qui interdit les hooks ne peut pas émettre ces alertes.
- **Connecter Chrome** installe le relais natif uniquement pour cette extension. Clique ensuite sur **Dossier extension**, puis dans Chrome → Extensions → Mode développeur → Charger l’extension non empaquetée, sélectionne le dossier `BrowserBridge` contenu dans Notch.app/Contents/Resources. Recharge les pages IA. L’extension demande l’accès à ChatGPT, Claude et Gemini ainsi que la communication avec son relais local. Son bouton « Tester la connexion » déclenche une alerte.

La version actuelle de l’app doit rester à `/Applications/Notch.app` après la connexion, car les outils et Chrome enregistrent le chemin de son relais. Si tu la déplaces, reconnecte-les depuis le nouvel emplacement.

## Signaux suivis et limites

| Source | Demande | Retrait automatique |
| --- | --- | --- |
| Codex avec hooks actifs | `PermissionRequest`, `request_user_input` via `PreToolUse` | Fin de l’outil concerné, prompt suivant, interruption ou fin de session/tour |
| Claude Code | `PermissionRequest`, `AskUserQuestion`, notifications `permission_prompt` et `elicitation_dialog` | Fin de l’outil concerné, prompt suivant ou fin de session/tour |
| Gemini CLI | Notification `ToolPermission` | Après l’outil concerné, prompt suivant ou fin de session/tour |
| ChatGPT, Claude et Gemini web dans Chrome | Boutons explicites d’autorisation ou d’envoi de réponses dans un panneau de dialogue/approbation visible | Panneau disparu, changement de conversation ou fermeture de l’onglet |

La détection web dépend de la structure des sites : il s’agit d’un complément, pas d’une garantie pour toutes les demandes. Une phrase dans une réponse, une fin de génération, un bouton « Continuer » générique ou un extrait de code ne suffisent pas à déclencher une alerte. Les fenêtres fugitives de moins d’environ 1,2 seconde sont ignorées. Les boutons supplémentaires d’un site peuvent nécessiter une mise à jour du détecteur. Les essais avec des pages de test ne remplacent pas une vérification de chaque interface réelle.

Les applications natives sans hooks compatibles et les sites hors de ces quatre domaines ne sont pas surveillés. L’application native Codex peut être couverte lorsque son moteur active les hooks configurés ; ce n’est pas une lecture de son écran. Aucune permission Accessibilité supplémentaire, capture permanente de l’écran ni lecture de l’historique des conversations n’est ajoutée.

## Données et comportement

Le relais transmet uniquement un fournisseur, un identifiant de session, un état et un libellé générique ; les outils peuvent aussi fournir le nom du dossier du projet. Le navigateur ajoute l’URL de conversation sans requête ni fragment. Le texte des conversations, les commandes, les arguments des outils et les réponses de l’IA ne sont pas enregistrés. L’extension n’effectue aucun appel réseau pour Notch ; elle parle à son hôte natif. Les liens ouverts sont limités aux domaines IA autorisés en HTTPS.

Les événements restent sous `~/Library/Application Support/NotchUnified/AI`, avec fichiers en lecture/écriture pour l’utilisateur courant. Au maximum 50 demandes sont conservées pendant 24 heures. Un redémarrage restaure la liste sans réafficher tous les anciens pop-ups. Les alertes de test ne sont pas enregistrées. Un ordinateur en veille n’affiche pas de nouveau pop-up ; les demandes restent dans l’onglet au réveil. Le pop-up est une fenêtre locale propre à Notch ; il ne suit pas automatiquement le mode Concentration de macOS. Il peut être désactivé dans Connexions.

Le bouton Ouvrir renvoie à la conversation web. Pour un outil en terminal, il ouvre Codex ou Terminal ; il ne sait pas sélectionner un onglet terminal/tmux précis. Il n’exécute jamais de commande provenant d’une alerte et ne répond jamais aux demandes à ta place.

## Validation et compilation

Les tests `Tests/AIEventChecks.swift` vérifient l’isolation des sessions, les outils en parallèle, la suppression des doublons, les dates et les URL. `Tests/test-ai-bridge.py` utilise un relais compilé avec `-D NOTCH_AI_TESTING` et un dossier temporaire ; il vérifie les configurations existantes, l’idempotence, les permissions des fichiers, l’absence de décisions d’approbation, le filtrage des données, le protocole natif et l’origine de l’extension. Cette option de test n’est pas présente dans le relais livré.

Compiler via Xcode, Product → Build For → Profiling pour Release, puis :

```bash
bash scripts/package-local.sh "/chemin/DerivedData/Build/Products/Release/Notch Unified.app"
```

La signature est locale ad hoc, comme celle de la version précédente ; aucun service de publication ni certificat payant n’a été ajouté.

Inspiré des événements et principes de [cppcooper/codex-notify](https://github.com/cppcooper/codex-notify), et des documentations officielles Codex, Claude Code et Gemini CLI. Le relais et l’extension sont une implémentation indépendante ; le script distant d’installation de code-notify n’a pas été exécuté.
