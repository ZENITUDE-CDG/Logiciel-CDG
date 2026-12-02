# 0033 - Module Budget (lot 41)

Date : 2 décembre 2026
Statut : demandé par le porteur du projet (cahier des charges du 1er décembre 2026), phase test, données fictives.

## Décision
1. Le module s'ajoute à l'entrée « Budgets » (sept pages : pilotage de campagne, saisie, hypothèses, compte de résultat
   budgété, contrôles et validation, arbitrages, paramètres) et réutilise sociétés, parcs, CR de gestion, réel ajusté,
   KPI, DSN, loyers et FEES. Règles : `docs/budget.md`.
2. Lots B1 à B5 du cahier des charges livrés ensemble à la demande du porteur. B6 (atterrissage, forecast, horizon
   N+2 à N+5) reste à définir.
3. Base : migration 024. Les montants calculés par la page sont enregistrés et figés dans la version ; la base garde
   les droits (par bloc du CR et par parc), le workflow (fonctions `budget_ouvrir`, `budget_etape`), les interdits et
   le journal. Calculs dans la page comme pour les loyers, comparés à la référence Python.
4. Rôles budget (rm, ds, dr, rh, copro, cdg, direction) en plus des profils ; « cdg » attribué par un administrateur.
   Question ouverte du cahier des charges (qui représente la direction) : toute personne au rôle « direction » valide ;
   attribuer le rôle à la DAF, au président ou aux deux.
5. Intégrations B5 : page « Écarts au budget » (Analyse des écarts), colonnes Budget et Écart du tableau EBITDA de la
   synthèse, section « Écarts au budget » du rapport mensuel, fichier `budget_valide.csv` dans le paquet pour Claude.
   Seules les versions validées servent au suivi.

## Limites
Pièce jointe = lien (pas de stockage de fichiers) ; le paquet pour Claude ajoute le budget après l'empreinte ;
segments d'activité multiples à créer à la main ; aucune écriture dans Pennylane.
