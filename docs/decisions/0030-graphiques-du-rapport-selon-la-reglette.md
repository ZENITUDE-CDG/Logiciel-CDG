# 0030 - Graphiques du rapport mensuel selon la réglette (lot 38)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Les barres des chiffres clés et les graphiques d'évolution montraient toujours les 12 mois finissant au mois du
rapport : déplacer le début de la réglette ne les changeait pas.

## Décision

1. Les barres des chiffres clés et les graphiques « Évolution » montrent les **mois de la réglette**, réalisés
   seulement (jamais après le dernier mois importé ni après la fin de la période du rapport), 24 au plus (les plus
   récents). Le titre et la légende donnent ces mois (« Janv. 26 → Juin 26 (6 mois) »).
2. Une réglette de moins de 3 mois (par exemple un seul mois) montre les 12 mois qui finissent au mois du rapport.
3. La moyenne de référence des cartes et des feux reste celle des mois précédant le mois du rapport (décision 0027).
