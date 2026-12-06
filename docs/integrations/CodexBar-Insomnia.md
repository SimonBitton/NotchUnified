# Quotas et anti-veille — audit et évolution

Audit du 21 novembre 2026. Extension de l’application existante, sans changement des réglages antérieurs.

## Évolution du 25 novembre 2026 : intermédiaire Insomnia facultatif

Pour le mode **Capot fermé**, la présence d’une installation compatible de l’utilitaire antiveille Insomnia donne désormais la priorité à son interface publique `--session`. Notch lance l’app pour les commandes explicites et vérifie à la fois son statut et le réglage `SleepDisabled`. Le client API homonyme est exclu. Une session native existante conserve son moteur jusqu’à son arrêt ; un refus Insomnia ne provoque aucun démarrage natif de secours. Sans installation compatible, le moteur Notch autonome reste utilisé.

Avec le protocole v1, Notch propose des durées finies de 1 minute à 24 heures ; les sessions illimitées restent réservées au moteur Notch. Aucun réglage Insomnia n’est modifié, et aucune copie de l’app n’est embarquée. Voir la section datée de `VALIDATION.md` pour les tests réalisés et les limites matérielles. Les paragraphes antérieurs ci-dessous décrivent les étapes historiques.

## Version autonome actuellement implémentée

La demande ultérieure remplace les deux dépendances applicatives : le moteur officiel **CodexBarCLI 0.61.0 arm64** est embarqué avec son resource bundle, licences et empreinte immuable. Le panneau propose **Codex ou Claude** avec quotas, coûts et détails propres au fournisseur choisi. Il n’utilise plus d’ouverture d’application ni d’API AX pour CodexBar. Les requêtes OAuth réutilisent les identifiants gérés par les CLIs officiels, pas les cookies d’une application à maintenir ouverte. Le bouton Connexion ouvre le CLI officiel du fournisseur dans Terminal. Le moteur Codex a fourni des quotas réels depuis son emplacement embarqué ; Claude n’avait pas d’identifiants OAuth accessibles et demande donc une connexion utilisateur, sans quota simulé.

L’onglet Anti-veille utilise **AwakeSession et les assertions IOKit de Notch**. Insomnia n’est plus appelé. La durée, prolongation, arrêt, écran, secteur, seuil batterie et déclenchements sont directement gérés par Notch. Les anciens réglages sont préservés. Une nouvelle installation laisse l’écran s’éteindre par défaut, tout en gardant le système éveillé pendant une session. Une fermeture de notch ne termine pas une session volontaire ; quitter l’app la termine. Le capot fermé et la veille manuelle restent des motifs de sommeil possibles avec l’API publique choisie. Aucun pmset privilégié, règle sudoers ou agent de récupération n’est ajouté.

Les paragraphes ci-dessous décrivent l’audit et les premières étapes historiques ; cette version autonome les remplace pour les points d’architecture et d’interface.

## Interface actuelle : deux onglets séparés

Réorganisation demandée le 21 novembre 2026 après la première livraison : **Insomnia** (œil) occupe la place de l’ancien onglet Anti-veille ; **CodexBar · Codex** (graphique) remplace l’onglet commun. Les identifiants internes `.awake` et `.integrations` restent inchangés pour préserver la navigation. Les préférences d’intégration existantes sont conservées ; le choix de fournisseur n’est plus proposé, les requêtes utilisent explicitement `--provider codex` et les réponses des autres fournisseurs sont exclues.

Le panneau Codex comprend trois sous-vues : Quotas (session, semaine, réinitialisations relatives et absolues, rythme et crédits), Coûts (aujourd’hui/période, jetons, graphique quotidien, modèles, détails des jetons, jours et projets), Détails (compte, forfait, source, état OpenAI, date de mesure, informations supplémentaires fournies et liens officiels). Les valeurs manquantes restent indisponibles. Les estimations de coût sont identifiées comme telles ; une couverture incomplète et un cache ancien sont signalés. Les sous-totaux par modèle incomplets ne deviennent pas des totaux fiables.

Les cycles de lecture sont séparés : l’onglet Insomnia ne lance aucun relevé Codex ; le panneau Codex n’interroge pas Insomnia. L’ancien module natif AwakeSession et ses réglages restent dans le dépôt, mais son démarrage automatique au lancement et son observation dans le bandeau sont retirés afin d’éviter des règles anti-veille invisibles en parallèle d’Insomnia. Le bandeau affiche désormais le statut de session Insomnia encore frais. Les actions de démarrage restent explicites et confirmées.

## Architecture Notch examinée

`boringNotchApp` instancie les fenêtres AppKit/SkyLight ; `BoringViewModel` gère l’ouverture et la fermeture et `BoringViewCoordinator` sélectionne l’onglet. `ContentView` compose le bandeau fermé, les notifications prioritaires et la vue ouverte. `TabSelectionView` assure la navigation. Les modules SwiftUI sont rassemblés dans `IntegratedModules` et certains possèdent déjà un moniteur partagé. Les packages Téléprompteur et WhatCable restent séparés. Les services existants comprennent média, calendrier, batterie, caméra, anti-veille, rappels, mesures système et capteurs de la notch. Leurs sources et les changements locaux préexistants sont préservés.

L’ajout comprend modèles décodables, réglages persistants sous `integrations.*`, exécuteur de processus injecté par protocole, services distincts et gestionnaire observable partagé. Les chemins ne sont jamais interprétés par un shell. Aucun nouveau package ou helper privilégié n’est embarqué.

## CodexBar

Source MIT : https://github.com/steipete/CodexBar
Révision examinée : `a26ca57b518667a659d69524c473af2735069612`.
Contrat : `docs/cli.md`, `Sources/CodexBarCore/UsageFetcher.swift`, CLI `usage --help` de l’installation locale.

Le projet fournit une app macOS, un CLI Swift et des fetchers propres aux fournisseurs. La réutilisation de son cœur comme dépendance embarquée ajouterait des dépendances et des accès aux authentifications. Le CLI public fournit une frontière plus simple. L’interface serveur HTTP existe dans l’amont actuel, mais n’est pas nécessaire et aucun serveur permanent n’est lancé.

Méthode retenue : `CodexBarCLI usage --provider codex --format json --status` et `CodexBarCLI cost --provider codex --format json`. Recherche de l’app par bundle `com.steipete.codexbar`, puis helper embarqué `Contents/Helpers/CodexBarCLI`, liens Homebrew standards ou chemin explicite. Le CLI autonome fonctionne également sans app.

Le décodeur accepte objet ou tableau ; pour le fournisseur choisi il lit `usage.primary`, `secondary`, `tertiary`, `usedPercent`, `windowMinutes`, `resetsAt`, `updatedAt`, `accountEmail`, ainsi que titre, quota absolu et unité s’ils existent. Les fenêtres synthétiques signalées par `isSyntheticPlaceholder` ne deviennent pas un faux quota zéro. Un dépassement de 100 % reste affiché avec barre plafonnée et reste égal à zéro. Les champs inconnus sont ignorés. Les identités, forfaits, rythmes et crédits sont décodés lorsqu’ils sont exposés. Le CLI `cost` fournit les estimations, jetons et modèles issus de ses relevés locaux ; aucun modèle, coût ou quota absolu n’est inventé en l’absence de champ correspondant.

Le panneau est dédié à Codex, conformément à la dernière demande. Les sources, fournisseurs disponibles et authentifications sont déterminés par CodexBar, sans liste prétendant que tous sont utilisables. Notch ne lit ni cookies, ni jetons, ni configuration secrète. Les autorisations éventuellement demandées par CodexBar restent gérées par cette application. Les erreurs de processus sont génériques pour ne pas exposer stderr ou des secrets.

Vérification réelle : installation locale CodexBar 0.61.0 ; interrogation Codex réussie avec deux fenêtres et dates. La réponse réelle est passée dans le décodeur de Notch ; aucune identité n’a été imprimée. La commande cost réelle a également été décodée et rendue. Les autres fournisseurs sont exclus du panneau.

## Insomnia

Source MIT : https://github.com/krishhgg/Insomnia
Révision examinée : `3f474ff22e25d32d1789b0d23784551a225d5040`.
Contrat : README, `Resources/Info.plist`, `Sources/Insomnia/Core/SessionCommand.swift`.

Il s’agit d’un utilitaire de sessions anti-veille, avec règles batterie/température, comportement capot fermé et mécanismes de restauration. Ce n’est pas le client API homonyme. Le bundle attendu est `com.kgarg.insomnia`. Le projet actuel exige Apple Silicon et macOS 26 ; son intégration optionnelle n’élève pas la cible macOS 15 de Notch.

Méthode retenue : binaire de l’app, seulement si `InsomniaSessionCommandVersion == 1` :

- `--session status` : lecture seule, renvoie `no session is running` ou `running until <ISO8601> (...)`.
- `--session start <secondes>`, `extend <secondes>`, `end` : commandes explicites qui pilotent l’app ouverte.

Le CLI échange des requêtes/réponses locales avec l’app. Notch utilise uniquement ce CLI, sans écrire directement ces fichiers, sans AppleScript, sans API privée et sans changer pmset ou sudoers. Un démarrage demande confirmation et réutilise les règles configurées dans Insomnia. Une session commencée volontairement continue après fermeture de Notch ; l’observation, elle, s’arrête. Après une erreur ou un timeout, vérifier Insomnia avant de répéter : une commande déjà prise en charge peut avoir eu un effet.

Détection par bundle et chemin exact de l’app en cours. Priorité au dossier `~/Applications`, puis `/Applications` et Launch Services ; un chemin explicite invalide ne provoque pas d’exécution d’une autre app. Une version sans protocole est limitée à l’ouverture. Aucun paramètre privilégié ou réglage d’automatisation non exposé n’est piloté.

Vérification réelle : `~/Applications/Insomnia.app` version 0.2.0, protocole 1, réponse status « aucune session active ». `/Applications/Insomnia.app` porte un autre bundle (`com.insomnia.app`) et est correctement rejetée. Aucun start/extend/end réel n’a été envoyé pour ne pas modifier la veille pendant les tests. L’installation d’Insomnia, son agent de récupération et ses permissions éventuelles restent hors de cette modification.

## Cycle de vie et performances

Deux intégrations et indicateur compact désactivés par défaut. Fréquence configurable de 60 à 3600 secondes (5 minutes par défaut). SwiftUI annule la tâche de relevé à la fermeture ou au changement d’onglet ; le processus en cours est terminé et récolté. Aucun polling de fournisseur en arrière-plan dans la notch fermée. L’indicateur compact, en aile latérale hors du capteur, utilise seulement le cache mémoire, avec invalidation après deux intervalles ou erreur. Batterie/HUD existants restent prioritaires. La priorité réglable choisit la session Insomnia ou la consommation IA, sans juxtaposer les deux.

Les processus tournent hors du thread principal, ont stdin fermé, stderr ignoré, sortie plafonnée à 2 Mo et délais de 30 s pour CodexBar, 5 s pour status Insomnia et 65 s pour les commandes (le protocole attend jusqu’à 60 s). Le cache contient uniquement les valeurs décodées, jamais la réponse JSON complète. Le fichier temporaire de sortie est privé et supprimé à la fin. Les tests vérifient délais et annulation. L’indicateur se met à jour à la minute sans animation permanente. Pas de benchmark énergétique de longue durée réalisé.

## Fichiers de cette intégration

Créés : `IntegratedModules/Integrations/IntegrationModels.swift`, `IntegrationProcess.swift`, `IntegrationSettings.swift`, `IntegrationServices.swift`, `IntegrationManager.swift`, `IntegrationsView.swift`, `CodexBarModuleView.swift`, `InsomniaModuleView.swift` (sous `boringNotch/`), `Tests/IntegrationChecks.swift`, ce document.
Modifiés : `ContentView.swift`, `components/Tabs/TabSelectionView.swift`, `components/Settings/SettingsView.swift`, `enums/generic.swift`, `models/BoringViewModel.swift`, `components/Notch/BoringHeader.swift`, `IntegratedModules/UnifiedModuleHost.swift`, `scripts/test-local.sh`, `VALIDATION.md`, `README-NOTCH-UNIFIED.md`, `THIRD_PARTY_LICENSES`.

Aucun code tiers ou binaire des deux projets n’est redistribué. Les licences des autres modules demeurent intactes.

## Correctifs d’ouverture et de refus de session

Le bouton CodexBar ne peut pas ouvrir une fenêtre principale inexistante : il lance l’app par NSWorkspace puis tente son menu avec l’API publique d’accessibilité, uniquement si Notch a déjà l’autorisation. Il ne demande aucune nouvelle permission. Les accès AX sont limités aux éléments de barre des menus du processus CodexBar, bornés en nombre et en durée ; aucun clic global, raccourci synthétique, schéma URL inventé ou accès privé. Si le menu ne peut pas être présenté, le panneau affiche explicitement que CodexBar est ouvert dans la barre des menus et indique où cliquer. Les erreurs de lancement sont affichées, le bouton est désactivé pendant l’ouverture.

Un refus Insomnia ne signifie pas que la session s’est arrêtée. Les refus connus du protocole sont traduits via une liste fermée de messages ; une sortie arbitraire reste masquée. Après une commande refusée, Notch relit `status`, garde l’activité réelle et affiche l’erreur d’action séparément. Démarrer est désactivé pendant une session et +15 min en l’absence de session. Les journaux réels du 21 novembre indiquaient un démarrage réussi suivi d’un second démarrage refusé car la session était déjà active ; aucune nouvelle session n’a été lancée pour diagnostiquer ce cas.

## Correction du 23 novembre : véritable mode capot fermé

Le panneau Anti-veille propose désormais deux modes explicites. **Capot ouvert · macOS** conserve AwakeSession et ses règles. **Capot fermé · Insomnia** pilote l’installation existante `com.kgarg.insomnia` via le protocole public `--session`, après contrôle de `InsomniaSessionCommandVersion == 1`. Le client API homonyme dans `/Applications` est exclu. Le mode capot fermé est présenté par défaut ; il reste désactivé si aucune installation compatible n’est détectée. Notch conserve sa cible macOS 15 ; Insomnia a ses propres prérequis système.

`LidAwakeSession` gère les commandes start/extend/end hors du cycle de vie de l’onglet pour qu’une navigation ne coupe pas une commande déjà acceptée. Les commandes sont sérialisées, la durée bornée à 1 min–24 h, et une erreur entraîne une relecture de l’état sans répétition automatique de la mutation. Le statut est relevé toutes les 10 s uniquement quand le panneau correspondant est visible ; quitter l’onglet annule ce relevé. La session elle-même appartient à Insomnia et continue à la fermeture de la notch ou à la sortie de Notch, avec sa restauration et ses règles batterie/thermiques. Notch n’installe pas de sudoers, ne modifie pas la configuration Insomnia et n’exécute pas de mutation pmset directement.

Une session annoncée active ne suffit plus : le texte « blocage système confirmé » exige aussi un readback `pmset -g` contenant la ligne `SleepDisabled 1`. Cela confirme le réglage global, pas un test matériel de fermeture du capot. Le mode natif et le mode Insomnia affichent leur propre état ; il faut arrêter le mode actif avant de démarrer l’autre depuis le panneau.

Essai du moteur installé : démarrage CLI d’une minute → `running until …` et `SleepDisabled 1` ; arrêt → `no session is running` et `SleepDisabled 0`. Aucune fermeture matérielle du capot effectuée. Le maintien capot fermé peut impliquer les réglages d’écran, son et énergie qu’Insomnia gère déjà ; le panneau invite à utiliser une surface ventilée.

## Actions du capot et réglages effectifs — 25 novembre 2026

Le comportement complet demandé (écran/clavier à zéro, son muet, économie, suspension sélective et restauration) est confié à Insomnia via son interface publique déjà intégrée. Le moteur natif est nommé « Notch simple » et ses limites sont explicites. Un port autonome complet n’est pas validé ici : le backend DisplayPower d’Insomnia utilise DisplayServices/CoreBrightness privés et limite certaines opérations aux OS mesurés, alors que Notch doit rester compatible macOS 15.

Le panneau ajoute une section dépliable des valeurs **enregistrées** dans `~/Library/Application Support/Insomnia/config.json` (ou le chemin `INSOMNIA_HOME` du processus). Lecture seule bornée à 256 Kio, refus des liens symboliques et des fichiers non réguliers. Clés absentes ou invalides : « À vérifier », sans présumer de valeurs par défaut. Ce récapitulatif ne mesure pas l’état matériel ni les migrations en mémoire ; les réglages dans Insomnia restent la référence. Aucun nouveau moniteur : le fichier est lu lors du relevé du panneau visible ou d’une commande explicite. Le bouton d’ouverture ne transmet aucune commande de session et indique où trouver Settings dans le menu de l’app.

La machine ne contient actuellement aucune app `com.kgarg.insomnia`, malgré une ancienne configuration conservée. L’archive stable 0.2.0 locale a été vérifiée contre SHA256SUMS, le SHA publié et l’attestation du workflow release/ref `refs/tags/v0.2.0`/commit `7b0044960446a3e280c682eed57a3ef53f86e6ff`. Bundle réextrait, signature deep/strict et protocole v1 vérifiés. L’installation officielle reste une étape utilisateur : elle demande un mot de passe administrateur et ajoute l’app, l’agent de récupération et une règle sudoers pour les quatre commandes pmset documentées. Aucun installateur privilégié ni mutation de veille exécuté ici.
