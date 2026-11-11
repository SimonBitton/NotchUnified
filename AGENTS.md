# Consignes de travail

- `boringNotch/` contient l’application SwiftUI. Les modules intégrés se trouvent dans `boringNotch/IntegratedModules/`.
- `Modules/Teleprompter/` et `Modules/WhatCable/` sont des packages Swift locaux. Conserve leurs licences et notices lors des modifications.
- `BrowserBridge/` contient l’extension Chrome. `Tools/AI/` contient le bridge natif empaqueté avec l’application.
- Préserve les réglages des installations existantes et la compatibilité avec la cible macOS 15. Vérifie les disponibilités des API ajoutées.
- Pour une fonction utilisant la caméra, le micro ou un relevé périodique, vérifie aussi l’arrêt de la session au changement d’onglet et à la fermeture de la notch.
- Lance `./scripts/test-local.sh` pour les vérifications Swift. Si tu touches au projet Xcode, aux ressources ou à l’empaquetage, lance aussi `./scripts/build-local.sh`.
- Documente les vérifications matérielles effectuées et les points qui restent à vérifier. La suite WhatCable exécutée par le script est décrite dans [VALIDATION.md](VALIDATION.md).
- Garde les sorties de build, les réglages Xcode personnels, les certificats et les secrets hors de Git. Les scripts GitHub d’origine dans `docs/upstream/github/` sont archivés pour référence.
