# Lots des résidences : règles (lot 43)

Référence : `zenitude/lots/calcul.py`. La page refait le même calcul (`lotsSerie`, `lotsControler`) ; la base
applique les mêmes contrôles (migration 025, `controle_lots_situation`).

## Situation
Une situation = une résidence (dossier), un mois d'effet (AAAA-MM), des lignes, un commentaire.
Elle vaut à partir de son mois d'effet et jusqu'au mois précédant la situation suivante.
Une seule situation par résidence et par mois d'effet.

| Champ d'une ligne | Règle |
| --- | --- |
| Typologie | code actif de la liste des typologies |
| Statut | `gestion` (en gestion), `ferme` (fermé), `hors_gestion` (hors gestion) |
| Motif | vide pour « en gestion » ; sinon vide ou un motif actif autorisé pour ce statut |
| Nombre | entier de 1 à 100 000 |

Deux lignes ne peuvent pas avoir la même typologie, le même statut et le même motif. 200 lignes au plus.

## Calculs
- Lots d'un mois = lignes de la situation en vigueur ; total = en gestion + fermés + hors gestion.
- Avant la première situation : non renseigné (`null`), jamais 0.
- Groupe : somme des résidences renseignées ; le nombre de résidences non renseignées est affiché.
- Capacité théorique d'un mois = lots en gestion × nombre de jours du mois. Comparée à la donnée KPI
  `LN_DISPONIBLES` (« Capacité totale ») ; écart signalé au-delà de 1 %.

## Droits
Lecture : personnes ayant la résidence dans leur parc. Saisie et modification : administrateurs et collaborateurs
sur leur parc. Suppression d'une situation, typologies et motifs : administrateurs. Toute écriture est tracée
(`lots_journal`).
