<p align="center">
  <img src="boringNotch/Assets.xcassets/AppIcon.appiconset/notch-stage-icon2%2013.png" width="112" alt="Icône de Notch Unified">
</p>

<h1 align="center">Notch Unified</h1>

<p align="center"><strong>Les outils du quotidien, à portée de notch.</strong></p>

<p align="center">
  macOS 15+ · Apple Silicon · Swift / SwiftUI · GPL-3.0
</p>

## Une notch, huit onglets

Survole la notch de ton Mac pour ouvrir le panneau. Les commandes principales sont accessibles depuis la barre d’onglets, et l’aperçu caméra dispose de son propre bouton.

| Onglet | À quoi il sert |
| --- | --- |
| **Accueil** | Contrôler la lecture multimédia et consulter la batterie, son autonomie ou le temps de recharge estimé. |
| **Fichiers** | Déposer des fichiers dans le Shelf et les partager via AirDrop ou le menu de partage. |
| **Téléprompteur** | Importer un script, régler le défilement ou suivre les mots prononcés avec la reconnaissance vocale locale. |
| **Anti-veille** | Garder le Mac éveillé le temps d’une session, avec des règles de déclenchement et de batterie. |
| **Câbles** | Lire les informations USB-C et Thunderbolt disponibles sur le Mac et exporter un rapport. |
| **Rappels** | Consulter les listes Apple et marquer les tâches comme terminées. |
| **Système** | Suivre CPU, GPU, mémoire, volumes, réseau, batterie et capteurs disponibles. |
| **IA** | Recevoir des alertes locales des outils compatibles via le bridge ou l’extension Chrome. |

## Installer sur Mac

1. Télécharge l’archive Apple Silicon depuis les [versions GitHub](https://github.com/SimonBitton/NotchUnified/releases).
2. Décompresse-la, déplace **Notch.app** dans **Applications**, puis ouvre-la.
3. Accorde les autorisations macOS requises par les fonctions que tu actives. L’application est signée ad hoc. macOS peut demander de confirmer son ouverture dans **Réglages Système → Confidentialité et sécurité**.

## Compiler depuis les sources

Utilise un Mac équipé de Xcode 26 ou ultérieur, avec Python 3 pour l’empaquetage. La première compilation télécharge les dépendances Swift.

```bash
git clone https://github.com/SimonBitton/NotchUnified.git
cd NotchUnified
./scripts/build-local.sh
./scripts/test-local.sh
```

Le script de build produit l’app et son ZIP dans `dist/`. Tu peux aussi ouvrir `boringNotch.xcodeproj` et sélectionner le schéma `boringNotch` pour travailler dans Xcode.

## Documentation

| Document | Contenu |
| --- | --- |
| [Guide d’utilisation](README-NOTCH-UNIFIED.md) | Modules, réglages et limites matérielles. |
| [Alertes IA](README-IA.md) | Installation du bridge et de l’extension. |
| [Contribuer](CONTRIBUTING.md) · [Consignes agents](AGENTS.md) | Structure du projet, conventions et vérifications. |
| [Validation](VALIDATION.md) · [Notes de version 2.8.0](RELEASE-2.8.0.md) | Couverture des tests et historique de la version. |
| [Architecture et licences](ARCHITECTURE-ET-LICENCES.md) · [Sécurité](SECURITY.md) | Origine des composants, notices et signalement privé. |

Notch Unified est une adaptation de [Boring Notch](https://github.com/TheBoredTeam/boring.notch). Le projet conserve la [GPL-3.0](LICENSE) et les [notices des dépendances](THIRD_PARTY_LICENSES).
