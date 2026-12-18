# 🌸 Rose

Petite app iPhone perso, en noir et rose, style iOS 26 (Liquid Glass) :

- **Devoirs Pronote** : récupérés automatiquement, avec un badge **ÉVAL** pour les contrôles.
  Les évals sont repérées grâce aux contrôles prévus à l'emploi du temps et aux mots-clés
  (contrôle, DS, interro, éval, test, QCM, réviser…). Tu peux corriger à la main.
- **Calendrier** : tout est ajouté dans un calendrier « Rose · Devoirs » (🎯 évals, 📚 devoirs).
- **Notifications** : éval demain (18 h) et éval aujourd'hui (7 h), devoirs du lendemain (19 h),
  nouveaux devoirs détectés en arrière-plan.
- **Carnet** : notes libres + **cartes mentales** (bulles à glisser, couleurs, zoom).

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
