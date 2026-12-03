# 0037 - Dépôt direct de l'export du tableau de bord Mews (lot 45)

Date : 3 décembre 2026
Statut : demandé par le porteur du projet, phase test, données fictives. Compatible avec le gel fonctionnel (décision
0034) : pas de nouveau module, c'est l'import des KPI mensuels (lot 20) qui accepte une deuxième source ; préalable au
jalon J2 (résidence pilote réelle).

## Constat
1. Les KPI mensuels Mews sont aujourd'hui exportés résidence par résidence (environ 100 résidences, quatre rapports
   chacune) puis recopiés dans le modèle Excel du catalogue.
2. Mews Business Intelligence Pro permet un tableau de bord multi-propriétés (une ligne par résidence et par mois) et
   son export Excel, manuel ou programmé (par exemple le 4 de chaque mois, période « mois dernier »).
3. La connexion directe à Mews (API) reste différée (cahier des charges, A5).

## Décision
1. **Données externes accepte l'export Excel du tableau de bord Mews tel quel**, à côté du modèle du catalogue. Même
   aperçu, mêmes contrôles de signe, même enregistrement (`mesures_importees`) et même historique (`depots_kpi`).
2. **Reconnaissance** : onglet « Export info » et au moins une feuille dont la première cellule est « Property name ».
   Un consolidé KPI (lot 19) ou un autre fichier reste refusé.
3. **Rattachement** par le code placé avant le tiret du nom Mews (« ACY - Comfort Aparthotel… » → `ACY`), cherché
   dans l'ordre : code Mews de la fiche Société (`residences.code_mews`), codes des autres outils libellés « Mews »,
   autres codes (lot 31), dossier et code de la résidence. Une résidence de l'export sans correspondance n'arrête pas le
   dépôt (l'export couvre tout le parc) : elle est listée dans les points d'attention.
4. **Colonnes reconnues par leur intitulé** (`MEWS_BI_COLONNES` du gabarit), jamais par leur position. Une colonne
   inconnue est ignorée et signalée ; une colonne attendue absente est signalée ; un doublon ou l'absence de la colonne
   du mois refuse le dépôt.

   | Colonne Mews (intitulé) | Données du catalogue |
   |---|---|
   | Total spaces | `LN_DISPO_HOT` (+ `LN_DISPONIBLES`*) ; `LOTS_HOT` = capacité / jours du mois |
   | … Occupied | `LN_VENDUES_HOT` (+ `LN_VENDUES`*) |
   | … classification name: Accommodation | `CA_MEWS_HEB_HOT` |
   | Total operating revenue (sans Accommodation, FoodAndBeverage, Wellness) | `CA_MEWS_HOTELIER` (+ `CA_MEWS_TOTAL`*) |
   | … classification name: FoodAndBeverage | `CA_MEWS_FB` (à créer dans Paramètres KPI pour l'importer) |
   | … classification name: Wellness | `CA_MEWS_SPA` |
   | Guests present … | `NUITEES_CLIENTS` |
   | Nombre de Reservation ID … | `NB_SEJOURS` |

   \* Les chiffres Mews sont hôteliers. Les totaux de la résidence ne sont alimentés que si son modèle de suivi n'a
   pas d'autre activité (Tourisme, Étudiants). Pour Seniors et Mixte, les totaux restent saisis dans le modèle du
   catalogue (activité seniors hors Mews). Une donnée que le modèle ne suit pas est ignorée et comptée.
5. **Montants** arrondis au centime ; quantités négatives écartées (règle du catalogue).
6. **Contrôles** (points d'attention, sans blocage) : aucune nuitée vendue malgré une capacité, nuitées supérieures à
   la capacité, CA hébergement supérieur au CA total, résidence absente de l'onglet des réservations, période de
   l'export.

## Définitions retenues dans Mews (vérifiées sur deux résidences, novembre 2026)
- CA HT hors taxes de séjour et hors dépôts de garantie (classification « ExternalRevenue » exclue) : exact à l'euro,
  sauf la taxe de séjour mal rattachée à la catégorie Hébergement dans certaines résidences (à corriger dans le
  paramétrage Mews avec les comptables ; impossible à isoler dans le BI).
- Nuitées vendues = « Occupied » (occupation des espaces) : écart < 0,6 % avec le rapport Disponibilité.
  « Room nights » et « Number of occupied rooms » sont faux sur les longs séjours et ne doivent pas être utilisés.
- Clients et réservations : indicateurs de tendance (écart jusqu'à ±5 % avec les rapports Mews, qui ne concordent pas
  entre eux).

## Conséquences
- `interface/gabarit.html` (bloc « Lot 45 ») et `index.html` régénéré.
- `tests/test_lot45_page.py` (3 tests, données fictives).
- Mise en route et composition du tableau Mews : `docs/lot45_mise_en_route.md`.
- Limites : PDJ et restaurant non séparés (classification Mews commune) ; lots seniors et CA SAP hors Mews ; résidences
  absentes de Mews (seniors) non couvertes ; l'onglet des réservations dépend de filtres Mews (voir la mise en route).
