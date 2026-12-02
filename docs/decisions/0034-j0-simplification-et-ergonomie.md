# 0034 - J0 : simplification et ergonomie (lot 42)

Date : 2 décembre 2026
Statut : demandé par le porteur du projet (cahier des charges « Logiciel de pilotage Zenitude (V1) » du 2 décembre 2026,
jalon J0, sections 5, 6 et 8), phase test, données fictives.

## Décision
1. **Gel fonctionnel** jusqu'au jalon J2 (résidence pilote réelle) : aucun nouveau module ; seules les corrections et
   les jalons J1 et J2 du cahier des charges sont développés.
2. **Menu par usage** (U2) : Accueil, Mes saisies, Piloter, Analyser, Contrôler, Prévoir, Administrer. Les anciennes
   rubriques deviennent des groupes de sous-menu (Écarts, Social, Budget, Trésorerie, Loyers, Imports…). Les pages
   gardent leur identifiant : `allerA(ancienne section, page)` reste valable (compatibilité, tests).
3. **Doublons retirés du menu** (section 5) : Indicateurs hôteliers (remplacés par Indicateurs suivis), Écarts
   Réel → Ajusté (vue Réel / Ajusté), Sections analytiques (aucun usage défini), Paie et comptabilité du module Social
   (gardée : Contrôler > Cohérence compta et paie), Base budget du Social (module Budget), page « Budgets » qui
   affichait « Module à venir ». Leur code reste en place sans entrée de menu ; suppression définitive après J2.
4. **Arrivée sur l'Accueil** (U1) : situation du mois (feux, cartes et messages du rapport mensuel, mêmes règles),
   saisies en attente, accès rapides. Plus d'arrivée sur Import comptable.
5. **Mes saisies** (U4) : par résidence et par mois, comptabilité importée, KPI disponibles, DSN déposée
   (administrateurs), écarts à analyser, alertes de loyers, contributions budgétaires attendues ; chaque statut ouvre
   l'écran qui corrige, sur la bonne résidence. Compteur dans le menu.
6. **Recherche globale** Ctrl + K (U3) : pages, résidences, groupes, indicateurs, sans accents requis.
7. **Renvois cliquables** (U5) : un message qui cite un autre écran porte un bouton vers cet écran ; les anciens
   chemins de menu cités dans les textes sont réécrits (« Administrer, Import DSN »).
8. **Période** (U6) : raccourci « Cumul de l'exercice ». (Le repli de la réglette et le sélecteur « Mois analysé »
   ont été retirés au lot 43, décision 0035 : la réglette est le seul réglage de période.)
9. **Lisibilité et accessibilité** (U9, U12 à U15) : cartes KPI de la synthèse comparées à N-1 avec le sens écrit
   (favorable, défavorable, stable) ; feux avec symbole et mot ; textes de 12 px au moins hors rapport mensuel
   (dont la mise en page reste celle du lot 36) ; gris de texte à 4,5:1 au moins (WCAG 2.1 AA) en thème clair et
   sombre ; une seule formulation de la date des données (« Données à fin … ») affichée dans le ruban ; fil
   d'Ariane ; vocabulaire : « Résidence » partout dans le ruban et les menus (la page des fiches s'appelle
   « Résidences et sociétés »), plus de numéro de décision dans les écrans.
10. **Valeurs figées** (M5) : `ANNEE = 2026` supprimée ; le dernier mois de comptabilité arrêtée est un seul réglage,
    `ZENITUDE_DERNIER_MOIS` (AAAA-MM), à défaut le calendrier du jeu de démonstration (2026-10).

## Ce qui n'est pas fait dans J0 (reste au cahier des charges)
- Fusion des quatre présentations du résultat et des deux systèmes de KPI dans le moteur (J1, M4 et M6).
- Colonne « dont ajustements » à la place de la page Écarts Réel → Ajusté.
- Dernier mois arrêté par résidence : demande la clôture mensuelle (J2, A2).
- Maquettes et tests avec cinq utilisateurs (U17) : à faire sur ce J0 avant J1.
- Messages « Migration 0xx non appliquée » : gardés, ils ne s'adressent qu'aux administrateurs pendant la phase test.

## Conséquences
- Tests adaptés (lots 16, 17, 21, 26, 28, 31) : arrivée sur l'Accueil, ordre du nouveau menu, groupe Social dans
  Analyser, page des fiches dans Administrer. Nouveaux tests : `tests/test_lot42_page.py`.
- Aucune migration de base. Aucun calcul officiel nouveau.
