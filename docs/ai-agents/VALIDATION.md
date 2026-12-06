# Validation AI Agents — 5 décembre 2026

## Périmètre

Modifications locales dans le worktree existant, qui contenait déjà beaucoup de changements et six fichiers AIAgents incomplets. Aucun commit, push, remplacement de /Applications/Notch.app ni installation de hook réel effectués. Les configurations Claude/Codex/Cursor/OpenCode/Gemini/Copilot existantes sont conservées.

## Vérifications automatiques

- `./scripts/test-local.sh` : suite complète réussie, code de sortie 0 : 225 tests Téléprompteur et 408 tests WhatCable, puis toutes les vérifications Swift/natives, plugins OpenCode et centre AI Agents.
- Tests du centre : parsing, états typés, métadonnées sans prompts/commandes persistées, sessions multiples y compris d'un même fournisseur, ordre des événements, déduplication, bornes mémoire et historique disque, redémarrage du registre, décisions consommées une seule fois, questions/options invalides, demandes simultanées, expiration, arrêt sans accord, messages malformés/fournisseurs inconnus, sauvegarde et préservation de hooks, refus de plan périmé, refus des symlinks.
- Socket Unix réel : vingt allers-retours par passage, rejet d'entrée invalide, arrêt/redémarrage, client retardant sa première trame et perte d'un client en attente. Dix passages ciblés consécutifs (200 allers-retours) ont aussi réussi après correction de la course sur O_NONBLOCK hérité par les sockets acceptés. Identité Unix vérifiée par le code ; aucun test sous un autre compte macOS n'a été exécuté.
- Helper compilé réel : entrée stdin → socket → refus au format Claude natif. Fixture uniquement ; aucune commande shell demandée par un agent n'est exécutée. Le helper Gemini renvoie aussi l'accusé JSON neutre requis, sans opinion sur ses permissions.
- `./scripts/build-local.sh` : build Release arm64 et empaquetage réussis, code de sortie 0. Bundle dist/Notch.app et archive dist/Notch-2.8.1-arm64.zip ; codesign --verify --deep --strict valide, LSMinimumSystemVersion=15.0. Aucun avertissement attribué aux nouveaux fichiers AI Agents ; avertissements XPC Swift 6 hérités toujours présents.

## Lecture réelle de Codex

Contrôle supplémentaire en lecture seule avec le lecteur de production, sur au plus huit fichiers de session récents des deux derniers jours (deux disponibles au moment du contrôle). Aucun texte de conversation affiché ou conservé par le contrôle.

```text
READ ONLY: 2 recent real Codex logs read, 2 session projections, 2 live.
Available metadata: cwd=2, model=2, tokens=2. No conversation text printed or persisted.
```

Cette lecture vérifie la projection actuelle des journaux ; elle ne valide pas le rendu à l’écran ni une réponse interactive à Codex.

Le dernier passage global a ignoré son sous-test du socket par défaut, temporairement occupé par le contrôle du helper empaqueté lancé en parallèle. Le contrôle a ensuite été rejoué seul sur `dist/Notch.app/Contents/Helpers/NotchAgentBridge` : refus Claude, accusé neutre Gemini, trame retardée et toutes les vérifications ciblées réussis. Les autres suites du script global ont toutes réussi. Le test ciblé n'émet plus l'avertissement de `Thread.sleep` en contexte asynchrone.

## Mesures isolées

Le benchmark `Tests/AIAgentsPerformance.swift` mesure le même processus avant et après démarrage du transport et remplissage du registre avec 128 sessions de test. Échantillons de cinq secondes, getrusage pour le CPU, mach_task_basic_info pour la mémoire résidente. Les variations d'allocateur et la brièveté de l'échantillon limitent la précision. Il n'inclut ni les intégrations existantes, ni la composition SwiftUI, ni le collecteur Codex réel.

Résultats finaux : CPU baseline 0,00924 %, moteur au repos 0,00501 % ; RSS 6 062 080 → 7 127 040 octets (+1 064 960 octets, environ 1,02 Mio). IPC de test : moyenne 0,155 ms, maximum 0,198 ms (dernier contrôle du helper empaqueté) pour 20 allers-retours, sans rendu UI. Ces résultats ne prouvent pas les objectifs de l'application complète (<0,5 % CPU, +30 Mo, <200 ms à l'écran).

## Matériel et vérifications manuelles

La suite système lit réellement CPU/RAM/disques/réseau/capteurs via les vérifications existantes. Les suites WhatCable filtrées peuvent observer le matériel raccordé. Les tests de permissions et de configurations utilisent des données isolées ; les tests Insomnia et PowerGuard utilisent un faux système, sans modification réelle des réglages de veille.

Aucune caméra ni aucun microphone démarré ; aucun test de capot, d'écran externe ou de câble débranché pendant ce travail. Le module n'ajoute pas d'accès caméra/micro. Le transport surveille les événements en arrière-plan quand la notch est fermée ; les animations/vues détaillées n'ont pas de rendu permanent et leurs vues quittent le cycle SwiftUI à la fermeture.

Restent à vérifier : premier tour réel de chaque CLI après validation explicite des hooks, accord/refus et question Claude dans la notch, expiration sur le CLI réel, version macOS 15 sur machine réelle, UI multi-écrans/VoiceOver/Reduce Motion, bannières sous Focus, mesure Instruments avant/après de l'application complète, latence jusqu'au rendu écran, énergie et fuites sur une longue durée. Aucun de ces points n'est déclaré validé par la compilation.

## Incident de build résolu

Le cache Xcode réutilisé ne contenait plus les xcframeworks Lottie/Sparkle. Restauration depuis leurs archives locales avec ditto pour préserver les liens symboliques. Le disque a ensuite manqué d'espace pendant un premier passage de tests ; deux anciens caches de build temporaires de ce projet, non utilisés, ont été supprimés. Les sources, préférences et autres projets n'ont pas été effacés.

## Installation demandée par Simon — 5 décembre 2026

À la demande explicite « Supprime l’ancienne version et met la nouvelle », l'application installée a été quittée proprement. La nouvelle copie a été vérifiée avant remplacement ; l'ancienne a été déplacée dans la Corbeille et le nouveau bundle installé dans `/Applications/Notch.app`, puis relancé.

La signature conserve la même designated requirement. `codesign --verify --deep --strict` réussit ; le SHA-256 de l'exécutable installé correspond exactement à celui de dist. Processus observé actif depuis `/Applications/Notch.app/Contents/MacOS/Notch Unified` après relance. Les 70 clés de préférences préexistantes sont inchangées ; les empreintes des configurations des six agents sont inchangées. Le réglage préexistant `aiAgents.enabled=false` a été préservé : le socket du centre n'est donc pas démarré tant que l'utilisateur n'active pas le module dans les réglages. Aucune installation automatique de hook effectuée.
