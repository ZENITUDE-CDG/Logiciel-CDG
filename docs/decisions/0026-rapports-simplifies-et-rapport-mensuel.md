# 0026 - Rapports simplifiés et rapport mensuel de pilotage (lot 34)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Après les lots 32 et 33, la section Rapports comptait cinq pages qui se recouvraient : éditeur de prompt,
bibliothèque (avec sa propre création en texte libre), paquet pour Claude (avec son propre choix de mission),
plaquettes (vide) et rapport d'activité. Le rapport d'activité répétait les mêmes indicateurs dans « L'essentiel »,
les cartes et le tableau, et ne donnait pas une vue complète de la résidence.

## Décision

1. **Deux pages dans Rapports** : « Rapport mensuel » et « Prompts Claude ». Les pages « Éditeur de prompt »,
   « Bibliothèque de prompts », « Paquet pour Claude » et « Plaquettes » (vide) disparaissent du menu.
2. **Prompts Claude, une seule façon de faire** : bibliothèque, puis « Nouveau prompt » ou « Utiliser ». L'éditeur
   structuré est le seul moyen de créer ; une mission en texte libre du lot 25 s'utilise telle quelle et se convertit
   en l'ouvrant. À l'utilisation, la même vue copie le prompt ou télécharge le paquet de données qui le contient
   (MISSION.md). L'historique des prompts utilisés et des paquets (avec le document produit) est en bas de la page.
   À l'utilisation, seuls les champs « à compléter » sont contrôlés.
3. **Rapport mensuel de pilotage**, pour un directeur qui n'aurait que ce document : 1 tableau de bord (feux par
   domaine, 8 chiffres clés avec courbe sur 12 mois et écart à N-1 et au mois précédent, ce qui progresse et ce qui
   est à surveiller), résidences du périmètre avec leurs feux (groupe), activité (avec les KPI importés), chiffre
   d'affaires par nature, compte de résultat de gestion (% du CA, N-1, cumul de l'exercice), charges qui évoluent le
   plus, personnel, trésorerie et créances par ancienneté, évolution sur 12 mois, points d'attention (données,
   objectifs du catalogue non atteints, écarts comptables à expliquer), définitions. Chaque indicateur n'apparaît
   qu'une fois en détail ; la page 1 en est le résumé.
4. **Feux** : vert si stable ou meilleur que N-1, orange au-delà de 1 pt ou 1 % de recul, rouge au-delà de 3 pt ou
   5 % (ou EBITDA négatif) ; trésorerie selon la part des créances de plus de 60 jours (10 % et 25 %). Seuils dans
   `RAP_SEUILS`, à recaler avec le contrôle de gestion.
5. Règles de calcul inchangées (décision 0025) : sommes des autres pages, ratios de sommes, résidence incomplète
   écartée et signalée, comparaison sur les résidences complètes sur les deux périodes.

## Conséquences

- Aucune migration. Les liens et tests vers les anciennes pages sont remplacés.
- La DSN reste réservée aux administrateurs : un directeur voit les frais de personnel comptables. Ouvrir les
  effectifs et l'absentéisme aux directeurs demande une décision (données de paie) et une migration des droits.
- Comparaison au budget : avec le module Budgets.
