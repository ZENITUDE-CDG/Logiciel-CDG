# Lot 44 - mise en route (exercices, historique FEC, période)

1. **Déposer les fichiers** de l'archive dans le dépôt GitHub (mêmes chemins). Les tests tournent tout seuls (onglet
   Actions) puis les chiffres sont republiés.
2. **Base Supabase** : SQL Editor, coller `migrations/025_historique_fec.sql`, Run. Rejouable sans risque.
3. **Variable GitHub** `ZENITUDE_DERNIER_MOIS` : n'est plus lue. Si elle a été créée (Settings, Secrets and variables,
   Actions, Variables), la supprimer.
4. **Synchroniser le dossier de test** : Administrer, Import comptable, « Synchroniser » avec la fin « Sans limite ».
   La première lecture est complète (la période est plus large qu'avant).

## Ce qui change à l'écran
- Ruban : « Données à fin … » = dernier mois arrêté du périmètre (le plus ancien de ses sociétés). Le mois en cours
  n'est jamais arrêté : début décembre, le dossier de test affiche « fin novembre 2026 », décembre en projection.
- Liste des exercices (ruban, Import comptable, page Société) : tous les exercices connus, avec leur origine et
  « clôturé » ; l'exercice suivant pas encore ouvert dans Pennylane est signalé.
- Réglette : trois ans autour de la période, « ‹ Avant », « Après › », « Tout l'historique » ; choix « Détail »
  (Automatique, Mois, Trimestres, Exercices).
- Import comptable : bloc « Historique avant Pennylane (fichier FEC) ». Un fichier par exercice, dates à confirmer,
  dépôt réservé aux administrateurs, repris à la synchronisation suivante.

## Reprendre un historique (administrateur)
1. Dans l'ancien logiciel comptable, exporter le FEC de chaque exercice (fichier `SIRENFECAAAAMMJJ.txt`).
2. Choisir la société dans le ruban, ouvrir Import comptable, choisir le fichier.
3. Vérifier le contrôle (lignes, dates, total débit = total crédit) et les dates proposées de l'exercice.
4. « Déposer l'historique », puis « Synchroniser ».

Phase test : le dépôt est refusé sur une société marquée réelle (aucune donnée réelle avant la décision de la DSI).
