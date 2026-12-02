# Module Budget : règles (lot 41, décision 0033)

Référence des calculs : `zenitude/budget/calcul.py` ; la page (`interface/gabarit.html`, fonctions `bu…`) applique les
mêmes règles (`tests/test_lot41_page.py` compare les deux). Base : `migrations/024_budget.sql`.

## Grain et conventions
- Budget par société (dossier Pennylane) × compte × mois. Groupes (régions, RM, segments) : consolidations calculées.
- Montants en centimes, sens naturel (charge et produit positifs). Taux en points de base. Arrondi demi-centime loin
  de zéro, une fois par montant. Le compte de résultat budgété applique les lignes du CR de gestion (`LIGNES_EBITDA`)
  et la même règle de classement des comptes que les tableaux de bord.
- Exercice budgété d'une société : son exercice (lu dans les imports Pennylane) qui commence dans les 12 mois à partir
  du mois de départ de la campagne ; à défaut, le dernier exercice connu prolongé d'années de 12 mois.

## Pré-remplissage à l'ouverture
- Base : pour chaque mois budgété M, réel retraité (vue ajustée : ajustements et lissages) de M-12 s'il est importé,
  sinon de M-24. Classes 6 et 7. La base de chaque compte est figée dans la ligne (paramètres) : origine traçable.
- Modes par défaut : reconduction indexée (saisonnalité du réel N-1, ou linéaire au choix) ; CA d'hébergement du compte
  principal en driver (unités disponibles × occupation × prix moyen, tirés des KPI N-1) ; charges variables en driver
  (unités vendues budgétées × coût unitaire N-1, indexé) ; masse salariale par l'onglet RH (DSN si disponible, sinon
  comptabilité N-1 : salaires moyens, taux de charges réel) ; loyers = loyer officiel du module loyers ; FEES = paramétrage
  officiel appliqué au CA budgété. Comptes remplacés par un module : salaires et charges (racines 641 et 645 par défaut),
  bloc Loyers, bloc Siège.
- Référence N-1 d'une ligne : total de sa base. Commentaire obligatoire (saisie) au-delà du seuil d'écart.

## Hypothèses
Niveaux société > région ou groupe de résidences (le plus petit groupe d'abord) > groupe. Dans un niveau : mois d'effet
le plus récent ≤ M. Statuts retenus : travail et validée ; une hypothèse proposée par un service n'entre qu'après
validation par le CDG. Codes : `INFL_<ligne du CR>` puis lignes parentes puis `INFL_CHARGES` (charges) ;
`INDEX_<ligne>` puis `INDEX_PRODUITS` (produits reconduits) ; `REVALO_SAL` ; `TAUX_CHARGES_SOC` (sans réel) ;
`INDEX_LOYERS` ; `FEES_<RUBRIQUE>` (remplace le taux paramétré, signalé par le contrôle C6).

## Formules
- Reconduction : base(M) × (1 + taux(M)) ; linéaire : total indexé réparti à parts égales (cumul arrondi).
- CA driver : unités × occupation(pb) × prix ÷ 10 000. Unités vendues : unités × occupation ÷ 10 000.
- Charges variables : (base N-1 × volume(M) ÷ volume N-1) × (1 + taux(M)).
- Masse salariale : ETP × salaire × (1 + revalorisation) ; charges = salaire arrondi × taux de charges.
- Volume × prix unitaire ; saisie ; répartition d'un total annuel (saisonnalité N-1, actuelle ou linéaire).

## Contrôles avant validation
C1 bloc obligatoire non déposé (bloquant, vérifié aussi par la base) ; C2 variation au-delà du seuil sans commentaire ;
C3 charges variables qui progressent plus vite que les unités vendues (points) ; C4 occupation ou prix moyen hors de
l'historique de la résidence (tolérance) ; C5 masse salariale / CA loin de la médiane des sociétés de même activité
(au moins 3) ; C6 loyers ou FEES différents des paramètres officiels ; C7 montants calculés à recalculer.

## Workflow et droits (base)
Ouverture (CDG) → contributions RM, RH, DS en parallèle (blocs du rôle) → revue DR → arbitrage CDG → proposée →
validation direction → clôture CDG. Le CDG (administrateurs et rôle « cdg ») saisit tout bloc à toute étape avant
proposition, force un service en retard (motif), rouvre un budget validé (motif) : nouvelle version copiée, l'ancienne
reste la référence jusqu'à la validation de la nouvelle, puis passe « révisée ». Interdits garantis par la base :
version figée hors travail, aucune suppression de version, contribution, arbitrage ou journal, saisie hors parc ou hors
blocs, une seule version validée par société et campagne, validation impossible avec un bloc obligatoire vide.
