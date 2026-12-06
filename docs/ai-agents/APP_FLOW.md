# APP_FLOW — AI Agents

1. Au lancement, activer le centre si son réglage le permet, restaurer silencieusement les métadonnées si l'historique est activé, observer Codex et ouvrir le socket privé.
2. Notch fermée : agent actif, compteur, point d'activité ; main orange prioritaire si demande vivante. Aucun rendu animé continu.
3. Onglet AI Agents : En cours, À vérifier, Terminés ; cartes de permissions au-dessus des sessions. Une discussion Codex ouverte avec succès est marquée consultée comme avant.
4. Demande Claude : afficher commande/outil/projet ; Refuser, Dans le terminal, Autoriser une fois. Pour une question à choix, sélectionner les options et envoyer les réponses. À l'expiration ou la perte du client, retirer la carte sans accord.
5. Détails : métadonnées disponibles, historique récent, fichiers signalés. Lecture Git sur clic, diff sur clic ; les modifications Git sont celles du projet entier, pas une attribution inventée à l'agent.
6. Réglages > AI Agents : activation et fournisseurs, diagnostics, notifications, historique et indicateur fermé. Installer/retirer un hook ouvre l'aperçu du fichier, puis nécessite « Valider cette modification ».
7. Restauration : choisir une sauvegarde et examiner son contenu ; une seconde modification concurrente du fichier invalide le plan.
8. Arrêt : fermer IPC, libérer les callbacks sans permission, annuler les tâches. Les modules système conservent leur cycle de vie existant.
