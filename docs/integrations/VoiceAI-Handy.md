# Voice AI — intégration Handy native dans Notch

Audit et implémentation du 21 novembre 2026. Source : https://github.com/cjpais/Handy, MIT, version publiée 0.10.1 ; source examinée `939c9573a346859016de1f9d87369a9765af1671`.

## Choix d’intégration

Handy utilise Tauri/Rust et un moteur `transcribe-cpp`, avec un catalogue de modèles GGUF, des raccourcis et une insertion propres à son interface. Il expose effectivement `--list-models --json` et `--transcribe-file <wav> --model <id> --json`. Son chemin headless contourne fenêtre, tray, microphone, autostart, single-instance et historique audio ; il exécute le même TranscriptionManager et décharge le modèle avant de terminer.

Notch embarque l’artefact officiel arm64, vérifié par SHA-256 (`51270e566ccc7be1b3aec15a0e62c3df7281565084a7a204507b333e0bf0f9b5`), comme composant headless. Aucune seconde interface Handy n’est lancée. L’application Handy externe n’est pas requise. Les modèles existants et le cache HF sont réutilisés. Le catalogue vient du moteur embarqué, pas d’une liste fictive ; seuls les modèles réellement présents peuvent être sélectionnés pour enregistrer.

## Pipeline

`VoiceRecordingManager` utilise AVAudioRecorder en WAV PCM 16 bits, 16 kHz mono — format vérifié requis par Handy. Le fichier est créé dans un dossier temporaire privé, puis supprimé après transcription ou annulation. Le niveau audio réel alimente l’animation uniquement pendant l’enregistrement. Le service refuse les enregistrements simultanés, limite une prise à trois minutes et interrompt le micro à la veille ou au départ de l’onglet quand l’enregistrement vient du panneau.

`HandyIntegrationService` coordonne préparation, enregistrement, transcription, amélioration et insertion. Un identifiant de génération rejette les résultats annulés ; le nettoyage d’un ancien fichier ne peut pas arrêter une nouvelle prise. Le microphone est partagé avec la reconnaissance du téléprompteur : chaque propriétaire libère l’autre avant acquisition.

Une dictée explicitement déclenchée par raccourci peut continuer dans la notch fermée ; l’indicateur de microphone et Annuler sont alors prioritaires sur les notifications. Un enregistrement manuel du panneau s’annule si on le ferme ou change d’onglet. Le micro s’arrête avant le chargement du modèle.

## Raccourcis et insertion

Par défaut : maintenir ⌥⌘ pour Normal, ajouter ⌃ pour IA ; relâcher les modificateurs de base pour transcrire. Les événements `flagsChanged` ne sont jamais consommés. Une autre touche annule la prise pour ne pas interférer avec un raccourci combinant ces modificateurs. Un bref délai d’amorçage limite les déclenchements parasites. L’utilisateur peut désactiver ce mode et choisir deux raccourcis avec le composant KeyboardShortcuts existant. Aucun raccourci Notch existant n’utilisait ces seuls modificateurs ; les conflits avec les autres applications restent à vérifier selon leurs réglages.

L’application et le champ d’origine sont mémorisés avant la capture. L’insertion préfère AXSelectedText ; le repli par collage nécessite Accessibilité, le retour de l’app d’origine et l’identité inchangée du champ. Le presse-papiers est sauvegardé par type et restauré après une seconde, seulement si personne ne l’a modifié entre-temps. Un champ introuvable ou un refus propose Copier. Aucun appui de touche n’est envoyé sans autorisation d’accessibilité. Le collage tardif de certaines applications peut dépasser ce délai ; l’insertion AX directe évite ce cas et Copier reste le repli.

## Amélioration locale

Ollama `/api/tags`, `/api/generate` et LM Studio `/v1/models`, `/v1/chat/completions`, selon leurs interfaces documentées. Seuls localhost, 127.0.0.1 et ::1 sont admis ; les redirections HTTP sont refusées et les modèles Ollama déclarés distants/cloud sont exclus. Le serveur reçoit seulement le texte, jamais l’audio. Température zéro, instructions de correction conservatrice, vérification de longueur, nombres et tutoiement/vouvoiement. Ces contrôles ne constituent pas une preuve générale de fidélité sémantique : le texte amélioré reste à relire. Tout échec conserve la transcription brute et affiche un état explicite.

Le mode Normal ne contacte pas de serveur IA. L’historique est désactivé par défaut ; si activé il conserve au plus vingt textes dans les préférences locales. Désactiver l’option efface cet historique. Aucun audio permanent n’est créé par Notch.

## Modèles et limites vérifiées

Les modèles déjà installés détectés comprennent Parakeet Ultra multilingue et Qwen3 ASR 1.7B. Parakeet Ultra a transcrit une phrase française de test via le CLI officiel, puis via le moteur signé embarqué. Le téléchargement utilise les fichiers du catalogue Handy sur Hugging Face, à une révision immuable, dans le dossier modèles compatible documenté par l’implémentation du moteur. Une empreinte SHA-256 fournie par HF est vérifiée lorsqu’elle est disponible. Un modèle déjà présent n’est pas retéléchargé.

La version CLI de Handy ne propose pas de paramètre `--language` : Notch réutilise le réglage local du moteur et affiche cette limite dans Voice AI. Il ne prétend pas pouvoir forcer une langue avec une API inexistante. Les modèles et capacités de détection sont ceux du catalogue réel. Les modèles absents ou incompatibles restent signalés. La reconnaissance locale Speech du téléprompteur n’est pas remplacée.

## Validation

Voir VALIDATION.md pour résultats effectifs, permissions et essais restant à effectuer. La transcription et l’amélioration locales sont testées avec une phrase audio synthétique et des modèles réels ; cela ne valide pas à lui seul un microphone matériel, toutes les applications cibles ou les raccourcis globaux sous TCC.
