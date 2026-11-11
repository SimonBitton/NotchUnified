# Notch 2.8.0 — Autonomie et recharge

30 octobre 2026. Mise à jour locale pour Mac Apple Silicon.

La batterie de l’en-tête affiche l’autonomie restante sur batterie et le temps estimé avant 100 % pendant la recharge, en heures et minutes. Cliquer sur la batterie ouvre les détails. Le panneau Système → Batterie présente également la durée estimée.

Les estimations viennent des API de batterie macOS. Elles sont rafraîchies lors des changements d’alimentation, au réveil et chaque minute. Les états « Estimation en cours », « Recharge en pause », « Batterie chargée » et « Indisponible » évitent de présenter une valeur absente comme une durée nulle. Aucun réglage de charge n’est modifié. Une recharge suspendue par macOS n’a pas de délai prévisible avant 100 %.

## Validation de cette version

- Application complète compilée pour arm64, minimum macOS 15, avec le SDK macOS 27.2 et Swift 6.4.2. Les 134 fichiers Swift de l’application ont été recompilés ; les 19 modules de dépendances Swift ont été reconstruits pour le SDK installé. Les frameworks et ressources de la version installée ont été conservés. La résolution de paquets Xcode dans l’environnement restreint échouant à lancer son sous-processus de sandbox, les compilations ont été réalisées directement avec le compilateur Xcode et les macros officielles Apple chargées dans ce processus. Aucun réglage de sécurité du Mac n’a été changé.
- 21 contrôles automatisés réussis : heures/minutes, recharge, batterie pleine, charge suspendue, données manquantes, valeurs sentinelles, conversion secondes/minutes et valeurs non finies.
- Lecture réelle de la batterie interne vérifiée sur ce Mac.
- Version 2.8.0 (280) installée dans Applications et relancée. L’affichage de l’autonomie dans l’en-tête, son menu et Système → Batterie a été observé dans l’application installée.
- L’app du paquet temporaire et celle réextraite de l’archive sont signées ad hoc et vérifiées. L’app installée est lançable ; Finder a ajouté des métadonnées de fournisseur de fichiers lors de la copie depuis Documents, qui empêchent la vérification stricte des attributs de ressources sur cette copie. L’archive livrée conserve la copie propre.
- Les transitions physiques de branchement/débranchement et une recharge réelle n’ont pas été exercées. Les états de recharge sont validés par les contrôles automatisés, sans prétendre à un test matériel.

## Sources et compilation

Sources de l’application dans `boringNotch/` et modules Swift dans `Modules/`. Le projet Xcode et scripts/build-local.sh constituent le parcours habituel de compilation dans un environnement Xcode initialisé. scripts/test-local.sh inclut les nouveaux contrôles de batterie. Les autres suites et les fonctions des modules existants n’ont pas été rejouées intégralement pour cette modification.

Application personnelle, signature gratuite ad hoc, sans notarisation Apple. Les licences et notices existantes sont conservées.
