# 0028 - Mise en page contrôlée du rapport mensuel (lot 36)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Dans le rapport mensuel, les indicateurs sociaux (DSN) reprenaient les cartes de la section Social avec leurs
longues définitions : colonnes étroites, texte illisible ou sortant de sa zone. Certains textes des chiffres clés
dépassaient aussi de leur carte selon la largeur d'écran.

## Décision

1. **Indicateurs DSN en tableau compact** dans la section Personnel : effectif et ETP fin de mois, entrées, sorties,
   masse salariale brute, heures supplémentaires, absentéisme, turnover, coût mensuel par ETP ; période, mois
   précédent, N-1 et évolution. Mêmes sommes et ratios que la section Social ; la définition est au survol.
2. **Règles de mise en page** : les textes des cartes passent à la ligne au lieu de déborder ; grille de cartes
   souple à l'écran, quatre colonnes à l'impression ; tableaux compacts sous 1 200 px et à l'impression ; chaque
   tableau dans un cadre qui défile seulement sur téléphone. Compte de résultat sans colonne M-1 (elle figure dans
   les chiffres clés) pour tenir sur une page A4.
3. **Contrôle automatique** (`tests/test_lot33_page.py::test_mise_en_page`) sur une résidence et un groupe, dans les
   trois arrêtés, à 1 400, 1 000, 760 et 390 px de large et à l'impression A4 : aucun élément hors de la page ou de
   sa zone, aucune police sous 8,5 px, aucune colonne écrasée, aucun tableau qui défile (sauf sur téléphone). Tout
   nouveau contenu du rapport doit passer ce contrôle.
