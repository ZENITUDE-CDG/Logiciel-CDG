# 0031 - Suivi des loyers versés aux copropriétaires (lot 39)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Une centaine de résidences, chacune avec de nombreux copropriétaires. Plusieurs loyers circulent pour une même
résidence (initial du bail, fixé par le tribunal, négocié, payé, budget) et changent d'un fichier Excel à l'autre :
on ne sait jamais lequel retenir, et les écarts sont difficiles à justifier. Les loyers servent au service copro, au
président, aux comptables et au contrôle de gestion (budget, business plan, suivi des paiements, trésorerie). Les
paiements sont décalés selon les baux.

## Décision

1. Suivi **global par résidence**, jamais par copropriétaire.
2. **Loyers de référence** : une résidence a autant d'hypothèses que voulu (bail initial, tribunal, négocié, budget,
   autre), chacune avec son calendrier de paiement (mensuel, trimestriel, semestriel, annuel ; à échoir ou échu ;
   décalage en mois ; TVA) et des **montants annuels HT datés** (« à partir de tel mois »), modifiables à tout moment.
3. **Loyer officiel** : choix daté de l'hypothèse qui fait foi (« à partir de tel mois ») ; un nouveau choix ne change
   pas les mois antérieurs. Les écarts se calculent toujours contre lui.
4. **Négociations** : proposées par l'administrateur, le collaborateur ou une personne habilitée ; **validées ou
   refusées par une personne habilitée** (président, direction) ou un administrateur. Une validation crée le montant
   daté dans l'hypothèse choisie (ou une nouvelle « Loyer négocié ») et, au choix, la rend officielle à la date
   d'effet. Fonction de base `loyers_valider_negociation` : tout ou rien.
5. **Comparaison** : loyer officiel (HT) / comptabilisé (classe 6, comptes 6132 par défaut) / payé (compte 5 : pièces
   de banque qui règlent un loyer, par lettrage avec une facture de loyer ou par tiers déclaré bailleur), par mois,
   trimestre ou période (réglette). Échéancier depuis le début du suivi, paiements imputés dans l'ordre.
6. **Alertes** à clé stable : L1 loyer officiel absent, L2 comptabilisé différent de l'officiel sur une période du
   bail, L3 échéance en retard, L4 avance ou trop-payé. Seuil = le plus élevé de x % et y € (1 % et 50 € au départ),
   tolérance de retard (1 mois). Chaque alerte se commente (statut, commentaire, auteur, date) ou **s'ignore**
   (masquée, rétablissable) ; tout est journalisé.
7. Aucun montant calculé n'est stocké : la page recalcule (exception de la décision 0002, comparée à la référence
   Python `zenitude/loyers/calcul.py` par `tests/test_lot39_page.py`).

## Conséquences

- Migration 022. Les habilitations aux négociations se gèrent dans Paramètres des loyers (administrateurs).
- Les règles d'identification des paiements reposent sur le lettrage Pennylane : un règlement groupé loyer + autre
  facture d'un même fournisseur est compté en entier (signalé dans le détail des calculs).
- Prochaines étapes possibles : échéances non payées en décaissements prévus de la Trésorerie, loyer officiel dans
  les Budgets et dans le paquet pour Claude, import des loyers d'un fichier existant.
