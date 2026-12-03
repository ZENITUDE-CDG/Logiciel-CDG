# Lot 45 - Dépôt direct de l'export Mews (décision 0037)

## 1. GitHub
Déposer le contenu de l'archive à la racine du dépôt en gardant les dossiers, puis **Commit changes**. Vérifier la coche
verte de « Tests et publication » dans **Actions**. Aucune migration Supabase.

## 2. Logiciel : une fois
1. **Codes Mews** : pour chaque société, **Administrer > Résidences et sociétés**, fiche, champ **Code Mews
   (rattachement KPI)** = les lettres placées avant le tiret dans Mews (ACY, BDB, MTGZS…). Phase test : on peut donner
   le code d'une vraie résidence à une société fictive pour essayer.
2. **Modèle de suivi** : chaque société doit avoir son modèle (Paramètres KPI). Sans modèle, rien n'est importé pour
   elle (signalé).
3. **CA restauration (facultatif)** : Paramètres KPI, nouvelle donnée `CA_MEWS_FB`, « CA restauration HT (F&B) »,
   euros, valeurs positives ou négatives, modèles Tourisme, Seniors, Mixte. Sans elle, la colonne FoodAndBeverage est
   ignorée (signalé).

## 3. Chaque mois (vers le 4)
1. Mews > Business Intelligence Pro > Vue d'ensemble > « Test KPI - CDG » (période : le mois dernier).
2. **⋯ > Exporter > Excel** (ou export programmé reçu par e-mail).
3. Logiciel : choisir le groupe dans le ruban, **Données externes**, **Choisir le fichier…**, déposer l'export tel quel.
4. Lire l'aperçu et les points d'attention, puis **Importer**.
Seul le CA SAP (XIMI) reste dans le modèle du catalogue, à déposer à part (seniors et petit-déjeuner : lot 46).

## 4. Composition du tableau Mews « Test KPI - CDG » (référence)
Tableau de bord privé, filtre de dates du tableau de bord : **Le mois dernier**. Deux visualisations de type tableau.

**Visualisation « Test KPI - CDG »**
- Lignes : `Property name`, puis `Date` en « Business day item consumed time », regroupé par **Mois**.
- Filtre : Business day item consumed time = Le mois dernier.
- Métriques, dans cet ordre :
  1. `Total spaces` (capacité, lots × jours) ;
  2. `Occupied` (somme) : nuitées vendues ;
  3. `Total operating revenue`, filtre de la métrique Accounting category classification = **Accommodation** ;
  4. `Total operating revenue`, filtres de la métrique Accounting category classification **n'est pas ExternalRevenue**
     (dépôts de garantie) et Product name **n'est pas** les 36 produits « Taxe de séjour… » ;
  5. `Total operating revenue`, classification = **FoodAndBeverage** ;
  6. `Total operating revenue`, classification = **Wellness** ;
  7. `Guests present by age category` : clients présents.

**Visualisation « Test KPI - CDG - Reservations »**
- Mêmes lignes et même filtre de mois.
- Métrique : `Reservation ID (billItem)` (nombre distinct).
- Filtres : Service type (reservation) = **Bookable** ; Service name **n'est pas** les services Parking et Ajustements ;
  Reservation status **n'est pas** Canceled ni Inquired ; Accounting category classification (billItem) = **Accommodation**.

À ne pas utiliser : `Room nights …` et `Number of occupied rooms` (une unité par facture sur les longs séjours),
`Number of guests by age category (by day of stay)` (compte aussi le jour du départ), `Person-nights …`.
L’ordre des colonnes n’a pas d’importance : le logiciel les reconnaît par leur intitulé. Ne pas renommer les métriques. Métriques seniors et petit-déjeuner : `docs/lot46_mise_en_route.md`.

## 5. Correctif
Paramètres KPI : « Enregistrer » ne faisait rien quand toutes les résidences du périmètre avaient déjà un modèle de
suivi (erreur dans la console : « Cannot set properties of null »). Corrigé : nouvelle donnée, nouvel indicateur et
modification s'enregistrent normalement.

## 6. Points connus
- **Taxe de séjour rattachée à la catégorie Hébergement** dans certaines résidences (17 € à Annecy, 394 € à Bordeaux
  Bègles en novembre 2026) : comptée dans le CA hébergement et le CA total. À corriger dans le paramétrage Mews
  (catégorie comptable Taxes), avec les comptables.
- **Clients et réservations** : indicateurs de tendance (±5 % par rapport aux rapports Mews).
- Une capacité qui diffère des lots en gestion est signalée sur la fiche Société (lot 43).
