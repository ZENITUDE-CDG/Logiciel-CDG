# 0038 - Seniors et petit-déjeuner depuis l'export Mews (lot 46)

## Contexte
Le lot 45 traitait les chiffres Mews comme hôteliers : les données seniors et le petit-déjeuner restaient à saisir
dans le modèle du catalogue. En réalité, tout vient de Mews sauf le CA SAP (XIMI).

Constats dans Mews BI Pro (décembre 2026) :
- Les lots seniors sont les catégories d'espace suffixées « GLS ». Elles n'existent que dans les résidences Quality
  (codes en « ZS », groupe « Mixtes »). Mews fournit les métriques prêtes **Capacity GLS** et **Occupied in GLS**.
- Les produits seniors ont des catégories comptables suffixées « - SENIOR » :
  - Accommodation : HEBERGEMENT - SENIOR, HEBERGEMENT CS - SENIOR (3 orthographes), REMISE - SENIOR (2) ;
  - FoodAndBeverage : RESTAURATION RESIDENT / FAMILLE / SALARIE - SENIOR, PETIT DEJEUNER - SENIOR ;
  - autres : FRAIS DE DOSSIER, HONORAIRE DOSSIERS, JETON LAVERIE, REPARATION LOCATIVE - SENIOR, Téléassistance Senior.
- Petit-déjeuner hôtelier : catégories Petit-déjeuner, Petit-déjeuner UE, Petit-déjeuner enfant et Petit-déjeuner
  exonéré. Le nombre servi = **Product volume** filtré sur ces catégories (environ 10,6 € par petit-déjeuner à Annecy).

## Décision
1. Neuf métriques sont ajoutées, renommées pour un intitulé stable à l'export. Dans « Test KPI - CDG » :
   `Capacity GLS`, `Occupied in GLS`, `CA hebergement seniors`, `CA restauration seniors`, `CA autres seniors`,
   `CA PDJ hotel`, `PDJ servis hotel`, `Clients presents seniors`. Dans « Test KPI - CDG - Reservations » :
   `Reservations seniors`. Si une métrique perd son nom, le logiciel la reconnaît encore grâce aux
   catégories comptables listées dans l'intitulé.
2. Les valeurs sont lues pour toutes les feuilles, puis ventilées **une seule fois** par résidence et par mois
   (`deriverMewsBi`) :

   | Donnée du catalogue | Calcul |
   |---|---|
   | `LN_DISPONIBLES`, `LN_VENDUES`, `CA_MEWS_TOTAL` | Total spaces, Occupied, CA total (toutes résidences) |
   | `LN_DISPO_SEN`, `NUITEES_SEN` | Capacity GLS, Occupied in GLS |
   | `LOTS_SEN`, `LOTS_SEN_OCC` | Capacity GLS / jours, Occupied in GLS / jours |
   | `LN_DISPO_HOT`, `LOTS_HOT` | Total spaces − Capacity GLS ; ÷ jours pour les lots |
   | `LN_VENDUES_HOT` | Occupied − Occupied in GLS |
   | `CA_MEWS_HEB_SEN`, `CA_MEWS_HEB_HOT` | CA hébergement seniors ; Accommodation − CA hébergement seniors |
   | `CA_RESTO_SEN` | CA restauration seniors (petit-déjeuner senior compris) |
   | `CA_MEWS_FB` | FoodAndBeverage − CA restauration seniors |
   | `CA_MEWS_PDJ`, `COUVERTS_PDJ` | CA PDJ hôtelier, PDJ servis |
   | `CA_MEWS_RESTO` | FoodAndBeverage − CA restauration seniors − CA PDJ |
   | `CA_MEWS_HOTELIER` | CA total − hébergement, restauration et autres produits seniors |
   | `NUITEES_CLIENTS` | Guests present − Clients presents seniors (même métrique filtrée sur les 17 catégories d'espace GLS) |
   | `NB_SEJOURS` | Réservations − Reservations seniors (même comptage filtré sur les catégories GLS) |
   | `CA_MEWS_SPA` | inchangé |

3. Une cellule senior ou petit-déjeuner vide (ou « – ») vaut 0, sans être signalée comme cellule vide.
4. La règle du lot 45 « totaux seulement pour Tourisme et Étudiants » est supprimée.
5. Nouveaux contrôles : capacité seniors > capacité totale ; nuitées seniors > capacité seniors ; CA hébergement
   seniors > CA hébergement.

## Limites
- `CA_SAP` reste dans le modèle du catalogue (XIMI). `CA_MEWS_TOTAL` est le total Mews, sans le SAP.
- « Occupied in GLS » peut dépasser « Capacity GLS » (lot senior occupé au-delà de la capacité déclarée) : signalé.
- Téléassistance Senior est classée en « autres seniors » : à vérifier avec les comptables (prestation SAP ?).

## Conséquences
- `interface/gabarit.html` (bloc « Lot 45 », complété) et `index.html` régénéré.
- `tests/test_lot46_page.py` (3 tests, données fictives) ; `tests/test_lot45_page.py` adapté (totaux Seniors).
- Mise en route : `docs/lot46_mise_en_route.md`.
