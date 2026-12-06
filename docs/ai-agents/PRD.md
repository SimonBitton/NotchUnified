# PRD — AI Agents natif

## Objectif

Surveiller plusieurs sessions d'agents dans la Notch existante et intervenir depuis une interface SwiftUI compacte. Traitement local uniquement, aucune mascotte, WebView ou infrastructure distante ajoutée.

## Comportements livrés

Onglet AI Agents conservant les catégories En cours/À vérifier/Terminés et l'accusé de consultation Codex. Résumé compact fermé ; permissions Claude prioritaires ; détails des sessions, événements bornés, métadonnées fournies et lecture Git manuelle. Réglages d'activation, fournisseurs, notifications passives, historique opt-in, aperçu des hooks et restauration.

Le monitoring Codex existant reste la source de vérité pour ses conversations et leur ouverture. Les quotas restent dans CodexBar ; la dictée dans Handy ; Insomnia, Lumio et les utilitaires gardent leurs propres services.

## Limites de produit explicites

Un agent détecté n'est pas nécessairement connecté. Une connexion n'est confirmée que par un événement récent. Les champs absents portent « Non fourni », sans zéro inventé. La durée est une durée observée, pas nécessairement la durée totale de la session.

Permissions interactives : Claude Code PermissionRequest uniquement. Les questions Claude à choix sont validées contre les options reçues ; les questions libres/autres agents s'ouvrent dans la source. Une panne, fermeture, annulation ou expiration ne peut produire une autorisation. Chaque action nécessite un clic, sans « toujours autoriser ».

Aucune configuration d'agent réelle n'est modifiée par le démarrage du centre. Le consentement s'applique à un aperçu exact du fichier, vérifié à nouveau au moment d'écrire. Les intégrations héritées ont des réglages indépendants explicités dans l'interface.

## Critères de validation

Consulter `VALIDATION.md` pour les vérifications réellement exécutées et les limites matérielles. Les objectifs CPU/RAM/latence de la demande ne deviennent des garanties qu'après mesures dans l'application complète.
