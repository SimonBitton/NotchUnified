# Architecture et licences — inspection du 11 octobre 2026

| Source | Révision inspectée | Licence et choix |
|---|---|---|
| [TheBoredTeam/boring.notch](https://github.com/TheBoredTeam/boring.notch) | `64b545929cf31681e09b5c375859c1eceeb733eb` | GPL-3.0 conservée comme licence du projet combiné ; application de base complète |
| [Dronnn/notchTelePrompt](https://github.com/Dronnn/notchTelePrompt) | `283c488aca2fc23a2622382b50048104076be74d` | MIT, Andreas Maier ; notice conservée, package local |
| [darrylmorley/whatcable](https://github.com/darrylmorley/whatcable) | `466c06a440f845b64db3623a6f8ee4cda4dc71e5` | MIT par défaut, Darryl Morley ; le dépôt signale des sous-répertoires propriétaires dans son développement privé. Seuls Core et DarwinBackend publics sont intégrés |
| Anti-veille | Nouveau code de ce projet | Implémentation native dans le projet GPL ; aucune source propriétaire Amphetamine |

Les fichiers LICENSE et THIRD_PARTY_LICENSES d’origine de Boring Notch restent présents. Les licences MIT se trouvent aussi à la racine de chaque package local. Les trois notices principales sont copiées dans les ressources de l’app. Les dépendances libres d’origine et leurs versions résolues sont conservées ; aucune dépendance payante n’est introduite.

## Boring Notch

Application SwiftUI/AppKit, fenêtres NSPanel gérées par AppDelegate, coordinateur partagé, vues Accueil/Shelf, services système et helper XPC. Le projet Xcode utilisait des groupes de fichiers explicites ; un groupe synchronisé supplémentaire inclut `boringNotch/IntegratedModules/`.

L’intégration étend les valeurs de navigation, leurs onglets et les vues correspondantes. Les contrôleurs musique, calendrier, Shelf, HUD, caméra, téléchargements et écrans ne sont pas remplacés. Les modules n’imposent plus un maintien ouvert ; la fermeture au survol s’applique aussi au téléprompteur et à la caméra, qui libèrent leurs ressources à la disparition. Le verrou de partage/AirDrop est conservé.

L’identifiant `local.simon.notchunified` sépare les préférences de celles de Boring Notch installé. Le service XPC et son client portent le même nouvel identifiant. Le produit s’appelle Notch Unified. Sparkle reste une dépendance des vues de réglages d’origine, mais le démarrage de l’updater et le flux officiel sont désactivés ; la vérification depuis le menu a été remplacée par l’indication de version locale.

## Téléprompteur

Package `Modules/Teleprompter`, module `notchTelePrompt`. Les types sont isolés de ceux de Boring Notch pour éviter les collisions de noms (notamment PlaybackState, WelcomeView et AppDelegate).

Le point d’entrée de la seconde app est supprimé du package. Son ancien AppDelegate devient `TeleprompterModule`, construit une seule fois dans le processus principal, sans second menu de statut. Les stores SwiftData, l’éditeur, la bibliothèque, les ensembles, le navigateur de séquences, les réglages, les raccourcis, le moteur de défilement et VoiceEngine sont réutilisés. Les boutons Start Prompter et les raccourcis routent désormais vers la notch. Les réglages généraux de la seconde application sont masqués pour éviter des politiques de Dock/lancement concurrentes.

La surface de lecture utilise deux NSHostingView distincts à l’intérieur d’une vue native bornée : texte et chrome. Cela limite le sous-composant natif de défilement à son rectangle, et évite qu’il recouvre les boutons de la notch. La hauteur du texte n’est pas compressée à celle du viewport : les longues lignes se replient et restent entièrement lisibles. À la disparition, le moteur vocal est arrêté et le défilement suspendu.

## Anti-veille

`AwakeSession` est un ObservableObject sur MainActor. Un backend injecté facilite les vérifications de transitions et d’échec partiel. Le backend de production utilise IOPMAssertionCreateWithName/IOPMAssertionRelease : une assertion système et, si demandé, une assertion écran. Les assertions déjà créées sont libérées si la deuxième échoue. Les règles d’alimentation sont évaluées avant l’activation et pendant la session. Le compteur temporel et les déclencheurs sont surveillés chaque seconde.

Les préférences sont locales via UserDefaults. Un arrêt manuel inhibe le déclencheur jusqu’à sa fin. La mise en veille explicitement demandée au système n’est pas bloquée et arrête la session. Il n’y a pas de contournement du capot fermé.

## WhatCable

Package `Modules/WhatCable` : Core (décodage, bases de fabricants/câbles, diagnostics, synthèse et formatteurs) et DarwinBackend (IOKit, USB-PD, USB, Thunderbolt, DisplayPort et SMC). Aucun code `WhatCablePlugins` privé n’est importé. Les scripts/données et tests publics nécessaires à la comparaison restent disponibles.

`CableMonitor` possède un unique fournisseur de snapshots et partage les résultats entre les surfaces visibles. Les abonnements d’affichage sont identifiés par UUID et le polling s’arrête quand il n’en reste aucun. Les cartes réutilisent CableSnapshotContext et PortSummary ; le rapport et l’export utilisent les formatteurs amont. Les lectures restent locales et aucune soumission de données n’est intégrée.

Le sandbox de l’application combinée est désactivé pour permettre l’accès natif au backend système, notamment SMC. Il s’agit d’une application locale distribuée hors Mac App Store. Les protections de consentement macOS pour microphone, caméra, calendriers et rappels continuent de s’appliquer. La permission microphone et son texte d’usage sont déclarés ; aucune capture audio ne démarre à l’ouverture d’un onglet ; la caméra démarre seulement après clic sur son icône et autorisation.


## Caméra, rappels et mots prononcés

La navigation conserve NotchViews/ContentView. Les sept onglets utilisent des icônes seules, avec libellés accessibles et infobulles. L’aperçu caméra utilise le contrôleur AVFoundation de Boring Notch dans une vue accessible en permanence. Le contrôleur vérifie désormais la demande de session sur sa file série pour empêcher un lancement tardif après fermeture.

RemindersStore utilise un EKEventStore local distinct et la permission complète Rappels macOS 14. Les tâches incomplètes sont récupérées sans borne de date et toutes les listes sont proposées. Les notifications EventKit et le retour au premier plan actualisent les résultats. Une révision empêche un ancien fetch de remplacer un résultat récent. Aucune tâche n’est modifiée au démarrage ; seul le cercle de complétion dans l’interface appelle save.

LocalSpeechSession est un singleton observable du package Teleprompter avec propriété de session explicite, annulation par génération, permissions asynchrones, AVAudioEngine et SFSpeechRecognizer. L’option locale est obligatoire et l’indisponibilité est visible. Le moteur de suivi coupe l’ancien VAD. SpokenWordMatcher normalise ponctuation/accents et aligne les transcriptions partielles autour d’un curseur monotone. Les ranges de mots conservent les caractères originaux pour le surlignage ; les positions de lignes mesurées et TextKit estiment la ligne réellement repliée pour le défilement. Changer de script ou modifier son texte invalide l’ancien alignement.

L’onglet autonome Dictée a été supprimé. Aucun code OpenWhispr n’est distribué ; le moteur Apple Speech est conservé uniquement pour le suivi du téléprompteur.

## Notch compacte — version 2.7.6 (274)

Le module Glance, sa navigation, ses contrôleurs, son modèle SFace, ses licences propres et ses outils de conversion ont été retirés du livrable. Aucun traitement de reconnaissance faciale ni saisie de mot de passe n’est désormais exécuté par l’app. Les éventuelles données personnelles déjà créées par l’utilisateur dans une ancienne version ne sont pas effacées automatiquement.

openNotchSize passe de 680×250 à 580×225 points. Les surfaces de caméra, calendrier, téléprompteur, câbles, anti-veille et rappels sont adaptées à cette taille ; les listes longues restent défilantes. La propriété isTeleprompterPinned et son routage sont retirés pour permettre la fermeture sur sortie du curseur. Le délai d’annulation de 100 ms et les protections des popovers/partage sont conservés. Une tâche active uniquement pendant l’ouverture vérifie aussi la position native du curseur toutes les 100 ms, après sa première entrée, pour couvrir les sorties que le suivi SwiftUI peut manquer après un déplacement ou un glisser. Le rectangle est borné en hauteur et en largeur sur le bon écran.

Les surfaces MusicLiveActivity et le titre musical sneak peek sont retirés de ContentView. Le coordinateur refuse les demandes d’expansion et de HUD de musique/volume ; les surfaces HUD fermées excluent aussi explicitement ces types. Cela empêche une notification musicale invisible de bloquer l’ouverture au survol. Les contrôles et la synchronisation du lecteur musical dans l’accueil ouvert restent présents. La cible macOS 15 est conservée pour la compatibilité avec MediaRemoteAdapter.

## Suivi système — version 2.7.7 (275), 17 octobre 2026

Source inspectée : exelban/stats, révision `ea74107ca4012312818d31120461776fb9451780`, MIT, copyright (c) 2019 Serhiy Mytrovtsiy. La notice intégrale est incluse dans IntegratedModules/Licenses/Stats-MIT-LICENSE.txt et dans l’app. Le transport SMC en lecture seule et le catalogue de clés thermiques sont adaptés de SMC/smc.swift et Modules/Sensors/values.swift. Les lectures CPU/RAM, disque, réseau, batterie et la conversion IOReport/DVFS s’inspirent des modules Stats et de Kit/helpers.swift. Le projet combiné reste GPL-3.0.

Le module intégré SystemMetrics est indépendant de l’app Stats. Il n’embarque ni sa seconde application, ni ses widgets, serveurs, mises à jour, fonctions Remote, contrôle des ventilateurs ou helper privilégié. La lecture native utilise Mach pour les ticks CPU et la RAM, les statistiques IOAccelerator pour la charge GPU, IOBlockStorageDriver pour les compteurs physiques, sysctl NET_RT_IFLIST2 pour les compteurs réseau 64 bits, AppleSmartBattery pour la batterie et AppleSMC pour les capteurs. Le SMC n’envoie que les commandes de métadonnées, d’énumération et de lecture ; aucune commande d’écriture n’est présente.

MetricsFrequency charge les symboles IOReport à l’exécution. Les tables DVFS exposées par pmgr sont rapprochées des résidences des états actifs de chaque cluster ; les fréquences Hz et kHz sont normalisées en MHz. Les états OFF/IDLE/DOWN sont exclus du calcul actif ; l’alignement des états GPU conserve l’entrée OFF de la table. Une table ou un symbole incompatible produit une valeur absente. Le transport et les abonnements IOReport sont uniques pendant la vie du moniteur ; aucune lecture périodique n’a lieu lorsqu’il est masqué.

MetricsWorker possède une file série en qualité utility ; les handles et historiques de compteurs ne sortent pas de cette file. MetricsMonitor publie sur MainActor et partage une tâche entre les vues via des consommateurs UUID. Le dernier départ annule la tâche et invalide sa génération, afin qu’une lecture en vol ne republie pas après fermeture. Chaque ouverture repart avec de nouveaux compteurs, et l’historique est borné à 60 snapshots. Les débits utilisent le temps monotone réellement écoulé et un reset de compteur crée une nouvelle référence au lieu d’un pic. Les interfaces VPN/loopback/ponts et les images disque sont exclus des agrégats concernés. Le panneau reste dans les 580×225 points de la notch et conserve la fermeture à la sortie du curseur.

Le catalogue thermométrique respecte les familles et modèles de puce ; les clés non identifiées sont affichées comme zones thermiques génériques. Les zéros de vitesse des ventilateurs sont conservés ; les valeurs manquantes, mal typées ou non finies ne deviennent pas des mesures réelles. Les listes et panneaux détaillés sont défilants, avec chargement paresseux des lignes. Les API privées SMC/IOReport peuvent évoluer ; les champs indisponibles sont signalés sans empêcher les autres relevés.

## Volumes externes — version 2.7.8 (276), 17 octobre 2026

MetricsStorageReader utilise Foundation et Disk Arbitration en lecture seule pour les volumes locaux montés. Il évite les doublons de la racine et les volumes système APFS auxiliaires, tout en acceptant les points de montage personnalisés. L’identité de sélection associe UUID publié/identifiant BSD au point de montage ; une disparition n’applique pas les informations d’un ancien volume à un autre. La liste est reconstruite pendant les relevés du moniteur, et le panneau choisit un volume encore présent si la sélection disparaît.

Les propriétés de volume fournissent capacité, libre, lecture seule, chiffrement, format et éjectabilité. Disk Arbitration ajoute le type de connexion, l’emplacement interne/externe, le modèle et l’identifiant BSD. L’ascendance IOKit recherche un unique IOBlockStorageDriver (technique adaptée du module Disk de Stats MIT, notice déjà incluse). Le numéro de registre relie le volume à ses compteurs réels. Une ascendance ambiguë ou absente laisse le débit indisponible ; elle n’affecte pas celui d’un autre disque. Le type de support n’est renseigné que si le matériel le publie.

Les images disque virtuelles restent consultables avec un libellé distinct, mais ne sont jamais comptées comme disques externes physiques ni associées aux débits matériels. Les cartes mémoire amovibles sont distinguées des volumes internes fixes. L’UI conserve les 580×225 points : carrousel horizontal de sélection puis détails défilants verticalement, deux courbes par support et avertissement de faible espace. Le bouton Finder ne modifie rien ; aucune action de montage, formatage ou éjection n’est implémentée.
