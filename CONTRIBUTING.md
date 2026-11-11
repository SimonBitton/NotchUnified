# Contribuer à Notch Unified

## Préparer un changement

1. Installe Xcode 26 ou ultérieur et vérifie l’environnement avec `xcodebuild -version`.
2. Crée une branche depuis `main` et limite la modification au comportement concerné.
3. Suis les [consignes du projet](AGENTS.md) et adapte le [guide d’utilisation](README-NOTCH-UNIFIED.md) si le comportement visible change.

## Vérifier et proposer le changement

Exécute `./scripts/test-local.sh`. Pour une modification de l’application, compile avec `./scripts/build-local.sh`, puis vérifie le parcours concerné dans la notch. Indique la version de macOS, le matériel si pertinent et les résultats observés dans la pull request. Une capture recadrée est utile pour les changements visuels.

Pour signaler un bug, joins les étapes de reproduction, le résultat attendu, le résultat obtenu et les versions de macOS et de Notch Unified. Retire les données personnelles des captures et journaux. Pour un problème sensible, suis la [procédure de signalement privé](SECURITY.md).
