# 🌸 Rose

App iPhone pour les élèves, en noir et rose (ou aux couleurs que tu veux), style iOS 26 (Liquid Glass) :

- **Devoirs Pronote** : récupérés automatiquement, avec un badge **ÉVAL** pour les contrôles.
  Les évals sont repérées grâce aux contrôles prévus à l'emploi du temps et aux mots-clés
  (contrôle, DS, interro, éval, test, QCM, rattrapage, réviser…). Tu peux corriger à la main.
- **Calendrier** : tout est ajouté dans un calendrier « Rose · Devoirs » (🎯 évals, 📚 devoirs).
- **Notifications** : éval demain (18 h) et éval aujourd'hui (7 h), devoirs du lendemain (19 h),
  nouveaux devoirs détectés en arrière-plan.
- **Réviser** : ajoute ton cours (PDF, photos, YouTube, audio, texte), Rose en tire une fiche, un quiz, des cartes
  mémoire, une carte mentale et un résumé audio, puis te repose les questions au bon moment.
- **Carnet** : notes libres + **cartes mentales** (bulles à glisser, couleurs, zoom).
- **Widgets** (petit, moyen, grand, écran verrouillé) : emploi du temps, questions à réviser, rappels d'évals, ou au
  choix. Jamais de notes scolaires. Ils lisent un fichier préparé par l'app et ne se connectent pas à Pronote.
- **Personnalisation** : couleur, thème clair ou sombre, fond, écriture, logo, matières (nom, couleur, emoji), onglets.
  Idées inspirées de [Papillon](https://github.com/PapillonApp/Papillon), sans reprendre ses images ni ses polices.

Pas de serveur : Pronote est lu directement depuis l'iPhone grâce à
[Pawnote](https://github.com/LiterateInk/Pawnote.js) (open source), qui tourne dans JavaScriptCore.

## Installer sur ton iPhone (Mac + Xcode 26)

```bash
brew install xcodegen      # une seule fois
cd Rose
xcodegen generate          # crée Rose.xcodeproj
open Rose.xcodeproj
```

Dans Xcode :
1. Clique sur **Rose** (en haut à gauche) › onglet **Signing & Capabilities** › choisis ton **Team**.
2. Si Xcode râle sur l'identifiant, change `com.tonpseudo.rose` en quelque chose d'unique.
3. Branche ton iPhone, sélectionne-le en haut, puis **▶︎**.
   (Sur l'iPhone : Réglages › Confidentialité › Mode développeur, à activer la première fois.)

Pour l'avoir sans câble : **Product › Archive** puis **Distribute › TestFlight**.

## Connexion Pronote (lycée avec ENT)

1. Sur un ordi, ouvre Pronote via ton ENT.
2. Clique sur l'icône **QR code** en haut de la page.
3. Choisis un code à 4 chiffres.
4. Dans Rose : **Connecter › Scanner**, puis tape le code.

Le jeton de connexion est stocké dans le trousseau de l'iPhone, rien ne part ailleurs que vers Pronote.

## Moteur Pronote (dossier `js/`)

```bash
cd js
npm install
npm test           # construit Rose/Resources/pronote-engine.js et le teste hors ligne
npm run test:live  # teste contre le serveur de démo officiel de Pronote
```

Pawnote est inclus depuis ses sources officielles avec un correctif pour Pronote 2026 :
voir `js/vendor/pawnote/ROSE-PATCHES.md`.

## Contrôles

Voir [Tests/LISEZMOI.md](Tests/LISEZMOI.md).

## Licence et mentions

Rose est un logiciel libre distribué sous licence **GNU GPL version 3** (voir [LICENSE.md](LICENSE.md)),
la licence de [Pawnote](https://github.com/LiterateInk/Pawnote.js) qu'elle utilise. Les modifications
apportées à Pawnote sont listées dans [js/vendor/pawnote/ROSE-PATCHES.md](js/vendor/pawnote/ROSE-PATCHES.md).

Rose n'est pas une application officielle de Pronote et n'est pas affiliée à Index Éducation.
Pronote est une marque d'Index Éducation.

Confidentialité : voir [PRIVACY.md](PRIVACY.md). Rose n'a aucun serveur et ne collecte rien.
