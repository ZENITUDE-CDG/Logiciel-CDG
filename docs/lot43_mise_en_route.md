# Lot 43 - Période unique et lots des résidences (décision 0035)

## 1. GitHub
Déposer le contenu de l'archive à la racine du dépôt en gardant les dossiers (nouveaux : `zenitude/lots/`,
`tests/lot43/`), puis **Commit changes**. Vérifier la coche verte de « Tests et publication » dans **Actions**.
Si le lot 42 n'a pas encore été déposé, cette archive le contient aussi.

## 2. Supabase : migration 025
**SQL Editor** : coller tout `migrations/025_lots.sql`, **Run** (« Success. No rows returned »). Rejouable. La base n'est
pas remise à zéro. Sans la migration, le bloc Lots affiche « pas encore installé sur la base (migration 025) ».

## 3. Essai
1. Choisir une résidence, **Administrer > Résidences et sociétés** : le bloc **Lots** est en tête.
2. **Nouvelle situation** : mois de départ, une ligne par typologie et statut (ex. T1 en gestion 44 ; T1 fermé,
   motif Travaux, 6), commentaire, **Enregistrer**.
3. Plus tard, quand quelque chose change (fin des travaux, lots sortis en fin de bail) : **Nouvelle situation** à partir
   du mois du changement. Les lignes reprennent la situation en vigueur : ne modifier que ce qui a bougé.
4. **Typologies et motifs** (administrateurs) : ajouter une typologie (ex. Duplex) ou un motif (ex. Sinistre),
   renommer, réordonner, désactiver.
5. Sur un groupe : somme du parc et tableau par résidence (cliquer une ligne ouvre la résidence).
6. Le tableau mensuel compare la capacité théorique (lots en gestion × jours) à la capacité des KPI importés ; un écart
   de plus de 1 % est marqué ⚠ : vérifier la situation des lots ou le fichier KPI.

## 4. Finitions visuelles
Toutes les pages ont été passées en revue automatiquement (boutons alignés sur leur ligne, montants et boutons sur une
seule ligne, textes de 12 px au moins, aucune page plus large que l'écran à 1 180 px). Un défaut d'affichage repéré :
le signaler avec une capture, il sera ajouté au test `test_finitions_visuelles_sur_toutes_les_pages`.

## 5. Période
La réglette est sur toutes les pages de chiffres. Raccourcis : **Dernier mois** (rapport du mois), **Cumul de
l'exercice**, **12 derniers mois**, **Année**, **Toute la période** ; la réglette pour une période libre. Le rapport
mensuel, les FEES, les écarts au budget et l'export du modèle KPI n'ont plus de sélecteur propre.
