# 0040 - Une source par vue pour les indicateurs (lot 48)

## Contexte
Le RevPac de la Synthèse (CA comptable ÷ clients Mews) différait de celui des Indicateurs suivis (tout Mews), et le
Rapport mensuel mélangeait les deux. Demande : une seule source par vue.

## Décision
| Vue | Volumes (nuitées, capacité, clients, réservations, petits-déjeuners) | Montants |
|---|---|---|
| Réel | Mews | Mews |
| Ajusté | Mews | CR de gestion ajusté (comptabilité + provisions, lissages, décalages) |

Correspondance des montants en vue Ajusté (lignes du CR de gestion, lot 47) :

| Donnée Mews | Vue Ajusté |
|---|---|
| CA hébergement hôtelier | Court séjour + Long séjour + Long séjour étudiant |
| CA hébergement seniors | Long séjour senior |
| CA restauration seniors | Restauration seniors |
| CA restauration (F&B hors seniors) | Restauration hôtelière |
| CA spa | CA SPA |
| CA total | Chiffre d'affaires |
| CA hôtelier | Chiffre d'affaires − Long séjour senior − Restauration seniors − Services seniors |

- Le CA restaurant et le CA petit-déjeuner pris séparément, ainsi que le CA SAP, n'ont pas d'équivalent comptable
  distinct : ils restent ceux de Mews (ou du modèle) dans les deux vues.
- Les KPI de la Synthèse, du Rapport mensuel, de l'accueil et des comparaisons qui ont un équivalent dans le
  catalogue prennent sa valeur : même chiffre partout pour une vue donnée. Définitions alignées sur le catalogue :
  TO = nuitées / capacité de la résidence ; prix moyen, RevPar, RevPac et DMS sur l'activité hôtelière.
- « Indicateurs suivis » reçoit le choix Réel / Ajusté. Le détail de chaque calcul indique la source.
- En vue Ajusté, un mois dont la comptabilité n'est pas encore importée est écarté (couverture partielle signalée).

## Conséquences
- `interface/gabarit.html`, `interface/generer_site.py`, `zenitude/analyse/ecarts.py`, `migrations/027_lignes_ca_seniors.sql`.
- Contrôle « Cohérence compta et KPI » : restauration hôtelière comptable comparée au CA restaurant + PDJ Mews.
