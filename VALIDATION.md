# Validation — Notch Unified 2.7.8 (276)

Livraison locale du 17 octobre 2026. Mac Apple Silicon Apple M4 Pro, macOS 26.6.2, Xcode 27.1 (27A9275), Swift 6.4. Cible macOS 15 minimum. Aucun commit, push, publication distante ou installation automatique dans Applications.

## Extension disques externes de cette livraison

Système → Disque présente un carrousel horizontal de volumes locaux montés, puis les détails en défilement vertical. Jauge et pourcentage utilisé, libre/capacité, avertissement sous 10 %, connexion, format, modèle et type SSD/disque dur si publiés, accès lecture seule, chiffrement du volume, éjectabilité, identifiant BSD et point de montage sont ajoutés. Le bouton Finder ouvre le volume. Les disques branchés/débranchés actualisent la liste ; une sélection supprimée revient à un volume présent.

Les débits lecture/écriture du support et leurs courbes sont associés par identité IOKit, sans attribution approximative par nom. Si plusieurs supports correspondent, le débit reste indisponible. Les volumes APFS peuvent partager les mêmes compteurs/capacités et ne sont pas additionnés artificiellement. Les images disque restent identifiées à part et exclues du compteur externe et des débits physiques.

Tests de cette version : 40 contrôles standards du moniteur passent sur ce Mac, ainsi que deux contrôles supplémentaires avec deux images HFS+ temporaires montées en lecture seule à des points de montage personnalisés. Ils couvrent capacité/espace faible, distinction externe/image virtuelle, carte amovible, stabilité de sélection après rafraîchissement et repli après disparition, liaison des compteurs par identité, élimination des doublons et support des points de montage personnalisés, métadonnées Disk Arbitration réelles et association APFS racine → disque physique. La compilation Release arm64 est réussie ; signature ad hoc et archives vérifiées après réextraction.

Aucun support USB/Thunderbolt physique n’était branché pendant l’essai ; le branchement/débranchement matériel externe réel n’a donc pas été exercé. Le carrousel à trois volumes, le défilement horizontal jusqu’au dernier, sa sélection et les détails techniques ont été observés. Après démontage du volume sélectionné, la liste est passée à deux volumes et les détails sont revenus au disque interne. Le défilement vertical, les métadonnées lecture seule d’une image et le SSD/modèle du disque interne ont été observés. Les deux images de test ont été démontées après vérification ; elles ne sont jamais présentées comme des disques externes réels. Aucun fichier personnel ni support physique n’a été modifié. Les volumes non montés, verrouillés ou inaccessibles ne sont pas montés/déverrouillés automatiquement. Les champs non publiés restent indisponibles. Le chiffrement publié concerne le volume choisi, pas un diagnostic général FileVault.

## Module Système conservé

Septième onglet à icône jauge, intégré au même processus : six cartes de synthèse et panneaux détaillés CPU/GPU, RAM, disque, réseau, batterie et capteurs. Les lectures périodiques s’arrêtent quand la notch se ferme ou lorsque l’onglet disparaît. Les courbes sont bornées à 60 mesures d’affichage et reprennent sur une nouvelle référence à la réouverture. Aucun relevé système n’est ajouté à la notch fermée.

- CPU : charge totale et par cœur logique, fréquences actives moyennes des clusters et température moyenne des zones connues.
- GPU : charge publiée par IOAccelerator, fréquence active via IOReport/DVFS lorsque disponible et températures exposées.
- RAM : utilisée, totale, disponible (cache récupérable compris), mémoire compressée/câblée, cache, swap et pression mémoire.
- Disque : capacité et libre des volumes locaux, débits de lecture/écriture des pilotes physiques, images disque virtuelles exclues.
- Réseau : réception et émission des interfaces physiques en*, compteurs 64 bits, temps réellement écoulé. Aucun double ajout des interfaces VPN/ponts/loopback, aucun serveur de test contacté.
- Batterie : niveau, secteur/charge, santé/usure estimées, cycles, température, tension et puissance.
- Capteurs : vitesses des ventilateurs, températures identifiées par modèle ou code SMC, mesures de puissance/tension accessibles, état thermique macOS et durée depuis le démarrage. Aucun contrôle de ventilateur ou changement matériel.

## Vérifications du module Système précédent, conservées

| Vérification | Résultat |
|---|---|
| Application complète Release, arm64 | Compilation réussie |
| Tests du nouveau moniteur | 32 vérifications, toutes réussies |
| Téléprompteur, suite complète rejouée | 225 tests dans 24 suites, tous réussis |
| Lectures réelles sur ce Mac | CPU 14 cœurs logiques, un GPU, deux pilotes physiques, compteurs réseau, RAM, stockage, batterie, SMC et deux ventilateurs lus |
| Fréquences réelles | Clusters économes/performants et GPU mesurés par IOReport ; GHz CPU/GPU visibles dans le panneau |
| Interface | Six cartes lisibles dans la notch compacte ; navigation aller/retour, détails CPU/GPU, courbe, défilement et panneau Batterie observés |
| Signature et archives | App signée ad hoc ; vérification profonde/stricte de l’app puis de l’archive réextraite ; intégrité ZIP et empreintes SHA256 contrôlées |
| Gratuité/licence | Stats MIT, notice intégrale incluse dans les sources et les ressources de l’app ; aucun helper privilégié, serveur, compte ou abonnement ajouté |

Les 32 vérifications couvrent le premier intervalle sans moyenne trompeuse, le calcul du débit avec temps réel, le reset des compteurs, le rollover des ticks CPU, les conversions SMC signées et zéro RPM, les valeurs non finies/subnormales et paquets tronqués, les tables DVFS CPU kHz/GPU Hz avec état OFF, le parsing sûr des messages réseau de taille variable, les compteurs réseau 64 bits et l’exclusion VPN/loopback, le calcul de santé batterie, le catalogue de capteurs selon le modèle, la limite de 60 points, le partage d’une tâche entre plusieurs vues, l’arrêt au dernier départ, le rejet d’une lecture en vol après fermeture et les lectures matérielles CPU/RAM/volume/réseau. Le programme est dans Tests/SystemMetricsChecks.swift et intégré à scripts/test-local.sh.

La première découverte SMC est utilisée pour amorcer les capteurs sans publier de valeurs transitoires ; une nouvelle lecture sur l’intervalle suivant les rend visibles. La première lecture ne produit pas non plus de débits ou charge CPU mesurée sur un intervalle : ces champs attendent la seconde lecture. Les groupes CPU/GPU au repos peuvent ne publier aucune fréquence active. Les températures sous-normales de certains capteurs non initialisés sont rejetées ; les moyennes se fondent sur les zones CPU/GPU adaptées au modèle, avec repli sur les sondes Intel connues lorsque disponibles.

La vue a été lancée et observée avec ses données réelles : grille, fréquence CPU/GPU, températures, lecture/écriture, trafic réseau, batterie, cycles et ventilateurs. Les longues listes sont défilantes. Le geste vertical de fermeture de la notch est ignoré dans Système pour permettre le défilement des mesures ; la fermeture à la sortie du curseur est conservée. Aucun accès caméra, micro, Rappels ou nouvelle autorisation macOS n’est demandé par ce module.

## Limites et calculs

Les API SMC/IOReport et les clés matérielles peuvent varier suivant la puce, le Mac et macOS. Un champ absent reste indisponible : aucune température, fréquence ou vitesse de ventilateur n’est déduite d’une fiche commerciale. Une zone thermique ne représente pas nécessairement un cœur matériel individuel. Les capteurs inconnus gardent leur code sans nom de composant inventé. Les tests réels portent sur ce Mac M4 Pro ; Intel, les Mac sans ventilateur, les GPU externes et les autres générations Apple Silicon n’ont pas été testés.

Les fréquences sont des moyennes des états actifs, pas une fréquence d’horloge instantanée garantie. La RAM disponible est réutilisable, pas uniquement libre. L’espace APFS n’est pas additionné entre volumes ; le libre exclut le purgeable potentiel. Les débits sont des transferts mesurés sur l’intervalle, pas des tests de vitesse maximale. La santé batterie est le ratio capacité maximale mesurée/capacité de conception, plafonné à 100 %, et peut différer de Réglages système. L’interface signale ces différences.

Aucun réglage matériel n’est modifié. L’implémentation est inspirée de exelban/stats (MIT), révision ea74107ca4012312818d31120461776fb9451780 ; le projet combiné conserve GPL-3.0 et les notices MIT. L’application Stats autonome et ses services Remote ne sont pas embarqués.

## Vérifications antérieures conservées

Câbles, anti-veille, accès Apple Rappels et moteur de suivi vocal ne sont pas modifiés dans leur fonctionnement. Résultats obtenus lors des livraisons précédentes, sans prétendre avoir rejoué toutes leurs interactions :

- WhatCable : 408 tests ciblés dans 16 suites réussis ; snapshot réel de quatre ports et cinq appareils USB, JSON valide ; vue montrant une liaison USB SuperSpeed à 5 Gbit/s.
- Anti-veille : expiration, illimité, remplacement, arrêt idempotent, rollback, batterie, inhibition des déclencheurs et création/libération d’assertion macOS vérifiés.
- Apple Speech local : fr-FR et en-US disponibles sur ce Mac. L’image caméra réelle, la transcription à voix haute et les tâches personnelles n’ont pas été vérifiées après consentement.

La suite complète WhatCable n’est pas présentée comme verte : l’intégration initiale a retrouvé les mêmes 81 issues dans 2 087 tests amont et 2 088 tests intégrés, avec corpus matériel absent et attentes amont désynchronisées. Le script scripts/test-local.sh reproduit la sélection de 408 tests, la suite complète du téléprompteur et les assertions anti-veille.

## Utilisation et fonctions conservées

Ouvrir Notch.app, survoler la notch et cliquer sur la jauge Système. Une carte ouvre ses détails et la flèche gauche revient à l’ensemble. Changer d’onglet ou refermer la notch arrête les relevés périodiques. L’anti-veille poursuit sa session indépendamment de cet affichage.

La notch reste à 580×225 points, avec onglets à icônes seules et affichage audio masqué lorsqu’elle est fermée. Le retrait de Glance/reconnaissance faciale et de la dictée autonome est conservé ; le suivi vocal du téléprompteur reste présent. Les fonctions historiques musique dans l’accueil ouvert, calendrier, Shelf, partage, AirDrop, téléchargements, batterie, caméra, HUD non audio, gestes, réglages et écrans multiples sont conservées. Elles n’ont pas toutes été exercées manuellement. L’image caméra, le suivi à voix haute et les tâches personnelles restent à vérifier après consentement. Le repli physique à la sortie du curseur n’a pas été revalidé dans cette livraison ; l’outil de contrôle ne l’avait pas reproduit fiablement dans la précédente.

Les archives contiennent l’app arm64 et le projet complet, sans publication. Signature ad hoc gratuite, sans notarisation Apple ; sur un autre Mac, une ouverture explicite peut être nécessaire dans Confidentialité et sécurité.

## Alertes IA — 2.7.9 (28 octobre 2026)

- Compilation Xcode Debug et Release réussie, zéro erreur. Les avertissements existants des modules amont restent présents.
- Relais : tests en dossier temporaire des configurations, de l’idempotence, des événements, de la confidentialité, des droits de fichiers, du protocole Chrome et du refus d’une origine inconnue réussis.
- Modèle de demandes : tests d’isolation des sessions, d’outils concurrents, de suppression des doublons, de validation des URL et d’expiration réussis.
- Interface native : onglet IA, compteur, pop-up, bouton Voir dans Notch et retrait manuel vérifiés.
- Événement JSON injecté par le Finder dans la boîte locale : réception, pop-up et compteur vérifiés dans l’application installée.
- Connexion réelle des trois outils de code effectuée ; les réglages Claude et la notification Codex existante ont été conservés. Les outils devront recharger les hooks et Codex pourra demander leur validation.
- Chrome : syntaxe JavaScript vérifiée ; extension préparée, activation soumise à la validation de l’utilisateur. Aucun test réel de demande sur les sites n’est revendiqué. L’ouverture de la page de test locale a été refusée par la politique du navigateur.

## Activation Chrome et terminal — 28 octobre 2026

- Extension Chrome `Notch · Mes IA` 2.7.9 chargée et activée depuis le paquet installé. Identifiant vérifié : `ppenepaoicjpkpilomfmbokkbdcmkdpp`.
- Bouton de test de l’extension : confirmation « Connecté. Une alerte de test a été envoyée dans Notch. »
- Réception réelle dans l’onglet IA : fournisseur ChatGPT, une demande en attente, puis retrait de la demande de test et retour du compteur à zéro. Ce test valide la chaîne extension → hôte natif → boîte locale → Notch. Il ne revendique pas la détection de toutes les variantes de dialogues des trois sites.
- Codex CLI 0.164.0, fonctionnalité hooks stable activée. Claude Code 2.1.270 installé. Configurations de hooks Notch présentes pour Codex, Claude Code et Gemini CLI. Gemini CLI non installé dans le PATH observé.
- L’ouverture de l’application Terminal par Computer Use a été refusée pour des raisons de sécurité. Aucune autre méthode n’a été utilisée pour contourner ce refus. L’éventuelle validation interactive de confiance des hooks Codex devra se faire à son prochain lancement par l’utilisateur.
