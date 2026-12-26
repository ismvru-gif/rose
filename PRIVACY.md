# Politique de confidentialité de Rose

*Dernière mise à jour : 26 décembre 2026*

Rose est une application iPhone qui affiche les données Pronote d'un élève (devoirs, notes, bulletins,
emploi du temps, vie scolaire, messagerie, actualités, cantine) et propose un carnet personnel avec
des outils de révision (fiches, quiz, cartes mémoire, cartes mentales, résumés audio).

**Rose n'est pas une application officielle de Pronote et n'est pas affiliée à Index Éducation.**

## Ce que Rose collecte

Rien. Rose n'a aucun compte Rose, aucune publicité, aucun outil de statistiques et aucun suivi.
Rose ne garde aucune de tes données ailleurs que sur ton iPhone.

## Où vont tes données

- **Vers Pronote.** Rose se connecte directement depuis ton iPhone au serveur Pronote de ton
  établissement, exactement comme le site ou l'application Pronote. Tes données Pronote ne passent
  par aucun autre serveur.
- **IA en ligne pour réviser (seulement si tu l'autorises).** Quand tu prépares une fiche, un quiz,
  des cartes ou un résumé, Rose te demande d'abord ton accord. Si tu acceptes, le texte du cours que
  tu as ajouté dans le carnet, et tes réglages (nombre de questions, difficulté, langue, consigne),
  sont envoyés à une IA hébergée chez Cloudflare (service Workers AI), qui renvoie le résultat. Rien
  n'est enregistré : ni le cours, ni la réponse, ni ton identité ; Rose n'envoie ni ton nom, ni tes
  identifiants Pronote, ni tes notes. Comme pour tout site Internet, Cloudflare voit l'adresse IP
  de la connexion le temps de répondre.
  Si tu refuses, ou sans Internet, tout est préparé sur ton iPhone par Apple Intelligence. Tu peux
  changer d'avis à tout moment : Réglages de Rose › Réviser › IA en ligne pour réviser.
  N'ajoute pas d'informations personnelles dans un cours que tu fais préparer en ligne.
- **Sur ton iPhone.** Le jeton de connexion est gardé dans le trousseau de l'iPhone (avec ton identifiant et
  ton mot de passe si tu te connectes comme ça plutôt qu'avec un QR code). Les données
  affichées (devoirs, notes, bulletins…) et ton carnet sont gardés dans l'espace de Rose sur
  l'iPhone, pour s'afficher hors ligne. Ils sont effacés quand tu te déconnectes (le carnet, lui,
  reste jusqu'à ce que tu supprimes l'application).
- **Widgets.** Ils lisent un fichier préparé par Rose sur ton iPhone : tes prochains cours, tes évals et des
  questions tirées de tes cours. Ils ne se connectent à rien et n'affichent jamais tes notes. Un widget
  posé sur l'écran verrouillé se voit sans déverrouiller l'iPhone.
- **Photo de fond (si tu en choisis une).** Elle est copiée dans Rose, sur ton iPhone seulement.
- **Calendrier (si tu l'actives).** Rose ajoute tes devoirs et évaluations dans un calendrier
  « Rose · Devoirs » de l'app Calendrier. Si ton Calendrier est synchronisé avec iCloud, Apple
  le synchronise comme tes autres événements.
- **Notifications.** Les rappels sont programmés sur l'iPhone ; aucun serveur de notifications
  n'est utilisé.

## Autorisations demandées

- **Appareil photo** : seulement pour scanner le QR code de connexion Pronote. Aucune photo n'est
  enregistrée.
- **Calendrier** : seulement si tu actives l'ajout au Calendrier.
- **Photos** : seulement si tu ajoutes une image dans ton carnet, choisis une photo de fond ou scannes un QR code depuis une photo.
- **Reconnaissance vocale** : seulement pour écrire le texte d'un audio ou d'une vidéo de cours, sur
  ton iPhone.
- **Notifications** : pour les rappels d'évaluations, de devoirs et de nouvelles notes.

## Tes droits

Comme Rose ne collecte rien, il n'y a rien à demander ni à supprimer chez nous. Pour effacer les
données de Rose : Réglages de Rose › Se déconnecter, ou supprime l'application. Pour tes données
Pronote, adresse-toi à ton établissement.

## Code source

Rose est un logiciel libre sous licence GNU GPL version 3 : tout son code est public et vérifiable
dans ce dépôt.

## Contact

Pour une question, ouvre un ticket (« Issue ») sur ce dépôt GitHub.
