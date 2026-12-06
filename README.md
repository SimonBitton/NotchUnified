# Notch Unified

Application macOS qui rassemble fichiers, périphériques, musique et outils du quotidien dans la notch.

macOS 15 minimum · distribution Apple Silicon · Swift / SwiftUI · GPL-3.0

## Installer

Télécharge **Notch-2.8.1-arm64.zip** depuis les [livraisons GitHub](https://github.com/SimonBitton/NotchUnified/releases/latest), décompresse-le et déplace **Notch.app** dans **Applications**. Ferme l’ancienne instance avant d’ouvrir la nouvelle. Survole la notch et accorde les permissions nécessaires aux fonctions activées.

La livraison du 6 décembre 2026 garde la version interne 2.8.1 et utilise un tag GitHub daté pour la distinguer des anciennes archives. Le paquet est signé avec un certificat Apple Development, vérifié localement et sans notarisation Apple Developer ID. macOS peut demander une confirmation dans Réglages système → Confidentialité et sécurité.

## Modules

| Module | Fonctions |
| --- | --- |
| Musique et Calendrier | Lecture multimédia, pochette, événements et sources macOS. |
| Fichiers | Glisser-déposer, sélection multiple, Quick Look, partage, AirDrop, copie et déplacement. |
| Outils OpenShelf | Conversions adaptées au fichier, retouche et compression d’images, annotations, masquage, OCR, QR codes, outils PDF et montage audio/vidéo. |
| Périphériques | Entrées/sorties audio par défaut, écrans et écran principal, caméra Notch, volumes externes et diagnostic USB-C/Thunderbolt. |
| Téléprompteur | Bibliothèque, scripts, défilement et suivi vocal local lorsque pris en charge. |
| Anti-veille | Sessions à durée choisie, écran éveillé facultatif, règles d’alimentation et helper pour le mode capot fermé. |
| Rappels et Système | Tâches Apple, CPU/GPU, mémoire, disques, réseau, batterie et capteurs disponibles. |
| Salle IA et Quotas | Suivi d’agents locaux, demandes d’attention, réponses et quotas selon les fournisseurs connectés. |
| Dictée | Moteur Handy embarqué, modèles locaux et insertion de texte. |
| Temps | Minuterie, chronomètre et réveil pendant que Notch reste lancée. |
| Presse-papiers et Gadgets | Historique, favoris, mémo, horloges, respiration, compteur, dés et tirage au sort. |
| Barre des menus | Accès rapides et rangement des icônes avec les permissions adaptées. |

## Centre périphérique

- **Audio** choisit l’entrée ou la sortie par défaut du système.
- **Vidéo** affiche les écrans et leurs modes. En bureau étendu, un bouton choisit l’écran principal. La disposition et la recopie s’ouvrent dans Réglages système. Le choix de caméra concerne l’aperçu de Notch.
- **Stockage** affiche les SSD, clés USB et cartes montés, leur espace libre, un accès Finder, la copie vers leur racine et l’éjection. Les conflits de nom sont signalés. Attends la confirmation d’éjection avant de débrancher le support.
- **Ports et câbles** conserve WhatCable et ses exports texte/JSON. Les données dépendent de ce que macOS et le matériel exposent.

## OpenShelf intégré

Les moteurs de conversion, les éditeurs et les palettes viennent d’[OpenShelf](https://github.com/Manan-Santoki/OpenShelf), sous licence MIT, à la révision d3a9318401ad211732ef78bc60c2c02173f7279a.

Dépose des fichiers dans **Fichiers**, sélectionne-les et utilise **Convertir**, **Modifier** ou **Partager et déplacer**. Les résultats rejoignent l’étagère. Pendant un glissement, **⇧** ouvre les conversions, **⇧⌥** les outils et **⌃** les actions. Le menu **⋯** permet de désactiver les palettes ou d’importer les références d’un fichier shelves.json d’OpenShelf. Quand OpenShelf tourne, ses palettes ont la priorité. Les étagères flottantes et leur disposition restent propres à OpenShelf.

Certains formats avancés utilisent ffmpeg, LibreOffice, Pandoc, Calibre ou whisper.cpp selon les outils locaux détectés. Tous les formats et éditeurs n’ont pas été exercés individuellement dans cette intégration.

## Salle IA

Les sections sont **En cours**, **À vérifier** et **Terminés**. Une réponse consultée est retirée de Terminés. Une réponse non consultée disparaît de cette liste et du compteur 24 heures après sa fin. Les connexions se configurent dans les réglages. Le suivi repose sur les événements locaux réellement fournis par chaque agent. Les demandes d’autorisation restent traitées dans l’application source.

## Permissions et limites

Caméra, microphone, Calendrier et Rappels demandent les permissions correspondant à leurs fonctions. Certaines fonctions de barre des menus utilisent l’accessibilité et la capture d’écran. Les conversions avec Pages, Numbers et Keynote peuvent demander une autorisation d’automatisation.

Les relevés des panneaux Système et Câbles et l’aperçu caméra s’arrêtent quand leur vue disparaît. Les copies, conversions, sessions anti-veille et minuteries volontaires peuvent continuer après fermeture du panneau. Le mode capot fermé demande une autorisation macOS dédiée. Le réveil exige que Notch reste lancée et ne réveille pas un Mac endormi. Certains comportements de masquage de barre des menus utilisent des API privées expérimentales détaillées dans le guide.

## Compiler

Xcode, ses outils en ligne de commande et une identité locale de signature sont nécessaires. La cible minimale reste macOS 15. La livraison actuelle a été compilée avec Xcode 27.2 sur macOS 27.2.1.

```bash
git clone https://github.com/SimonBitton/NotchUnified.git
cd NotchUnified
./scripts/test-local.sh
./scripts/build-local.sh
```

Le build produit dist/Notch.app et son ZIP. Les dépendances Swift et les moteurs CLI sont téléchargés au premier build. Les scripts de téléchargement vérifient les versions et empreintes prévues. Le script de signature choisit un certificat Apple Development existant ou l’identité définie par NOTCH_SIGN_IDENTITY. Certificats et réglages locaux restent stockés hors du dépôt.

Pour travailler dans Xcode, ouvre boringNotch.xcodeproj et sélectionne le schéma boringNotch. Les packages locaux se trouvent dans Modules/Teleprompter et Modules/WhatCable.

## Vérifications

Le script test-local.sh a réussi, avec 225 tests Téléprompteur, 408 tests WhatCable ciblés et les contrôles natifs. Un scénario sur le socket par défaut a été ignoré parce qu’une instance occupait ce socket. Build Release arm64, signature profonde et intégrité du ZIP vérifiés.

Les essais temporaires ont validé QR code, PNG vers JPEG sans écrasement, assemblage PDF, ZIP/extraction et import OpenShelf dédupliqué. Le retrait de Sessions et l’expiration à 24 heures ont été testés. Deux sorties audio, trois entrées et un écran ont été lus sur le Mac de validation.

Les changements de route audio et d’écran principal, les copies/éjections sur SSD physique, AirDrop et les palettes pendant un vrai glissement restent à essayer. Aucun volume physique externe n’était monté pendant la validation.

## Documentation et licences

- [Guide détaillé](README-NOTCH-UNIFIED.md)
- [Rapport de validation](VALIDATION.md)
- [Architecture et licences](ARCHITECTURE-ET-LICENCES.md)
- [Contribuer](CONTRIBUTING.md) et [consignes de travail](AGENTS.md)
- [Sécurité](SECURITY.md)
- [Notes de livraison](RELEASE-2026-12-06.md)

Notch Unified adapte [Boring Notch](https://github.com/TheBoredTeam/boring.notch) sous [GPL-3.0](LICENSE). Les composants intégrés conservent leurs licences dans [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES), les modules et les ressources du bundle. Les notices MIT d’OpenShelf, Handy et des moteurs intégrés sont conservées.
