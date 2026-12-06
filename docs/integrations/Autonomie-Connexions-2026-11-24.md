# Notch autonome, connexions et poignée — 24 novembre 2026

Ce document décrit la version courante et remplace les points d’architecture historiques qui exigeaient l’application Insomnia.

## Application unique

Notch utilise son propre moteur `NotchPowerGuard` pour le capot fermé et ses assertions IOKit pour le capot ouvert. Le moteur de quotas CodexBarCLI 0.61.0 est déjà embarqué dans le bundle avec ses notices MIT ; l’application CodexBar ne participe pas au fonctionnement. Les applications `com.kgarg.insomnia` (installation utilisateur et copie de téléchargement) et `com.steipete.codexbar` ont été fermées et mises à la Corbeille, ainsi que le LaunchAgent `com.insomnia.backstop`. Les configurations et identifiants nécessaires aux comptes ont été conservés. Le client API homonyme `/Applications/Insomnia.app`, bundle distinct `com.insomnia.app`, est indépendant de cette intégration et a été conservé.

Après suppression des apps, une requête OAuth réelle du moteur embarqué a renvoyé des quotas Codex exploitables. Aucun nouvel accès à un fournisseur payant n’a été déclenché.

## Capot fermé natif

`Tools/PowerGuardCore.swift` gère un journal privé atomique, un verrou interprocessus et les phases arming/running/restoring. Le journal est écrit avant toute mutation. L’état global doit initialement être `SleepDisabled 0` ; une protection préexistante d’un autre outil n’est pas reprise arbitrairement. Les seules mutations système sont les commandes fixes `sudo -n /usr/bin/pmset -a disablesleep 1` et `… 0`, suivies d’un readback. Les arguments ne passent pas par un shell.

Le LaunchAgent utilisateur `local.simon.notchunified.powerguard`, avec le helper stable sous `~/Library/Application Support/NotchUnified/PowerGuard`, assure la récupération indépendamment de l’application, y compris si le bundle de Notch est retiré pendant la session. Contrôle au changement du journal et toutes les 15 secondes ; restauration à l’échéance, après démarrage interrompu, sous 10 % de batterie hors secteur, ou à température critique. Un échec conserve le journal pour une nouvelle tentative. Ce mécanisme n’est pas un daemon root : le logout, le redémarrage, l’arrêt de launchd ou le retrait de l’autorisation système restent des scénarios matériels à vérifier.

L’autorisation limitée de veille déjà présente sur ce Mac (historiquement installée dans `/etc/sudoers.d/insomnia`) a été conservée. Il s’agit d’une règle macOS permettant les commandes système, pas d’un appel à un exécutable Insomnia. Aucun nouveau droit administrateur n’a été ajouté silencieusement. Pour une machine sans cette autorisation, Notch embarque `PowerAuthorization.command` : une action explicite « Configurer l’autorisation » ouvre l’installateur, demande l’autorisation administrateur macOS et installe sa propre règle `/etc/sudoers.d/notch-unified` limitée aux deux commandes. Cet installateur n’a pas été exécuté pendant cette mission puisque les droits nécessaires existaient déjà.

Les deux modes proposent 15 min, 30 min, 1 h, 2 h, **Illimitée** et **Personnalisée** (1 à 1 440 minutes). Une session illimitée reste soumise aux règles batterie/température du moteur ; elle ne dépend pas d’une fausse échéance lointaine. Les réglages antérieurs du moteur IOKit sont préservés. Une session capot fermé en cours prend priorité sur les assertions automatiques des agents ; une session native manuelle doit être arrêtée explicitement avant de changer de moteur.

Essais réels : démarrage de trois secondes avec le helper natif, `SleepDisabled 1`, puis récupération automatique par launchd et retour à 0, sans l’application Notch. Une session Insomnia active a été transférée en conservant sa date de fin, puis a expiré normalement. Essai UI d’une session illimitée : confirmation du blocage, état « Illimitée », puis arrêt et restauration vérifiés. Aucune fermeture physique du capot n’a été effectuée.

## Connexion Codex : cause et correction

La configuration `notify` montrée par Simon était valide et le helper présent, mais aucun fichier d’événement n’avait été reçu. Le client utilisé écrivait en revanche de vrais événements `task_started` et `task_complete` dans les journaux locaux. La présence de la ligne TOML n’était donc pas une preuve que ce client appelait notify.

Notch observe maintenant `~/.codex/sessions` (ou CODEX_HOME absolu fourni à son lancement) en lecture seule via FSEvents. Une première lecture en flux construit l’état, puis seuls les octets ajoutés sont lus. Cela corrige le cas des conversations de plus de 2 Mio dont la fin seule ne contient plus l’événement de démarrage. Budget initial de 64 Mio par fichier, 32 fichiers par lot, lignes plafonnées à 1 Mio ; les cas dépassant ces limites restent inconnus plutôt que simulés. L’état conservé comprend uniquement identifiant haché, fournisseur, nom de dossier, statut, date et UUID. Le texte des prompts, réponses, instructions et outils n’est pas conservé dans le modèle ou exporté.

La première découverte couvre les sept derniers jours, avec cache borné et observation locale quand la notch est fermée. La désactivation arrête FSEvents, les tâches de publication et l’anti-veille liée aux agents. Aucun polling des conversations ni accès réseau pour ce suivi. Les métadonnées de sessions Codex réelles ont été projetées et une tâche réellement en cours a été observée dans l’interface installée. Les formats locaux de Codex peuvent changer ; une source inconnue n’est pas inventée.

Dans Agents, **Codex ne demande plus de copier notify** : lancer une tâche suffit. Réglages → Intégrations → Vérifier indique l’état de la source locale. notify reste une option avancée pour les CLIs qui l’appellent. Les connexions Claude Code et Cursor conservent leurs hooks explicites ; leurs sessions réelles n’ont pas été lancées pendant cet essai. Quotas et suivi de tâches sont deux fonctions distinctes.

## Catalogue des fournisseurs

### Connexion pas à pas

- **Suivi des tâches** : Salle IA → Connexion / aide ouvre les paramètres de l’application, rubrique Intégrations. Pour Codex, activer le suivi local, lancer une tâche dans Codex puis revenir dans la Salle IA. Aucun `notify` à copier. Pour Claude Code ou Cursor, utiliser « Connecter », redémarrer la session de l’agent puis lancer une tâche. Une installation des hooks ne prouve pas encore la réception d’un événement.
- **Quotas des comptes** : Quotas → Connexion. Choisir le fournisseur puis « Vérifier l’accès » pour tester la session déjà existante. Si l’accès n’est pas confirmé, suivre l’étape 2 propre au fournisseur. Pour Codex, le bouton officiel lance `codex login` dans Terminal, puis l’utilisateur termine l’authentification dans le navigateur et revient vérifier dans Notch.
- Une confirmation verte indique la réception réelle des quotas. Les données vérifiées sont transférées au panneau Quotas sans seconde requête identique. Les erreurs de délai, de session et de moteur ont des indications distinctes. Le choix de source reste disponible dans Avancé.

La Salle IA présente des cartes avec identité colorée, projet, statut textuel, symbole et heure du dernier événement. Les compteurs sont calculés sur les événements visibles, avec les mêmes règles d’expiration que les cartes ; ils ne représentent pas des pourcentages de progression. Le format par défaut est porté à 640 × 280 points, ou 640 × 300 avec poignée, toujours borné par l’écran.

Le catalogue provient réellement de `CodexBarCLI config providers --json` et contient **74 fournisseurs** dans la version embarquée. Une copie de ce catalogue accompagne le paquet pour le mode indisponible. Recherche, ajout/masquage et configuration sont accessibles depuis Quotas → Fournisseurs et dans les réglages. Chaque fournisseur indique son type d’accès : compte via CLI, session locale, compte web, clé/token ou configuration avancée. L’ajout ne signifie pas authentification réussie.

Les parcours s’appuient sur les contrats du moteur 0.61.0 :

- https://github.com/steipete/CodexBar/blob/v0.61.0/docs/providers.md
- https://github.com/steipete/CodexBar/blob/v0.61.0/docs/cli.md

Les alias CLI sont normalisés (Azure OpenAI, Groq, Alibaba, etc.). Le choix de source est conservé par fournisseur ; une source non prise en charge est refusée par le moteur. La clé n’est proposée que pour les méthodes connues ; elle est transmise par entrée standard dans un fichier temporaire privé, jamais dans les arguments du processus. Les champs complémentaires et les flux non exposés par le CLI renvoient au guide officiel, sans faux bouton OAuth générique. Les coûts sont interrogés uniquement pour les fournisseurs qui les documentent. Azure OpenAI et Doubao ne font aucun relevé automatique ; leur vérification potentiellement facturée exige une action explicite.

Catalogue et recherche Gemini vérifiés dans l’interface. Quotas Codex réels vérifiés. Les autres comptes n’ont pas été authentifiés ou facturés : leur accès dépend des identifiants et permissions du fournisseur.

## Poignée conforme aux références de Simon

Petite capsule horizontale grise en bas, cohérente avec les photos HEIC fournies. Clic pour basculer ; glisser sur la poignée vers le bas pour agrandir, vers le haut pour réduire. Le geste reste local à la poignée et ne réintroduit pas la fermeture pendant le défilement du contenu. Labels et actions d’accessibilité, état compact/grand, adaptation Réduire les animations.

Présente uniquement dans **Téléprompteur / transcription**, **Quotas IA**, **Rappels**, **Salle IA / Agents** et **Caméra**, conformément aux dernières corrections de Simon. L’Anti-veille reste compacte sans poignée. Le choix grand/compact est mémorisé séparément pour chaque panneau pendant la session. Les autres onglets restent compacts et ne montrent pas de poignée. Le texte du téléprompteur, les listes et les panneaux utilisent la hauteur disponible. La fenêtre AppKit est redimensionnée en restant centrée en haut de son écran ; géométrie bornée par sa taille.

Essais UI : agrandissement Quotas et Rappels, puis Accueil sans poignée. Après la dernière correction de périmètre, la Salle IA de l’application installée passe effectivement de « Format compact » à « Grand format », puis revient au format compact ; l’Anti-veille ne présente plus de poignée. Ses durées Illimitée et Personnalisée sont présentes. Le téléprompteur a été compilé/testé avec sa nouvelle hauteur mais le microphone et une lecture matérielle n’ont pas été activés pour ce contrôle de mise en page. Les gestes de défilement UI restent fonctionnels ; le geste physique de traction de la poignée reste à essayer au trackpad.

## Retour caméra et accès aux paramètres

Connexion / aide de la Salle IA ouvre directement Réglages → Intégrations. Le guide modal propre à Agents a été retiré.

Le retour caméra utilise la poignée commune pour passer du format compact au grand format. Le menu Source propose Automatique et les caméras déclarées par AVFoundation (intégrée, externe, Continuité ou Desk View lorsqu’elles sont disponibles). Le choix est enregistré sous `camera.selectedDeviceID`. Si la caméra mémorisée manque, le menu le signale et la capture peut utiliser une source disponible. Le nom de la source réellement active est affiché après démarrage.

Les opérations de capture restent sur la file série existante ; un numéro de génération invalide les démarrages périmés après un changement de source ou un arrêt. La demande d’autorisation qui aboutit après disparition du panneau ne relance pas la capture. La capture doit s’arrêter au changement d’onglet et à la fermeture de la notch.

## Connexions corrigées sur le moteur réel

OpenCode Desktop 2.4.1 utilise son serveur 2, distinct du CLI 1.18.25 du Terminal. Le connecteur détecte la version Desktop, fournit une définition par défaut avec setup pour l’API 2 et écoute les événements data/location. Un connecteur Notch déjà installé est migré avec sauvegarde. Son chargement confirmé s’affiche dans la Salle IA ; cela ne représente pas une tâche active. Un ancien CLI 1.x partageant cette même configuration ne doit pas être considéré compatible avec un connecteur 2 sélectionné pour Desktop.

Le compteur global précise le nom du fournisseur quand il n’y en a qu’un en cours. Les conversations Codex reprises dans un second fichier de journal sont fusionnées selon la date de l’événement, pour empêcher une ancienne fin de tour de masquer le travail actuel. La session OpenCode de vérification locale a été archivée et son événement de test supprimé. Voir VALIDATION.md pour les preuves et limites.

Contrats publics OpenCode utilisés : https://opencode.ai/docs/build/plugins/server et https://opencode.ai/docs/openapi.json.
