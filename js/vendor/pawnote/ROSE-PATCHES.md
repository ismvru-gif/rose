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
4. Ajoutés le 18/12/2026 pour les notes, bulletins, vie scolaire, actualités, cantine, messagerie et cahier de textes :
   - `src/decoders/gradebook.ts` : `SurMatiere`, `MoyenneSup`, `MoyenneInf`, `ListeAppreciations` et
     `ObjetListeAppreciations` peuvent manquer selon les réglages de l'établissement (le bulletin entier plantait) ;
   - `src/decoders/news.ts` et `news-item.ts` : `listeCategories` s'appelle `listeNatures` en 2026, et
     `categorie` peut s'appeler `nature` ;
   - `src/api/index.ts` : export de `gradebookPDF` (utilisé par le décodeur du bulletin) ;
   - `src/rose-entry.ts` : exports des fonctions utilisées.
   Testé sur le serveur de démo : notes, bulletin du trimestre 1 et son PDF, compétences, absences, emploi du
   temps, cantine, messagerie, cahier de textes. Actualités : liste vide sur la démo (format non vérifié avec
   une vraie actualité).
5. Reconnexion par jeton, le 26/12/2026 (fin des déconnexions incessantes) :
   - `src/api/private/identify.ts` et `src/api/helpers/login.ts` : Pronote 2026 attend aussi le jeton dans le champ
     `loginTokenSAV` de l'identification. Sans lui, la reconnexion est refusée. Même correction que Pawnote-LTS
     (utilisé par Papillon) le 01/09/2026. Si le serveur refuse quand même, un seul second essai est fait avec le
     champ vide (`plainToken`), comme les versions plus anciennes de Pronote ;
   - `src/api/helpers/login.ts`, `LoginHooks` : `onTokenIssued` transmet le nouveau jeton à l'app dès que Pronote le
     donne, avant toute autre requête. Un jeton ne sert qu'une fois : si l'app était coupée juste après, le nouveau
     était perdu et l'ancien ne valait plus rien. `onAuthenticationSent` dit que l'ancien jeton vient d'être utilisé.
   Essais : `node test/token-test.mjs` (jeton transmis même si la connexion est coupée juste après). Le serveur de
   démo refuse la reconnexion par jeton, avec ou sans la correction : elle ne se vérifie qu'avec un vrai compte.
