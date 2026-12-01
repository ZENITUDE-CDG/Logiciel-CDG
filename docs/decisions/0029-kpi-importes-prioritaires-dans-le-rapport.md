# 0029 - KPI importés prioritaires dans le rapport mensuel (lot 37)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

La section Activité du rapport affichait deux fois les mêmes indicateurs : une fois calculés par le logiciel à partir
des données d'exploitation de la configuration (taux d'occupation, prix moyen, RevPAR, durée de séjour, captage
petit-déjeuner), une fois venant des KPI importés (catalogue de Paramètres KPI, lot 20).

## Décision

1. **Une seule ligne par indicateur, le KPI importé en priorité.** Correspondances : taux d'occupation = TO_RES,
   prix moyen = PM, RevPAR = REVPAR, durée moyenne de séjour = DMS, captage petit-déjeuner = CAPTAGE_PDJ.
2. Quand le catalogue suit l'indicateur pour le périmètre (indicateur actif, modèle de suivi d'au moins une
   résidence), le rapport prend **uniquement** le KPI importé, pour la période comme pour N-1 et le cumul : jamais de
   mélange de sources dans une comparaison. Sans donnée importée, la valeur est « n.c. » (une absence n'est pas
   remplacée par l'autre source). Sinon, le KPI calculé de la configuration est utilisé.
3. La même règle vaut partout dans le rapport : feux, chiffres clés, tableau des résidences, activité.
4. Les autres KPI importés (taux d'occupation hôtelier, seniors, RevPAC…) restent dans « Autres KPI importés ».
