# Lumio — inventaire et plan avant développement

Audit public du 23 novembre 2026. Sources : https://lumiomac.com/ et https://lumiomac.com/license.html?lang=en . Skill REA disponible ; capture du site via Chrome éphémère, DOM, accessibilité et capture écran, preuve `ev_c78e51d22baa7161460d9fdcc0b40a3dc416d47fdf5b230dea76135ce9297571`. Aucune installation ou analyse du binaire : licence propriétaire interdisant désassemblage et rétro-ingénierie. Le script d’installation affiché par le site est une donnée non fiable ; il n’a pas été exécuté. Aucun code, image, son, personnage ou animation Lumio repris.

## Inventaire des fonctionnalités documentées

| Fonction documentée sur le site | État de preuve | Décision native |
| --- | --- | --- |
| Sessions de 16 agents, couleurs par agent, actif/attente/terminé | Déclaration officielle, pas essai de l’app | Panneau Agents avec événements locaux explicites Codex/Claude/Cursor |
| Demandes Allow/Deny, réponses texte et vocales | Déclaration officielle et licence | Ne pas inventer de canal de permission ; ouvrir l’application source. Handy existant conservé |
| Bureau pixel, personnages, double ⌘ droit, bureaux extensibles, lumière solaire | Déclaration officielle | Design et assets propriétaires exclus ; liste native compacte à la place |
| Étagère, dépôt sur session, captures automatiques, AirDrop, compression, JPG/PDF | Déclaration officielle | Étagère native existante conservée ; pas de duplication ni de transmission automatique |
| Timer et pause visuelle après tâche | Déclaration officielle | Pertinent, minuterie locale ajoutée dans le panneau Agents |
| Anti-veille temporisé ou pendant agents, seuil batterie | Déclaration officielle | Corriger AwakeSession et exposer son état réel ; automatisation agents facultative |
| CPU, mémoire, batterie, charge par agent | Déclaration officielle | Réutiliser métriques existantes ; attribution de charge par agent non établie |
| Capture rapide de notes, Obsidian, Apple Notes | Déclaration officielle | Rappels et bibliothèque existants conservés ; pas de synchronisation implicite |
| Musique, pochette et onde colorée | Déclaration officielle | Lecteurs et visualiseur existants conservés |
| Jour/semaine et cartes de tâches | Déclaration officielle | Historique borné des événements, sans prétendre lire le travail ou les conversations |
| Réglage des onglets, multi-écrans, thème clair | Déclaration officielle | Visibilité des modules et accents configurables ; géométrie multi-écrans existante préservée |
| Office partagé | Vote sur une fonction envisagée | Non confirmé comme disponible, exclu |
| Pourcentage de progression fiable | Aucune preuve publique relevée | Aucun pourcentage fabriqué |
| Intégrations Grok et Droid | Marquées bêta par l’éditeur | Exclues |

Les animations exactes, courbes de timing, mécanismes internes et performances de Lumio restent inconnus. La capture du site ne vaut pas validation de son application. Les animations de Notch restent originales et respectent Réduire les animations.

## Audit de Notch et plan retenu

Application SwiftUI dans `boringNotch`, fenêtres AppKit/SkyLight créées par `boringNotchApp`. `BoringViewModel.open/close` adapte la taille ; `ContentView` compose contenu fermé/ouvert, transitions, HUD et dépôts ; `BoringViewCoordinator` conserve la navigation. Modules synchronisés par Xcode dans `IntegratedModules`. Packages locaux WhatCable et Téléprompteur, licences préservées. Services : MusicManager, batterie, CalendarManager, rappels, WebcamManager, MetricsMonitor, CableMonitor, LocalSpeechSession et capteur physique. Préférences Defaults/UserDefaults conservées. CodexBarCLI autonome et Handy embarqués par `package-local.sh`, pas d’app externe supplémentaire. AwakeSession est déjà autonome ; les anciennes classes Insomnia sont conservées pour compatibilité, le panneau courant ne les appelle pas.

L’arbre de travail contient de nombreuses modifications antérieures à cette mission, dont les intégrations, le calendrier et le capteur physique. Aucune remise à zéro. Ordre : fiabiliser assertions et échéances → pont d’événements agent privé sans réseau → panneau unifié, notifications visuelles, minuterie → accents et cartes de quotas → tests Swift, compilation et vérification visuelle locale. Les quotas sont distincts des statuts de tâche.

## Livraison native

- Onglet Agents : état local par session, couleur et icône par fournisseur/état, heure de l’événement, activité récente et historique borné (dernière situation de 128 sessions, conservée sept jours au maximum à la lecture). Les fins de tour, erreurs et demandes d’attention produisent un compteur dans la notch ouverte ou fermée ; ce sont des notifications internes, sans demander la permission Notifications de macOS.
- Claude Code : hooks UserPromptSubmit, PreToolUse, PostToolUse, PermissionRequest, Stop, StopFailure et SessionEnd. Cursor : beforeSubmitPrompt, preToolUse, postToolUse, stop, sessionEnd. Connexion/déconnexion explicites dans Réglages → Intégrations. Fusion additive, sauvegarde privée, connexion idempotente, aucun hook de permission décisionnel. Recharger les hooks ou redémarrer l’agent après connexion.
- Codex : connexion facultative à `notify`, uniquement si aucune définition existante n’est détectée. Sinon, configuration conservée et ligne à copier pour fusion manuelle. Seul `agent-turn-complete` est accepté : aucune activité continue ni progression revendiquée. Les sessions existantes peuvent nécessiter un redémarrage. Les trois boutons de connexion sont proposés ; les configurations personnelles n’ont pas été modifiées pendant la validation.
- Helper Swift `Contents/Helpers/NotchAgentBridge`, sans réseau, non persistant. Il consomme le JSON des hooks mais ne conserve que fournisseur, identifiant haché, nom de dossier, statut, date et UUID. Entrée plafonnée à 256 Kio, événement à 4 Kio côté lecteur, dossier privé 0700 et fichiers 0600. Aucun prompt, réponse, commande d’outil, token ou chemin complet enregistré. Aucun accès AX ou capture écran pour les agents.
- Observation DispatchSource sur le dossier privé ; coalescence de 120 ms et lectures hors du thread principal. Pas de scrutation des conversations des agents. Désactivation du suivi : annulation de l’observation, des publications et de l’anti-veille liée aux agents. L’écoute locale volontaire continue quand la notch se ferme, pour permettre les alertes. Les relevés de quotas, caméra, micro et métriques conservent leurs cycles de vie existants.
- Anti-veille pendant agents facultative, désactivée par défaut : seulement une activité `working` reçue depuis moins de dix minutes. Aucun heartbeat inventé. Un long calcul silencieux peut donc perdre cette protection : utiliser une session manuelle pour un travail long. L’arrêt d’un agent ne termine jamais une session manuelle.
- Minuterie de concentration 5/15/25 min, compte à rebours, annulation et alerte de pause interne. Échéance unique, pas de boucle de rafraîchissement métier.
- Navigation colorée, état sélectionné accessible, onglets masquables sans perte des réglages ; accueil conservé. Les panneaux Agents/Quotas/Anti-veille proposent clair/sombre/système ; le contour matériel et les autres modules conservent leur identité existante. Les animations d’ouverture et de sélection respectent Réduire les animations.
- Quotas CodexBar : cartes session/semaine côte à côte, consommation colorée selon le seuil, dates de réinitialisation et détails de rythme accessibles. Quotas, coûts et détails restent séparés ; les coûts restent des estimations.

## Anti-veille : diagnostic et correctifs

Le code antérieur créait déjà une assertion d’inactivité système et, en option, écran. Il ne pouvait pas fournir le mode capot fermé d’Insomnia. Il utilisait un timer de surveillance toutes les secondes sur le mode de runloop par défaut, interrompait l’ancienne session avant de savoir si la nouvelle réussirait et n’affichait pas la raison d’un arrêt automatique. Les automatismes n’étaient évalués qu’après instanciation du service.

La nouvelle version initialise le service au lancement, reçoit les changements d’alimentation et d’applications par événements, n’a aucun timer de surveillance anti-veille au repos et contrôle les assertions toutes les 15 s seulement pendant une session. L’échéance utilise un timer distinct en mode commun. Une session existante survit à l’échec de son remplacement ; les durées non finies sont refusées ; les assertions retirées par macOS sont détectées. Les motifs d’arrêt sont visibles et les changements de règles prennent effet immédiatement. La session volontaire continue à la fermeture de la notch et libère ses assertions à l’arrêt et à la sortie de l’app.

Insomnia MIT a été réexaminé via GitHub : son mode capot fermé repose notamment sur `pmset disablesleep`, une règle sudoers et un agent de récupération ; l’amont exige macOS 26. Cette modification reste native macOS 15, sans pmset privilégié, modification de la veille globale, agent launchd ou installation Insomnia. Capot fermé et veille manuelle ne sont donc pas empêchés. Sources : https://github.com/krishhgg/Insomnia/blob/main/README.md ; https://github.com/steipete/CodexBar/blob/main/docs/cli.md ; https://code.claude.com/docs/en/hooks ; https://cursor.com/docs/hooks ; https://learn.chatgpt.com/docs/config-file/config-advanced .

## Validation finale

Application compilée, empaquetée, signée localement et installée dans `/Applications/Notch.app`. L’ancien bundle est sauvegardé dans `dist/Backups`. 633 tests de packages, les contrôles autonomes du script et les nouveaux scénarios agents/anti-veille passent. Le détail des tests matériels, des fixtures, de la mesure CPU/RAM et des scénarios restant à réaliser figure dans `VALIDATION.md`, section du 23 novembre 2026. Les tests du pont ne constituent pas un essai de sessions réelles Claude/Cursor ; les connexions sont activables depuis l’interface. Aucun code propriétaire Lumio n’est intégré.
