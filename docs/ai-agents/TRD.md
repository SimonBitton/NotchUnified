# TRD — module local macOS 15

## Architecture effective

- `IntegratedModules/Agents/AgentEvent.swift` : statut historique compatible JSON, enum AgentState à 11 états, métadonnées optionnelles validées.
- `AgentSession.swift` : agrégateur par provider:id, ordre chronologique, événements dédupliqués, bornes 128 sessions/64 événements, expiration active à 10 min, rétention mémoire 24 h.
- `AgentLocalSocket.swift` : protocole JSON versionné sur socket Unix ; validation UID bilatérale, répertoire 0700, socket 0600, 32 Ko par message, 16 connexions, réception bornée et arrêt explicite.
- `AgentHookProjection.swift` : normalisation des six agents, extraction de métadonnées sans conversation, réponse PermissionRequest Claude seulement.
- `AIAgentsCore.swift` : coordinateur MainActor, abonnement Combine au snapshot livré par AgentMonitor, réception IPC, historique opt-in et notifications locales passives.
- `AIAgentsProviders.swift` : adaptateurs natifs et capacités documentées ; détection sans sous-processus de shell.
- `AIAgentsSecurity.swift` : file des demandes vivantes, callback consommé une seule fois, expiration 110 s, réponses jamais persistées.
- `AIAgentsTransport.swift` : plans de configuration purs, vérification du fichier avant écriture, sauvegarde obligatoire et merge conservateur des hooks.
- `AgentRepository.swift` : lecture Git à la demande via arguments Process, sans shell, external diff, textconv, fsmonitor ou hooks de dépôt ; sortie/processus bornés par IntegrationProcess.
- `AIAgentsViews.swift`/`AIAgentsSettings.swift` et AgentModuleView : interface native intégrée.

## Cycle de vie

Démarrage explicite depuis AppDelegate ; arrêt du centre dans UnifiedModuleHost. Une désactivation ferme le listener et les clients, annule l'abonnement, les sauvegardes différées et les demandes. Désactiver un fournisseur filtre ses événements et libère ses demandes. Les délais de péremption sont ponctuels, calculés sur la prochaine échéance ; aucun polling supplémentaire permanent à vide. Le collecteur Codex existant conserve sa réconciliation de 15 s pour les reprises de conversations. Les tâches d'interface d'AgentModuleView cessent à la disparition de la vue ; les hooks restent reçus en arrière-plan pour l'indicateur fermé.

## Modèle de menace

Authentification au niveau du compte macOS, pas une isolation entre processus du même utilisateur. Un compte compromis peut falsifier ses propres événements. Les fichiers legacy sont des observations sans pouvoir d'approbation. Aucun secret créé, donc pas de nouvelle entrée Keychain. Les commandes et questions transitent en mémoire uniquement, sont affichées exactement et ne sont jamais exécutées par la Notch.

Réception maximale 32 Ko, helper stdin 256 Ko, fallback metadata 16 Ko ; validation des versions, tailles, dates et fournisseurs. Timeout lecture initiale 2 s, attente interactive 115 s côté transport et 110 s côté UI. Les réponses manquantes retournent à l'agent natif sans accord.

## Compatibilité et dette conservée

Cible macOS 15 ; Foundation/Darwin/Combine/SwiftUI/AppKit/UserNotifications, aucune dépendance nouvelle. Les avertissements Swift 6 des composants XPC existants ne sont pas corrigés dans ce module. Le suivi legacy est préservé et peut continuer indépendamment quand le centre est désactivé. Les branches lecture seule et contrôle sont séparées.
