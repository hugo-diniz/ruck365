# Ruck 365 — suivi d'entraînement à l'année, score, classement et préparation militaire

App Android (Java + WebView), hors ligne. Toutes les données restent sur le téléphone.

## Ce que fait l'app
Interface façon iOS aérée (listes groupées, barre d'onglets, feuilles modales), couleurs logiques :
bleu = action, vert = bien, orange = minimum, rouge = à travailler ; une couleur par type d'effort, en français ou en anglais
(auto selon le téléphone, ou au choix dans Réglages). Thème clair, sombre ou auto.

- **Aujourd'hui** : score de l'année, anneau de l'objectif hebdo, semaine en cours, séance conseillée
  selon ton point faible pour l'objectif choisi, défi de l'Avent en décembre.
- **Journal** : chaque séance et ses efforts (ruck km + charge avec % du poids, course, pompes,
  tractions strictes ou élastique, abdos, squats, gainage, natation, vélo, autre), ressenti 1-10, notes.
  Vue de l'année jour par jour, barres par mois, filtre par type, « refaire aujourd'hui », annulation
  après suppression.
- **Progrès › Corps** : muscles sollicités (14 groupes, du jaune au rouge selon la charge sur 72 h,
  7 jours ou 30 jours). Cardio : cœur et électro animés au rythme de ta charge, jauge du rapport
  charge 7 jours / 4 semaines, minutes de cardio des 8 dernières semaines.
- **Progrès › Records / Badges** : records des 12 derniers mois avec courbe, 16 badges, tests, Avent.
- **Ruck Me** : banque fictive de tes entraînements (monnaie sans valeur réelle), sur le modèle d'une appli
  bancaire de jeu. Compte courant alimenté par tes séances (1 pt = 1 $), +10 % les semaines régulières,
  +500 $ par badge, +250 $ par record, +100 $ par porte de l'Avent. Coffre Ruck à paliers (1 000, 5 000,
  15 000, 40 000 $) : la carte change de couleur (Standard, Premium, Or, Platine, Noire) et la mascotte
  — un sac à dos — change d'humeur et s'anime. Perks à débloquer selon la carte, historique des
  transactions, $ ou €, écran d'ouverture animé, confettis aux paliers.
- **Classement** : code à partager (WhatsApp, SMS…), semaine / mois / année, sans serveur.
- **Prêt ?** : 8 objectifs militaires présentés tous pareil — ta valeur, minimum / bon / très bon,
  barre de progression, niveau, ce qu'il te manque. Chaque seuil est marqué : officiel, repère (R) ou
  estimé par l'app (≈), avec la règle et les sources.
- **Montre COROS** (Réglages › Montre) : connexion au serveur MCP officiel de COROS, import des
  activités en séances, chaque mode natif gardant son type (course, trail, marche, rando, vélo,
  natation, muscu, cardio, aviron, corde, boxe, sports co et raquette, ski, ski de fond, kayak,
  yoga…), qui comptent pour le score, Ruck Me, les muscles et le cardio. Récupération, VO2max et FC de repos sur l'accueil. Synchro à l'ouverture
  (toutes les 6 h au plus) ou à la demande. Lecture seule. Voir « COROS » plus bas.
- **Programme sélection** (Prêt ? › Programme) : programme débutant de 12 semaines, 3 séances par semaine
  (jambes et cardio, haut du corps, fractionné et navettes), version homme (tractions) ou femme (tirage
  poulie haute), échauffement et retour au calme, bilans des 3 épreuves en semaines 1, 6 et 12 avec
  progression depuis le départ. Chaque séance faite s'enregistre avec ses efforts (score, Ruck Me, muscles).
- **Routine pompes** (accueil) : 25 pompes le matin et 25 le soir (nombre et heures réglables). Une activité
  Force de moins de 20 minutes sur la COROS valide le créneau à la synchro (avant midi = matin, après 16 h =
  soir, répétitions reprises si la montre les a comptées) ; sinon bouton « J'ai fait ». Rappels matin et
  soir, sautés si le créneau est fait. Série de jours complets, +50 $ sur Ruck Me par journée complète.
- **Notifications** (Réglages › Notifications), toutes au même endroit : rappel du jour, routine pompes
  matin et soir, séance du programme (jours et heure au choix), objectif de la semaine (seulement s'il
  manque des séances). Chacune est sautée si c'est déjà fait, ouvre la bonne page au toucher et a son
  propre canal Android. Autorisation, notification d'essai et accès aux réglages Android depuis l'app.

## Nouveautés v2
- **Minuteur** (icône chrono sur l'accueil, ou depuis un exercice) : intervalles avec bips, tenue (gainage, Killy),
  repos, et bande-son Luc Léger générée par l'app (palier 1 à 8,5 km/h, +0,5 km/h par palier d'environ 1 min),
  résultat enregistré dans les tests. Écran gardé allumé.
- **COROS en arrière-plan** : synchro toutes les 4 h environ, notification « nouvelles activités », import à l'ouverture.
  Jeton chiffré par le coffre Android, connexion dans un onglet intégré.
- **Programme** : niveau intermédiaire, version allégée proposée quand la récupération COROS est basse,
  jours d'entraînement, rapport de progression imprimable en PDF.
- **Widget** d'écran d'accueil : routine pompes (touche Matin ou Soir pour valider), semaine, prochaine séance.
- **Données** : copie de secours dans l'app (sauvegarde Android) et fichier hebdomadaire dans Téléchargements/Ruck365.
- **Confort** : présentation au premier lancement (revoir dans Réglages), recherche dans le journal,
  filtres COROS et Programme, défis de la semaine dans Ruck Me (+200 $ chacun).
- **Android 13-15** : geste retour prédictif, taille de police du téléphone respectée (jusqu'à 130 %).

## Nouveautés v2.1
- **Programmes par sélection** : en plus des 3 séances, une 4e séance « spécifique » selon l'objectif choisi
  (marche chargée jusqu'à 15 km à 15 kg, 8 km, course chronométrée 3 000 / 2 400 m, natation et apnée), en rotation,
  avec semaine d'allègement et test en semaine 12. Les bilans ajoutent les épreuves de la sélection.
- **Séance de course envoyée sur la montre (essai)** : footing, fractionné, navettes, tempo et intervalles partent
  dans le calendrier COROS via `createScheduledWorkout`. Le format de séance n'étant pas publié, l'app lit son schéma
  sur le serveur et le remplit ; si la montre refuse, le journal technique contient le schéma et la réponse.
- **Ruck 24 intégré** : chaque porte de l'Avent reprend les étapes et conseils de Ruck 24, les tests des jours 1 et 24
  (pompes, tractions strictes, élastique) avec comparaison, et une notification quotidienne du 1er au 24 décembre.
  L'app Ruck 24 séparée n'est plus nécessaire.

## Obtenir l'APK
1. **Android Studio** : File › Open sur ce dossier, puis Build › Build App Bundle(s) / APK(s) › Build APK(s).
   L'APK est dans `app/build/outputs/apk/debug/`.
2. **GitHub** : pousse ce dossier sur un dépôt ; le workflow `.github/workflows/build-apk.yml`
   compile seul. Onglet Actions › dernier run › artefact `ruck365-apk`.

Identifiant `fr.ruck365.app` : elle s'installe à côté de Ruck 24 sans la remplacer.

Signature : depuis la v2, toutes les versions sont signées avec la même clé (`app/ruck365-stable.jks`, publique),
donc chaque nouvelle version s'installe par-dessus la précédente. Pour Google Play, le fichier AAB est signé avec ta clé d'envoi
privée, fournie par les secrets GitHub `RUCK_UPLOAD_KEYSTORE_B64`, `RUCK_UPLOAD_STORE_PASS`, `RUCK_UPLOAD_KEY_ALIAS`,
`RUCK_UPLOAD_KEY_PASS` (voir le tuto de publication).

## COROS
COROS ouvre son serveur MCP aux apps sans demande d'accès (« Build on COROS MCP » : OAuth 2.0, un
seul utilisateur, ses propres données). L'app fait tout côté Java (`Coros.java`, `CorosCore.java`) :
découverte OAuth, enregistrement automatique du client, connexion PKCE dans le navigateur, retour sur
`fr.ruck365.app://oauth/coros` (repli sur `http://127.0.0.1:47365/coros` si COROS refuse ce schéma),
rafraîchissement du jeton, appels MCP (`querySportRecords`, `queryRecoveryStatus`,
`queryFitnessAssessmentOverview`, `queryRestingHeartRate`). Le jeton est rangé dans les préférences
privées de l'app et n'est jamais passé à la WebView.

Non testé sur un vrai compte COROS : le flux complet a été vérifié contre un faux serveur qui suit
les mêmes normes. Si la synchro coince, Réglages › Montre › COROS › Journal technique donne un
rapport sans mot de passe ni jeton, à copier pour corriger la conversion.

## Barèmes : à lire
Les seuils sont dans `app/src/main/assets/index.html` (`PROFILES` et `CCPG`), chacun avec sa source.
L'armée de Terre ne publie pas de barème complet pour la sélection des soldats : l'app le dit et
utilise des repères. Vérifie toujours auprès de ton CIRFA avant une sélection.

Police : Space Grotesk, licence SIL OFL 1.1. Illustrations et mascotte (SVG) dans `design/illustrations/`.

Charte commune : violet de marque pour les actions, vert / orange / rouge pour les verdicts, Space Grotesk seule, illustrations plates uniquement dans les états vides.
