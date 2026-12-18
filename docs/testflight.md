# Rose sur TestFlight : ce qu'il reste à faire

Le fichier à envoyer est prêt : `~/Downloads/rose-envoi/Rose.ipa` (version 1.0, build 1, signé pour l'App Store,
équipe MZ6HZ7BC4R). Il ne peut être envoyé qu'une fois la fiche créée dans App Store Connect.

## 1. Rendre le dépôt GitHub public (obligatoire : licence GPL-3)

1. Copie d'abord dans le dépôt les fichiers modifiés de `~/Downloads/rose-main`, puis pousse-les :
   `LICENSE.md`, `PRIVACY.md`, `README.md`, `docs/`, `Rose/`, `js/`. Ne pousse pas `js/node_modules`.
2. Sur GitHub : dépôt `rose` › Settings › General › tout en bas « Danger Zone » › **Change visibility › Public**.
3. Vérifie qu'aucun mot de passe ni jeton n'est dans l'historique avant de passer en public.

Adresse de la politique de confidentialité ensuite :
`https://github.com/ismvru-gif/rose/blob/main/PRIVACY.md`

## 2. Créer la fiche dans App Store Connect

appstoreconnect.apple.com › Apps › **+ › Nouvelle app** :

| Champ | Valeur |
|---|---|
| Plateformes | iOS |
| Nom | « Rose » est sûrement déjà pris : essaie **Rose – Devoirs et notes** |
| Langue principale | Français (France) |
| Identifiant de lot | `com.ismvrugif.rose` |
| SKU | `ROSE001` |
| Accès utilisateur | Accès complet |

Puis, dans la fiche :
- **Confidentialité de l'app** › URL de la politique (voir plus haut) › Collecte de données : **« Non, nous ne collectons pas de données »**.
- **Classification par âge** : tout à « Non » → 4+.
- **Catégorie** : Éducation.
- **Prix** : gratuit.

## 3. Envoyer le fichier

Une fois la fiche créée, dis-le à Claude : il envoie `Rose.ipa` avec Xcode. Sinon, à la main : app **Transporter** du Mac
(gratuite sur le Mac App Store) › glisser `Rose.ipa` › Livrer. Apple traite le build en 10 à 30 minutes.
Chiffrement : déjà déclaré « non » dans l'app, aucune question.

## 4. TestFlight

Onglet **TestFlight** de la fiche :

**Informations de test** (demandées pour les testeurs externes) :
- E-mail de retour : ton adresse.
- Description de la bêta :
  > Rose affiche tes devoirs, notes, moyennes, bulletins, emploi du temps, vie scolaire, messagerie et menus de la cantine Pronote, avec des rappels pour les évaluations. Connexion par QR code Pronote ou par identifiant. Application non officielle, sans serveur : tout reste sur ton iPhone.
- Ce qu'il faut tester :
  > Connexion à ton Pronote, affichage des notes et des bulletins, détection des évaluations (DS, contrôles), rappels et ajout au Calendrier.

**Informations pour la vérification d'Apple** (connexion requise : oui) :
- Identifiant : `demonstration`
- Mot de passe : `pronotevs`
- Notes :
  > Rose is an unofficial Pronote client (French school software). To sign in, tap "Connecter", choose the username/password method and use the public Pronote demo server published by Index Éducation: https://demo.index-education.net/pronote/ with username "demonstration" and password "pronotevs". The app has no server: it connects directly to the school's Pronote server. Open source under GPL-3: https://github.com/ismvru-gif/rose

**Testeurs :**
- Toi et ton équipe (testeurs internes) : immédiat, sans vérification.
- Tes amis : **Groupe externe › + › Activer le lien public**. Le premier build passe par une vérification d'Apple
  (souvent moins de 24 h). Ensuite tu partages le lien ; ils installent TestFlight puis Rose.
- Un build TestFlight expire au bout de 90 jours : il faudra en envoyer un nouveau (augmenter le numéro de build).

## Pour les prochaines versions

Augmenter `CURRENT_PROJECT_VERSION` (build) à chaque envoi, et `MARKETING_VERSION` (1.1, 1.2…) pour une nouvelle version.
