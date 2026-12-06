# IMPLEMENTATION_PLAN — état de livraison

## Réalisé

Audit des sources réelles et historique récent de Coucou/SlimIA, conservation de leurs notices, correction de la première version locale incomplète. Nouveau registre, états typés, normalisation par agent, socket Unix protégé, permissions et questions Claude, fournisseurs indépendants, UI native, réglages fonctionnels, aperçu/backup/restauration de hooks, historique opt-in et lecture Git à la demande.

Le module réutilise AgentMonitor et CodexSessionObserver. Aucune installation d'application externe, moteur JavaScript supplémentaire, réseau cloud ou extension de quotas n'est ajoutée. Le plugin OpenCode est exécuté par OpenCode lui-même.

## Validation

`./scripts/test-local.sh`, tests ciblés du centre, benchmark isolé et `./scripts/build-local.sh`. Résultats et limites dans `VALIDATION.md` ; ne pas assimiler un test de protocole avec fixtures à une session CLI réelle.

## Activation utilisateur restante

Ouvrir les réglages AI Agents, examiner et confirmer les hooks des agents souhaités. Les configurations réelles ne sont pas modifiées pendant l'implémentation. Relancer les CLI pour charger leur nouvelle configuration. Effectuer un premier tour réel et un refus/accord explicite Claude pour valider la version installée de l'agent.

## Extensions conditionnelles

Permissions Cursor/OpenCode/Gemini/Copilot/Codex uniquement après implémentation et vérification de leur propre protocole. Les métadonnées indisponibles restent absentes. Test matériel multi-écrans, Focus et VoiceOver, mesure Instruments avant/après de l'app complète et contrôle prolongé des fuites nécessaires avant toute garantie de performance.
