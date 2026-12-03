# Lot 46 - Mise en route : seniors et petit-déjeuner depuis Mews

## 1. Déposer le lot sur GitHub
Remplacer les fichiers de l'archive dans le dépôt (mêmes chemins) : `index.html`, `interface/gabarit.html`,
`CLAUDE.md`, `tests/test_lot45_page.py`, `tests/test_lot46_page.py`, `docs/decisions/0038-seniors-et-pdj-depuis-mews.md`,
`docs/lot46_mise_en_route.md`. Aucune migration de base.

## 2. Tableau Mews « Test KPI - CDG » (déjà modifié et enregistré le 3 décembre 2026)
Métriques ajoutées à la visualisation « Test KPI - CDG » :

| Métrique (nom affiché) | Métrique Mews | Filtre de la métrique (Accounting category name) |
|---|---|---|
| Capacity GLS | Capacity GLS | — |
| Occupied in GLS | Occupied in GLS | — |
| CA hebergement seniors | Total operating revenue | HEBERGEMENT - SENIOR, HEBERGEMENT CS - SENIOR (×3), REMISE - SENIOR (×2) |
| CA restauration seniors | Total operating revenue | RESTAURATION FAMILLE / RESIDENT / SALARIE - SENIOR, PETIT DEJEUNER - SENIOR |
| CA autres seniors | Total operating revenue | FRAIS DE DOSSIER, HONORAIRE DOSSIERS, JETON LAVERIE, REPARATION LOCATIVE - SENIOR, Téléassistance Senior |
| CA PDJ hotel | Total operating revenue | Petit-déjeuner, Petit-déjeuner UE, Petit-déjeuner enfant, Petit-déjeuner exonéré |
| PDJ servis hotel | Product volume | mêmes catégories que « CA PDJ hotel » |
| Clients presents seniors | Guests present by age category | Space category name : les 17 catégories contenant « GLS » |

Visualisation « Test KPI - CDG - Reservations » : métrique **Reservations seniors** (nombre de Reservation ID, filtre
Space category name = les 17 catégories « GLS »). Le logiciel retire clients et réservations seniors des totaux.

Ne pas renommer ces métriques. Une nouvelle catégorie comptable senior, ou une nouvelle catégorie d'espace GLS, créée
dans Mews doit être ajoutée au filtre des métriques concernées.

## 3. Logiciel
Dans **Paramètres KPI**, vérifier que les données suivies par les modèles Seniors et Mixte sont actives :
`LOTS_SEN`, `LOTS_SEN_OCC`, `NUITEES_SEN`, `LN_DISPO_SEN`, `CA_MEWS_HEB_SEN`, `CA_RESTO_SEN`, `COUVERTS_PDJ`,
`CA_MEWS_PDJ`, `CA_MEWS_RESTO`. `CA_MEWS_FB` reste à créer en « Nouvelle donnée » si ce n'est pas fait (lot 45).

## 4. Chaque mois
1. Mews : ouvrir « Test KPI - CDG », exporter en Excel (toutes les résidences, le mois dernier).
2. Logiciel : **Données externes**, déposer l'export tel quel, lire l'aperçu, **Importer**.
3. Le CA SAP (XIMI) reste à déposer avec le modèle du catalogue.

## 5. Points connus
- Une capacité seniors inférieure aux nuitées seniors est signalée : vérifier les catégories d'espace GLS de la
  résidence dans Mews.
- Téléassistance Senior est classée en « autres seniors » : à confirmer avec les comptables.
