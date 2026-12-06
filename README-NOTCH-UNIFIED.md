# Notch Unified

Application macOS locale construite à partir de Boring Notch. Une seule application, un seul menu, sept onglets représentés uniquement par des icônes : Accueil, Fichiers, Téléprompteur, Anti-veille, Câbles, Rappels, Système, plus une icône caméra permanente. Aucun achat, abonnement ou compte ajouté.

## Centre périphérique et outils de fichiers

- **Périphériques → Stockage** affiche les volumes externes montés (SSD, disques USB, clés et cartes). Ouvre un volume dans le Finder, copie des fichiers ou dossiers à sa racine, ou demande son éjection à macOS. Une copie portant le nom d’un élément existant est signalée et l’élément existant est préservé.
- **Audio** permet de choisir les entrées et sorties audio par défaut de macOS. **Vidéo** affiche les écrans et leurs modes, permet de choisir l’écran principal en bureau étendu et donne accès à la disposition et à la recopie dans Réglages système. Choisis aussi la caméra utilisée par Notch ou ouvre son aperçu. **Ports et câbles** conserve le diagnostic WhatCable.
- **Fichiers** propose les menus **Convertir**, **Modifier** et **Partager et déplacer** après sélection. Les résultats rejoignent l’étagère et se glissent vers une autre application. Les palettes s’ouvrent aussi pendant un glisser-déposer avec **⇧** pour convertir, **⇧⌥** pour modifier et **⌃** pour les actions. Tant qu’OpenShelf tourne, ses propres raccourcis ont la priorité. L’interrupteur des palettes se trouve dans le menu **⋯** de Fichiers.
- **Fichiers → ⋯ → Importer les étagères OpenShelf…** lit le fichier `shelves.json` et rassemble ses références dans l’étagère de Notch. Les formats disponibles dépendent du fichier et des outils locaux détectés. Certains formats avancés utilisent ffmpeg, LibreOffice, Pandoc, Calibre ou whisper.cpp selon le cas. La disposition des anciennes étagères et leurs emplacements flottants restent propres à OpenShelf.
- **Salle IA** affiche **En cours**, **À vérifier** et **Terminés**. Une réponse non consultée expire 24 heures après sa fin. Le filtrage s’applique à la liste et à son compteur.

## Utilisation

**Gestionnaire d’icônes · seconde ligne** : dans **Réglages → Barre des menus**, activez « Afficher le point dans la barre des menus ». Le petit point ouvre une rangée flottante sous la barre principale ; un clic sur une icône ouvre le menu de son application. Un clic ailleurs ou Échap referme la rangée. Sur **macOS 27**, choisissez les applications à ranger dans la liste des réglages : leurs icônes sont regroupées par application. Le masquage utilise un mécanisme privé expérimental de macOS et peut affecter certains modules système et l’accès au centre de notifications ; « Tout réafficher dans la barre principale », désactiver le gestionnaire ou quitter Notch libère le masquage. Sur **macOS 15 et 26**, activez « Tout réafficher », puis utilisez **⌘ + glisser** pour placer les icônes à gauche du repère **│**, en gardant le point à droite. Désactivez ensuite « Tout réafficher ». L’accessibilité permet de lire et d’ouvrir les icônes ; l’autorisation de capture d’écran permet d’en reproduire les images. Sans image disponible, l’icône de l’application sert de remplacement, signalé dans l’infobulle. Les captures restent en mémoire, sans enregistrement ni flux permanent. Une première récupération d’image manquante sur macOS 27 peut brièvement réafficher la barre principale ; les icônes en débordement peuvent conserver une image de remplacement. Le gestionnaire reste disponible notch fermée.

Décompresser l’archive Apple Silicon depuis les [versions GitHub](https://github.com/SimonBitton/NotchUnified/releases), puis déplacer `Notch.app` dans Applications et l’ouvrir. La version fournie est une compilation Release pour Apple Silicon, signée localement gratuitement. Elle n’est pas notarisée avec un certificat Apple Developer ID. Sur un autre Mac, macOS peut demander une ouverture explicite dans Confidentialité et sécurité.

La notch ouverte mesure par défaut 640 × 280 points, ou 640 × 300 dans les panneaux avec poignée d’agrandissement. Le grand format atteint 900 × 540 points ; les dimensions restent bornées par l’écran. Elle se referme environ 100 ms après la sortie du curseur, y compris dans Caméra et Téléprompteur. Un retour rapide du curseur annule la fermeture. Les popovers, guides de connexion et opérations de partage restent protégés jusqu’à leur fermeture.

Musique et Calendrier disposent maintenant chacun de leur onglet. Musique présente une grande pochette à gauche et les informations/commandes à droite. Le calendrier conserve les sources et réglages existants.

Une demande d’aide structurée reçue d’un agent peut ouvrir automatiquement la Salle IA pendant dix secondes avec un bandeau orange. Activation et son optionnel dans Réglages → Intégrations → Agents locaux. Les fenêtres d’autorisation non exposées par l’agent ne peuvent pas être détectées par ce suivi local.

Les réglages sont maintenant séparés dans la barre latérale : Agents locaux, Interface et onglets, Quotas IA, Anti-veille, Actualisation, Minuterie et réveil, Barre des menus. Connexion / aide de la Salle IA ouvre Agents locaux. Le bouton + ajoute des applications .app à la Salle IA ; leur fiche distingue raccourci ajouté et événements effectivement reçus. Codex est automatique, Claude Code/Cursor utilisent des hooks, OpenCode dispose d’un plugin local choisi selon le moteur de son application Desktop (API 1 ou 2), installé sur demande ; les autres applications nécessitent une source d’événements documentée via le bridge.

L’onglet Temps regroupe désormais minuterie, chronomètre et réveil, séparément des agents. Il continue avec la notch fermée, mais exige que Notch reste lancée ; le réveil ne réveille pas le Mac. Sept accès rapides de barre des menus sont activables indépendamment dans leurs réglages. Le bouton d’autorisation du mode capot fermé se masque quand le droit existant est confirmé.

**Toucher physique** : dans les réglages, sous **Notch behavior**, active « Open or close with a physical touch ». Sur un MacBook compatible, touche brièvement la zone à gauche de la caméra et retire ton doigt. Un second toucher referme la notch. Trois sensibilités sont proposées. Le réglage est désactivé au départ et se met en pause si Sentient OS tourne, pour éviter que les deux apps sollicitent les mêmes capteurs. La détection reste locale et ne demande ni caméra ni microphone. Les autres gestes et raccourcis restent disponibles.

La notch fermée n’affiche aucune pochette, aucun titre, visualiseur ou HUD de volume audio. Les contrôles musicaux restent disponibles dans l’onglet Accueil lorsque la notch est ouverte. Les notifications non audio, notamment batterie et luminosité, sont conservées.

Survoler la notch pour l’ouvrir, puis utiliser les icônes des onglets ; leur nom apparaît dans une infobulle au survol et reste accessible aux lecteurs d’écran. Téléprompteur, Anti-veille et Câbles sont aussi accessibles depuis le menu étoile de l’application. Il est préférable de quitter Boring Notch original pendant l’utilisation pour éviter deux notches superposées.

- **Téléprompteur** : ouvrir l’éditeur, créer ou importer un texte `.txt`/`.md`, puis cliquer sur Start Prompter. Le texte est affiché dans la notch, sans seconde application. La bibliothèque, les favoris, la recherche, les ensembles ordonnés, l’import/export, le compte à rebours, le défilement manuel et automatique, les réglages et les raccourcis proviennent du projet original. **Suivre les mots** utilise la reconnaissance vocale locale Apple en français ou en anglais : le mot reconnu est surligné en orange et le texte se repositionne sur sa ligne repliée. Le compteur indique la progression. Les répétitions et corrections partielles sont alignées près de la position courante ; les paroles hors texte ne font pas avancer arbitrairement le script. Après un grand saut dans le texte, relancer le suivi ou recommencer le script. Le bouton Voix d’origine conserve la détection d’activité vocale comme mode facultatif distinct. Les deux modes ne capturent pas simultanément. Microphone et reconnaissance vocale sont demandés à l’activation. La notch se referme lorsque le curseur en sort ; la lecture est alors suspendue et le microphone libéré. Fermer ou choisir un autre onglet produit le même arrêt. Le masquage en capture vidéo utilise le réglage général de Boring Notch, reste facultatif et dépend du logiciel de capture. Exemple dans `Examples/demo.txt`.
- **Anti-veille** : sessions de 15/30/60/120 minutes ou illimitées ; option écran éveillé ; limitation au secteur ; seuil batterie ; déclenchement sur secteur ou pendant l’exécution d’une application choisie. Les règles sont enregistrées, les sessions manuelles ne sont pas restaurées après redémarrage. Arrêter inhibe le déclencheur courant jusqu’à sa désactivation. Les assertions sont libérées à l’arrêt, à l’expiration, lors d’une mise en veille imposée et à la fermeture de l’app. La fermeture physique du capot et une veille explicitement imposée par macOS ne sont pas contournées.
- **Câbles** : capacités et limites de charge/données, e-marker, fabricant, certificat USB-IF et signaux de confiance, USB/Thunderbolt/DisplayPort, appareils connectés, topologie et profils d’alimentation. Les ports connectés sont affichés en premier, avec compteur et heure de lecture. Actualiser relit l’état matériel. Les cartes affichent le résumé ; Détails donne le rapport complet ; Exporter propose texte et JSON. Les données non publiées par macOS restent inconnues. La lecture approfondie des descripteurs USB est désactivée par défaut, comme le défaut sûr du moteur public.

- **Système** : cliquer sur l’icône jauge, puis sur une des six cartes pour voir CPU/GPU, mémoire, disque, réseau, batterie ou capteurs. La flèche gauche revient à l’ensemble. Les valeurs se renouvellent environ chaque seconde pendant l’affichage ; les températures/ventilateurs sont relus environ toutes les deux secondes. Des courbes montrent jusqu’à 60 mesures de la session d’affichage. Refermer la notch ou changer d’onglet arrête les lectures ; les historiques sont réinitialisés à la réouverture. Aucune mesure système n’est ajoutée à la notch fermée.

  Les détails comprennent les charges CPU/GPU et par cœur logique, fréquences actives moyennes des clusters CPU et du GPU, températures des zones exposées, RAM utilisée/disponible, compression/cache/swap/pression mémoire, espace libre des volumes locaux et débits des disques physiques, réception/émission des interfaces Wi-Fi/Ethernet, santé/usure estimées et cycles de batterie, tension/puissance batterie, ventilateurs, autres capteurs et état thermique macOS. La disponibilité dépend du Mac ; « — », « Indisponible » ou « Repos / non fourni » ne sont pas des valeurs nulles mesurées. Les premiers débits nécessitent deux lectures.

- **Caméra** : cliquer sur l’icône webcam en haut à droite, depuis n’importe quel onglet. L’aperçu miroir se lance après autorisation caméra. Un second clic revient à l’accueil. Changer d’onglet ou quitter l’app arrête la session ; un démarrage encore en attente ne peut plus relancer la caméra après fermeture. Le réglage miroir historique de l’accueil reste disponible.
- **Rappels** : Autoriser l’accès à mes rappels, puis lire les tâches incomplètes de toutes les listes Apple, avec ou sans échéance. Filtrer une liste ou actualiser. Cliquer sur le cercle d’une tâche la marque comme terminée dans Rappels Apple ; les erreurs et listes en lecture seule sont signalées. Les données proviennent d’EventKit sur ce Mac, y compris les comptes déjà synchronisés par macOS.

Les moteurs vocaux exigent `supportsOnDeviceRecognition` et `requiresOnDeviceRecognition`. Aucune bascule vers un serveur n’est prévue : si la langue, le modèle local, les permissions ou le microphone ne sont pas disponibles, l’app affiche la raison. Une session terminée par le moteur Apple demande un nouveau clic pour reprendre. La précision dépend du microphone, du bruit et de la prononciation.

Les fonctions d’origine de Boring Notch restent dans le projet : musique et sources musicales, visualiseur, calendrier/rappels, Shelf, AirDrop/partage, téléchargements, batterie, caméra miroir, HUD, gestes, raccourcis, écrans multiples et réglages. Leurs permissions macOS restent à activer selon le besoin. Le système de mise à jour officiel est désactivé pour ne pas remplacer ce fork par Boring Notch standard.

## Périmètre gratuit

Le moteur libre WhatCableCore et son backend macOS sont intégrés. Les modules WhatCable Pro propriétaires, son système d’achat et de licence ne sont pas copiés. Le widget WidgetKit, le menu et les fenêtres propres à l’application WhatCable autonome ne sont pas reproduits : leur rôle principal est repris par l’onglet Câbles. Les notifications de branchement et la soumission communautaire en ligne de rapports ne sont pas ajoutées. Les données restent consultables/exportables localement.

L’anti-veille est une implémentation native indépendante avec IOKit ; aucun code d’Amphetamine n’a été utilisé. Cette version n’est pas une reproduction de tous les réglages avancés d’Amphetamine.

## Compiler et tester

Prérequis : macOS, Xcode 26 ou ultérieur, Swift 6.2 ou ultérieur et accès Internet pour la première résolution des dépendances libres. Cible macOS 15 minimum ; version livrée testée sur macOS 26.6.2 avec Xcode 27.0. Les diagnostics USB-C détaillés sont surtout disponibles sur Apple Silicon ; Intel n’a pas été testé.

Ouvrir `boringNotch.xcodeproj`, choisir le schéma `boringNotch`, puis compiler. Les deux bibliothèques intégrées sont des packages locaux sous `Modules/` ; aucune des applications annexes n’est lancée.

```bash
./scripts/build-local.sh
./scripts/test-local.sh
```

Le script de compilation crée une app signée ad hoc et une archive dans `dist/`, sans publication ni installation automatique. La compilation temporaire se fait hors des dossiers synchronisés pour éviter les attributs Finder qui bloquent la signature. `CONFIGURATION=Debug` et `ARCHITECTURE=arm64` sont disponibles.

Les modules de reconnaissance faciale Glance et de dictée autonome ont été retirés à la demande de l’utilisateur. Le modèle facial et son code ne sont plus embarqués. Le suivi vocal du téléprompteur reste disponible.

Les tests utilisent le moteur natif SwiftPM pour éviter le problème d’attributs Finder observé avec Swift Build. Le script vérifie le téléprompteur, une sélection documentée des tests WhatCable et le backend réel du Mac, puis le cycle de vie des assertions anti-veille et les vérifications du moniteur système.

La suite complète WhatCable contient des tests dépendant d’un corpus matériel absent du dépôt public et des attentes déjà en échec en amont. Voir `VALIDATION.md`. Le script ne prétend pas que cette suite complète est verte.

L’application accepte aussi `--module=teleprompter`, `--module=awake` `--module=cables`, `--module=reminders`, `--module=system`, `--module=camera` pour ouvrir directement un module au lancement.

## Architecture et licences

Voir `ARCHITECTURE-ET-LICENCES.md`. Le projet combiné conserve GPL-3.0 et les notices MIT des modules. Les notices sont aussi incluses dans l’application.

## Suivi système : sources et limites

Les techniques de [Stats](https://github.com/exelban/stats) (MIT) sont adaptées dans un module natif du même processus. Aucun téléchargement d’une seconde application, clé API, compte ou service cloud n’est ajouté. Les relevés ne nécessitent pas de mot de passe administrateur. Ce module est en lecture seule : aucun contrôle des ventilateurs, overclocking, changement de charge batterie ou helper privilégié.

- Fréquences : IOReport/DVFS pour les états actifs sur les puces compatibles, en moyenne sur l’intervalle, pas une fréquence fixe déduite de la fiche du Mac. Les clusters au repos peuvent ne pas publier de fréquence. Les API SMC/IOReport ne sont pas garanties par Apple pour tous les matériels ; le module tolère une mesure absente.
- Températures : zones thermiques publiées par le SMC. Le catalogue Stats permet de nommer les clés connues par famille de puce ; une zone ne représente pas nécessairement un cœur CPU/GPU physique. Les autres clés restent identifiées par leur code sans leur inventer un composant.
- RAM : disponible = réutilisable (cache récupérable compris), pas seulement les pages libres ; la comptabilité est une estimation proche du Moniteur d’activité.
- Stockage : capacités APFS affichées par volume sans les additionner. Le libre exclut le purgeable potentiel. Les débits agrègent les pilotes de disques physiques, images disque virtuelles exclues.
- Réseau : compteurs 64 bits des interfaces physiques en*, en octets/s. VPN, ponts et loopback ne sont pas ajoutés, pour éviter les doubles comptes. Aucun nom Wi-Fi, IP publique ou service de test de débit n’est demandé.
- Batterie : santé = capacité maximale mesurée / capacité de conception, plafonnée à 100 %. Le calcul peut différer de Santé de la batterie dans Réglages système. Un Mac de bureau affiche l’absence de batterie ; un Mac sans ventilateur n’affiche pas de vitesse fictive.

## Disques externes — version 2.7.8

Dans Système → Disque, faire défiler horizontalement les cartes pour choisir un volume interne, USB, Thunderbolt ou une carte mémoire montée. Faire défiler verticalement pour consulter ses détails. Le branchement et le débranchement sont reflétés pendant l’affichage ; si le volume sélectionné disparaît, le panneau revient à un volume disponible.

Chaque carte indique le nom, l’emplacement, la connexion, l’espace libre et la capacité avec une jauge. Les détails ajoutent le pourcentage utilisé, l’alerte sous 10 % libres, le format, le modèle et SSD/disque dur lorsque publiés, l’accès en lecture seule ou lecture/écriture, le chiffrement du volume, le caractère éjectable, l’identifiant macOS et le point de montage. Le bouton Ouvrir dans le Finder ouvre le volume sans modifier ses fichiers.

La lecture et l’écriture du support physique sont associées au volume par l’arbre IOKit, avec deux courbes lorsque l’association est certaine. Plusieurs volumes APFS d’un même disque partagent ces débits : il ne s’agit pas de mesures indépendantes par partition. Les capacités ne sont pas additionnées entre volumes APFS. Les images disque sont affichées et identifiées séparément, et restent exclues des débits physiques et du compteur externe/amovible.

Seuls les volumes locaux montés, visibles et lisibles par macOS sont listés ; les disques non montés, verrouillés ou inaccessibles ne sont pas déverrouillés ni montés automatiquement. Les points de montage personnalisés sont pris en charge. Le champ de chiffrement concerne le volume choisi et ne remplace pas un diagnostic global de FileVault. Aucun formatage, contrôle SMART non disponible, éjection automatique ou modification de fichiers n’est ajouté.

## Anciennes intégrations CodexBar et Insomnia (historique)

Les anciennes versions utilisaient un onglet **Insomnia** à la place du menu Anti-veille. Les moteurs intégrés actuels sont décrits ci-dessous. Un onglet **CodexBar · Codex** distinct rassemble Quotas, Coûts et Détails pour Codex uniquement. Activez chaque service dans **Préférences → Intégrations** ; ils sont désactivés par défaut sur une nouvelle installation. Chaque onglet actualise uniquement son propre service, puis annule ses relevés quand il disparaît. Les détails des interfaces, versions, limites et chemins sont dans [l’audit](docs/integrations/CodexBar-Insomnia.md). Le client API homonyme Insomnia est exclu de la détection.


## Quotas et anti-veille autonomes

Le panneau Quotas IA propose Codex et Claude. Son moteur en ligne de commande est embarqué : aucune application CodexBar à installer ou lancer. Une connexion au fournisseur reste nécessaire ; utilisez Connexion dans le panneau, puis Actualiser. Les quotas Claude restent indisponibles tant que le CLI officiel Claude n’est pas authentifié.

L’anti-veille est native dans Notch, sans Insomnia. Pendant une session, le Mac ouvert ne s’endort pas par inactivité ; désactivez Écran éveillé pour autoriser l’extinction automatique de l’écran. Pour le capot fermé, sélectionnez le moteur Notch dédié et configurez son autorisation macOS si nécessaire.

## Dictée Handy intégrée

L’onglet microphone offre la dictée locale, le texte, Copier et Insérer. Maintenez ⌥⌘ pour Normal ou ⌃⌥⌘ pour IA, puis relâchez pour transcrire et tenter l’insertion dans le champ d’origine. L’enregistrement manuel du panneau s’arrête si le panneau disparaît ; une prise par raccourci peut continuer dans la notch fermée avec son indicateur et Annuler.

Préférences → Voice AI : modèles Handy installés/téléchargement, raccourcis personnalisés, insertion, historique local facultatif et modèles Ollama / LM Studio. Les poids déjà installés sont réutilisés. Le moteur Handy est embarqué en mode headless ; l’application Handy externe n’est pas requise. L’audio reste local et temporaire. La langue suit le réglage du moteur Handy, son CLI ne proposant pas de forçage de langue.

Voir [l’audit Voice AI](docs/integrations/VoiceAI-Handy.md) et [les vérifications](VALIDATION.md).

### Agents, couleurs et anti-veille (23 novembre 2026)

L’onglet **Agents** rassemble les événements locaux de Claude Code, Cursor et les fins de tour Codex, avec historique borné, alertes dans la notch et minuterie de concentration. Dans **Réglages → Intégrations**, les boutons **Connecter** ajoutent les hooks en conservant la configuration existante et une sauvegarde. Rechargez les hooks ou redémarrez vos sessions. Codex conserve tout `notify` déjà configuré ; une ligne à copier est proposée pour une fusion manuelle. Les permissions restent décidées dans l’agent source.

Les onglets peuvent être masqués individuellement, les accents colorés désactivés et les panneaux Agents/Quotas/Anti-veille affichés en clair ou sombre. CodexBar garde ses quotas, coûts et détails, avec cartes colorées côte à côte.

L’anti-veille vérifie ses assertions macOS et affiche les raisons d’arrêt. Elle propose une durée, la prolongation, la protection facultative de l’écran et les règles d’alimentation. Le maintien éveillé pendant l’activité d’un agent est une option séparée, désactivée par défaut. Le capot fermé utilise le helper autonome NotchPowerGuard, distinct des assertions IOKit du mode capot ouvert.

Voir [l’inventaire, l’architecture et les limites](docs/integrations/Lumio-audit.md) et [les vérifications effectuées](VALIDATION.md).

### Correctif défilement et capot fermé

Le défilement dans un panneau ouvert ne commande plus la fermeture de la notch. La fermeture automatique repose sur la sortie réelle du pointeur de sa zone.

Pour garder un Mac fermé éveillé, sélectionner **Anti-veille → Capot fermé · Notch**, choisir une durée puis **Démarrer**. Le statut **blocage système confirmé** exige la confirmation système, pas seulement un timer. Ce mode utilise NotchPowerGuard et sa restauration indépendante, sans installation d’Insomnia. Il reste distinct du mode IOKit **Capot ouvert · macOS**. Si nécessaire, **Configurer l’autorisation macOS** demande une autorisation administrateur limitée aux commandes de blocage et de restauration de la veille. Une ancienne session Insomnia déjà active conserve son propriétaire jusqu’à son arrêt ; les nouvelles sessions utilisent ensuite Notch.

La salle Agents suit les agents déjà lancés. **Connexion / aide** explique les connexions et les états disponibles ; elle ne lance pas elle-même de tâche IA.

Dans **Salle IA → Agents (N)**, retrouvez les connexions même sans tâche en cours : **Connecté** indique une source ayant reçu des événements (ou le chargement confirmé du plugin OpenCode), **À confirmer** des hooks installés sans événement reçu, et **Non connecté** une source à configurer. Codex, Claude Code, Cursor et OpenCode sont toujours listés, ainsi que les applications ajoutées. **Réglages** ouvre les connexions ; **Ouvrir** rejoint l’application. Le nombre de connexions est distinct du compteur « En cours » de l’onglet Activité. Une connexion confirmée décrit la configuration et les événements reçus ; elle ne garantit pas que l’application source est actuellement ouverte.

### Version autonome du 24 novembre 2026

Notch fonctionne désormais sans les applications Insomnia anti-veille et CodexBar. Son helper **NotchPowerGuard** gère le capot fermé avec une récupération indépendante ; le moteur libre de quotas reste embarqué. Les deux modes anti-veille proposent **Illimitée** et **Personnalisée**. Une autorisation macOS limitée est nécessaire pour le capot fermé ; la configuration existante de ce Mac a été réutilisée, et un installateur explicite est fourni pour une machine qui n’en dispose pas.

**Codex dans Agents : rien à copier dans config.toml.** Lancez une tâche dans l’application ou le CLI ; les événements locaux sont suivis automatiquement, y compris pour les longues conversations. Le diagnostic est dans Réglages → Intégrations. Pour les **quotas**, utilisez Quotas → Fournisseurs : catalogue réel de **74 fournisseurs**, méthodes de connexion adaptées et vérification explicite de l’accès.

La poignée horizontale grise en bas permet d’agrandir/réduire uniquement les panneaux **Téléprompteur / transcription**, **Quotas**, **Rappels** et **Anti-veille**. Les autres onglets restent compacts. Clic ou traction sur la poignée, sans intercepter le défilement des listes.

Architecture, preuves et limites : [livraison autonome](docs/integrations/Autonomie-Connexions-2026-11-24.md) et [validation](VALIDATION.md).

Correction de portée du 24 novembre : la poignée est disponible dans Téléprompteur/transcription, Quotas, Rappels et Salle IA/Agents. Elle est retirée de l’Anti-veille dans les deux modes.

## AI Agents natif

L'onglet **AI Agents** regroupe les sessions locales, les demandes d'attention, les réponses terminées et les détails de monitoring. Le panneau **Réglages → AI Agents** active chaque fournisseur, configure les notifications et l'historique, et présente les modifications de hooks avant confirmation. Codex utilise le collecteur local déjà présent ; les quotas restent dans CodexBar.

Les permissions et questions à choix Claude disposent d'un canal Unix interactif. Les autres agents ouvrent leur interface d'origine pour les décisions. Aucun hook n'est installé automatiquement. Un aperçu doit être confirmé, puis la session CLI relancée. L'historique du centre est désactivé par défaut ; aucune commande, question ou réponse n'y est enregistrée.

Le panneau Git décrit les changements actuels du projet, sans les attribuer à un agent. Les versions et schémas des agents restent à vérifier avec un premier usage réel après activation des hooks.

Dossier : [audit](docs/ai-agents/AUDIT.md), [fournisseurs](docs/ai-agents/PROVIDERS.md), [PRD](docs/ai-agents/PRD.md), [architecture](docs/ai-agents/TRD.md), [validation](docs/ai-agents/VALIDATION.md).
