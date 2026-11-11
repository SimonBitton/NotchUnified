# Notch Unified

Application macOS locale construite à partir de Boring Notch. Une seule application, un seul menu, huit onglets représentés uniquement par des icônes : Accueil, Fichiers, Téléprompteur, Anti-veille, Câbles, Rappels, Système et IA, plus une icône caméra permanente. Aucun achat, abonnement ou compte ajouté.

## Utilisation

Décompresser l’archive Apple Silicon depuis les [versions GitHub](https://github.com/SimonBitton/NotchUnified/releases), puis déplacer `Notch.app` dans Applications et l’ouvrir. La version fournie est une compilation Release pour Apple Silicon, signée localement gratuitement. Elle n’est pas notarisée avec un certificat Apple Developer ID. Sur un autre Mac, macOS peut demander une ouverture explicite dans Confidentialité et sécurité.

La notch ouverte mesure désormais 580 × 225 points, contre 680 × 250 auparavant. Elle se referme environ 100 ms après la sortie du curseur, y compris dans Caméra et Téléprompteur. Un retour rapide du curseur annule la fermeture. Les popovers de batterie et les opérations de partage restent protégés jusqu’à leur fermeture.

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

## Alertes IA — version 2.7.9

Nouvel onglet IA avec compteur, pop-up local, connexions aux outils de code et extension Chrome. Voir `README-IA.md` pour l’installation, les événements couverts et les limites de détection.
