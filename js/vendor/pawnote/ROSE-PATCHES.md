# Pawnote dans Rose

Ce dossier contient le code source **officiel** de [Pawnote](https://github.com/LiterateInk/Pawnote.js)
1.6.2 (GPL-3.0, voir LICENSE.md), extrait de sa source map npm, avec ces modifications
pour Pronote 2026 (repérées par `[Rose]` dans le code) :

1. `src/api/session-information.ts` : la page de Pronote 2026 écrit `Start ({...});} catch`
   au lieu de `Start ({...})} catch`. L'objet est maintenant lu en cherchant l'accolade fermante.
2. `src/api/helpers/login.ts` :
   - nouveau calcul du « challenge » : le challenge est chiffré en AES-CBC avec
     clé = MD5(clé intermédiaire) et IV = MD5(IV de session), puis encodé en hexadécimal
     (vérifié dans `mobileeleve.js` de Pronote 2026.2.9, `getNouveauChallenge`) ;
   - clé intermédiaire : identifiant en minuscules + SHA256, encodée en UTF-8.
3. Fichiers recréés (absents de la source map car sans code) : `models/index.ts`,
   `models/errors/index.ts`, `models/login-kind.ts`, `api/index.ts`, plus `rose-entry.ts`.

Testé le 18/12/2026 sur le serveur de démo Pronote 2026.2.9 : connexion et devoirs OK.
La reconnexion par jeton est refusée par le serveur de démo (comptes de démo remis à zéro) :
à vérifier avec un vrai compte.
