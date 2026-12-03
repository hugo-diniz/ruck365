# Ruck 365

**Pour les militaires et futurs militaires : savoir à quel niveau tu es, et ce qu'il te manque.**

Tu entres tes résultats (Luc Léger, tractions, Killy, squats…) ou tu les récupères de ta montre COROS, et l'app les compare aux barèmes du poste visé : minimum, bon ou très bon, épreuve par épreuve. Elle te propose ensuite le programme et les séances pour combler l'écart, et suit ton entraînement toute l'année.

- **Futurs militaires** : tests d'entrée de la Terre, de la Marine et de l'Air et de l'Espace, par poste.
- **Militaires en poste** : suivi de l'entraînement et de la forme toute l'année ; les contrôles annuels en unité (CCPM) arrivent dans une prochaine version.

App Android, hors ligne, en français ou en anglais. Toutes les données restent sur le téléphone : pas de compte, pas de serveur.

**[Télécharger la dernière version (APK)](https://github.com/hugo-diniz/ruck365/releases/latest/download/Ruck365.apk)** · [Toutes les versions](https://github.com/hugo-diniz/ruck365/releases) · [Confidentialité](docs/privacy.html)

---

## En bref

| | |
|---|---|
| **Aujourd'hui** | Points de la semaine en grand, score de l'année, objectif hebdo, routine pompes, séance conseillée, défi de l'Avent en décembre |
| **Journal** | Chaque séance et ses efforts (ruck km + charge, course, pompes, tractions, natation, vélo, muscu…), ressenti, notes, vue de l'année, recherche |
| **Progrès** | Muscles sollicités, charge cardio, records sur 12 mois, médailles à débloquer |
| **Prêt ?** | Tests d'entrée par armée : ta valeur face au minimum / bon / très bon, et ce qu'il te manque |
| **Programme** | 12 semaines pour préparer la sélection, 3 à 4 séances par semaine, bilans en semaines 1, 6 et 12 |
| **COROS** | Import automatique des activités de la montre, envoi des séances de course sur la montre (essai) |
| **Ruck Me** | Banque fictive de tes entraînements, avec paliers et cartes (optionnelle) |
| **Classement** | Code à partager entre amis, sans serveur (optionnel) |

## Prêt ? : les postes suivis

Seulement les **tests d'entrée** (sélection), pas les contrôles annuels en unité.

| Armée | Postes |
|---|---|
| **Terre** | Soldat (EVAT, toutes spécialités) · Légion étrangère · OSC Encadrement · Officier cyber (OSC) |
| **Marine** | Matelot (toutes spécialités) · Fusilier marin · Moniteur de sport (EPMS) · Officier cyber (OSC) |
| **Air et Espace** | Aviateur (toutes spécialités) · Fusilier de l'air / maître-chien · Commando parachutiste de l'air · Officier cyber (OSC) |

Chaque seuil est marqué **officiel**, **repère** ou **estimé par l'app (≈)**, avec sa source. Les armées ne publient pas toutes un barème complet : vérifie toujours auprès de ton CIRFA avant une sélection.

## Fonctions détaillées

- **Montre COROS** (Réglages › Montre) : connexion au serveur MCP officiel de COROS (OAuth 2.0 + PKCE). Chaque mode de la montre garde son type (course, trail, marche, rando, vélo, natation, muscu, cardio, aviron, corde, boxe, sports co, ski, kayak, yoga…). Synchro à l'ouverture et toutes les 4 h en arrière-plan. Récupération, VO2max et FC de repos sur l'accueil.
- **Routine pompes** : 25 pompes le matin et le soir (réglable). Une activité Force de moins de 20 min sur la COROS valide le créneau ; sinon bouton « J'ai fait ».
- **Programme sélection** : niveaux débutant et intermédiaire, version homme (tractions) ou femme (tirage poulie), 4e séance spécifique selon le poste, version allégée si la récupération COROS est basse, rapport imprimable en PDF. Chaque mouvement a son animation.
- **Minuteur** : intervalles avec bips, gainage, chaise de Killy, et bande-son Luc Léger générée par l'app.
- **Défi de l'Avent** : une porte par jour du 1er au 24 décembre, tests aux jours 1 et 24.
- **Notifications** : rappel du jour, routine pompes, séance du programme, objectif de la semaine. Chacune est sautée si c'est déjà fait.
- **Widget** d'écran d'accueil : routine pompes, semaine, prochaine séance.
- **Personnalisation** : thème clair / sombre / auto, 8 couleurs d'accent, Ruck Me et classement désactivables, décor de saison.
- **Données** : sauvegarde Android, fichier hebdomadaire dans Téléchargements/Ruck365, export et import.
- **Écran** : bord à bord, autour de l'encoche ou du poinçon de la caméra ; geste retour prédictif ; taille de police du téléphone respectée.

## Installer

1. Télécharge [Ruck365.apk](https://github.com/hugo-diniz/ruck365/releases/latest/download/Ruck365.apk) sur le téléphone.
2. Ouvre-le et autorise l'installation depuis cette source si Android le demande.

Toutes les versions sont signées avec la même clé : chaque mise à jour s'installe par-dessus la précédente, sans perdre les données. Android 8 ou plus récent.

## Compiler

- **GitHub Actions** : chaque envoi sur `main` lance `.github/workflows/build-apk.yml`, qui publie une release avec l'APK et, si les secrets d'envoi sont présents, le fichier AAB pour Google Play.
- **Android Studio** : File › Open sur ce dossier, puis Build › Build APK(s).

Identifiant : `fr.ruck365.app`. Java + WebView (`app/src/main/assets/index.html`), minSdk 26, targetSdk 35.

Signature : l'APK utilise la clé publique du dépôt (`app/ruck365-stable.jks`). L'AAB pour Google Play est signé avec la clé d'envoi privée, fournie par les secrets `RUCK_UPLOAD_KEYSTORE_B64`, `RUCK_UPLOAD_STORE_PASS`, `RUCK_UPLOAD_KEY_ALIAS` et `RUCK_UPLOAD_KEY_PASS`. Cette clé n'est jamais dans le dépôt.

## COROS : côté technique

L'app parle au serveur MCP de COROS en Java (`Coros.java`, `CorosCore.java`) : découverte OAuth, enregistrement automatique du client, connexion PKCE dans un onglet intégré, retour sur `fr.ruck365.app://oauth/coros`, rafraîchissement du jeton, appels MCP (`querySportRecords`, `getActivityDetail`, `queryRecoveryStatus`, `queryFitnessAssessmentOverview`, `queryRestingHeartRate`, `createScheduledWorkout`). Le jeton est chiffré par le coffre Android et n'est jamais passé à la page web.

En cas de souci de synchro : Réglages › Montre › COROS › Journal technique donne un rapport sans mot de passe ni jeton.

## Crédits

Police Space Grotesk (licence SIL OFL 1.1). Illustrations et mascotte (SVG) dans `design/illustrations/`.
