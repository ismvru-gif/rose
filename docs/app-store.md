# Rose sur l'App Store : tout ce qu'il faut remplir

Tout se remplit dans App Store Connect › Apps › Rose. Les textes ci-dessous respectent déjà les limites
de caractères d'Apple : il suffit de les copier.

## 1. Informations sur l'app (menu de gauche › Informations sur l'app)

| Champ | À mettre |
|---|---|
| Sous-titre (30 caractères max) | `Devoirs, notes et révisions` |
| Catégorie principale | Éducation |
| Catégorie secondaire | Productivité |
| Droits sur le contenu | **Oui**, l'app affiche du contenu de tiers (les données Pronote de l'élève), puis confirme que tu as le droit de l'afficher |
| Classification par âge | Voir la partie 5 |

## 2. Prix et disponibilité

- Prix : **Gratuit**.
- Pays : tous, ou seulement la France et les pays où Pronote est utilisé (Belgique, Maroc, Espagne…).
- Statut de commerçant dans l'UE (DSA) : Rose est gratuite, sans pub ni achat : tu peux te déclarer
  **non commerçant**. Si tu te déclares commerçant, ton adresse et ton téléphone deviennent publics.

## 3. Confidentialité de l'app

- URL de la politique : `https://github.com/ismvru-gif/rose/blob/main/PRIVACY.md`
- Collecte de données : **« Non, nous ne collectons pas de données »**.
  Pourquoi c'est exact : les données Pronote vont directement de l'iPhone à l'école ; le cours envoyé
  à l'IA en ligne est traité sur le moment puis oublié (rien n'est enregistré), et seulement si l'élève
  l'a autorisé. Pour Apple, ce n'est pas une « collecte ».

## Mise à jour 1.1 (26 décembre 2026)

App Store Connect › Rose › « + » à côté de iOS App › version **1.1**. Même fiche, même lien.

**Nouveautés de cette version** :

> Rose à ton style, et des widgets !
>
> • Widgets : emploi du temps, questions à réviser et rappels d'évals, en petit, moyen ou grand. Tu réponds aux questions sans ouvrir l'app.
> • Personnalisation : couleur, thème clair ou sombre, fond, écriture, logo, matières (nom, couleur, emoji), onglets.
> • Nouvel onglet Réviser : donne ton cours, Rose en fait une fiche, un quiz, des cartes, une carte mentale et un résumé audio. Elle te repose ensuite les questions au bon moment.
> • Connexion à Pronote refaite pour ne plus te déconnecter sans arrêt. Si Rose te demande de te reconnecter après la mise à jour, scanne un QR code une dernière fois.
> • « Rattrapage » est reconnu comme une éval.
> • Emploi du temps à la semaine.

## 4. Page de la version 1.0 (menu de gauche › iOS App › 1.0)

**Texte promotionnel** (170 caractères max) :

> Tes devoirs, tes notes et tes contrôles au même endroit, avec des rappels la veille. Et pour réviser : fiches, quiz et cartes mémoire tirés de ton cours.

**Description** :

> Rose réunit ta vie scolaire dans une app simple, en noir et rose, ou à tes couleurs.
>
> TES DEVOIRS ET TES CONTRÔLES
> • Tous tes devoirs, récupérés automatiquement.
> • Les contrôles repérés tout seuls (DS, interro, éval, QCM, rattrapage…), avec un badge ÉVAL. Tu peux corriger à la main.
> • Des rappels : la veille au soir et le matin d'une éval, la veille pour tes devoirs.
> • Tout peut s'ajouter dans ton app Calendrier.
>
> TES NOTES ET TA VIE SCOLAIRE
> • Notes, moyennes et bulletins.
> • Emploi du temps, vie scolaire, messagerie, actualités et menus de la cantine.
>
> RÉVISER AVEC TON COURS
> • Ajoute ton cours : texte, PDF, photos, audio ou vidéo.
> • Rose en tire une fiche de révision, un quiz (jusqu'à 60 questions), des cartes mémoire, une carte mentale ou un résumé audio.
> • Tu choisis le nombre, la difficulté et la langue.
> • Tout est préparé sur ton iPhone par Apple Intelligence, ou, si tu l'autorises, par une IA en ligne qui ne garde rien.
>
> • Chaque jour, Rose te repose les questions que tu oublies.
>
> TES WIDGETS
> • Emploi du temps, questions à réviser, rappels d'évals : en petit, moyen ou grand, et sur l'écran verrouillé.
> • Tu réponds aux questions sans ouvrir l'app. Jamais de notes affichées.
>
> TON STYLE
> • Couleur, thème clair ou sombre, fond, police, logo, emoji et couleur de chaque matière, onglets.
>
> TA VIE PRIVÉE
> • Pas de compte, pas de pub, pas de suivi.
> • Ta connexion reste dans le trousseau de ton iPhone.
> • Rose est un logiciel libre : son code est public.
>
> Rose est une application non officielle. Elle n'est pas affiliée à Index Éducation, éditeur de Pronote. Pour te connecter, il te faut un compte Pronote fourni par ton établissement.

**Mots-clés** (100 caractères max, sans espace après les virgules) :

> devoirs,notes,bulletin,emploi du temps,collège,lycée,révisions,quiz,fiches,cartes mémoire,brevet

**URL d'assistance** : `https://github.com/ismvru-gif/rose/issues`

**Copyright** : `2026` suivi de ton nom.

**Captures d'écran** : iPhone 6,9 pouces (1320 × 2868), de 3 à 10 images. Elles sont dans
`docs/captures/` une fois prêtes.

**Build** : choisis le dernier build envoyé par GitHub (TestFlight).

## 5. Classification par âge

Réponds au questionnaire honnêtement :
- Violence, sexe, grossièretés, horreur, drogues, jeux d'argent, sujets médicaux : **Aucun**.
- Accès libre au web : **Non**.
- Contenu créé par les utilisateurs : **Non**.
- Messagerie ou discussion : **Oui** (messagerie Pronote avec l'établissement).
- Publicité : **Non**.
- Contrôle parental et vérification d'âge : **Non**.

## 6. Informations pour la vérification d'Apple

- Connexion requise : **Oui**
- Identifiant : `demonstration`
- Mot de passe : `pronotevs`
- Notes (en anglais, pour l'équipe d'Apple) :

> Rose is an unofficial client for Pronote, the school software used by most French middle and high schools. It has no server and no account of its own: it connects directly from the iPhone to the school's Pronote server.
>
> To sign in: tap "Connecter", choose the username/password method and enter the address of the public demo server published by Index Éducation, https://demo.index-education.net/pronote/, with the username "demonstration" and the password "pronotevs".
>
> Revision tools (Notebook › add a course › Réviser): before any course text is sent to the optional online AI (Cloudflare Workers AI, no data stored), the app asks for the user's explicit permission. If the user declines, everything runs on device with Apple Intelligence (FoundationModels). The choice can be changed in Settings › Réviser.
>
> Rose is free software under the GNU GPL v3: https://github.com/ismvru-gif/rose

- Coordonnées : ton prénom, ton nom, ton téléphone et ton e-mail (seulement pour Apple, pas publiés).

## 7. Envoyer

En haut de la page de la version : **Ajouter pour vérification**, puis **Envoyer pour vérification**.
Apple répond en général en 1 à 3 jours.

## Risque à connaître

Apple peut demander la preuve que Rose a le droit d'utiliser Pronote (règle 5.2.2 sur les services
de tiers). Rose fait comme le site de Pronote, sans contourner de protection, mais Index Éducation
n'a pas donné d'accord écrit. Si Apple refuse pour cette raison, la réponse est d'expliquer que
l'élève se connecte à son propre compte, comme dans un navigateur, ou de demander un accord à
Index Éducation.
