# 0025 - Rapport d'activité des directeurs (lot 33)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Le contrôle de gestion veut, dans Rapports, un rapport mensuel de même présentation pour chaque résidence (directeur
de site) et pour chaque parc (directeur régional, direction) : indicateurs fiables, ce qui évolue, la situation à
l'instant T, consultable dans le logiciel ou transmis en PDF.

## Décision

1. **Page « Rapport d'activité »** (première page de Rapports), pour le périmètre du ruban. Arrêté au choix : mois,
   cumul de l'exercice ou période de la réglette ; la fin de période ne dépasse jamais le dernier mois importé.
2. **Contenu** : cartouche, « L'essentiel » (phrases écrites par des règles, sans IA), huit indicateurs clés,
   tableau de pilotage (période, N-1, évolution, cumul de l'exercice et N-1), évolution sur 12 mois, détail par
   résidence pour un groupe, indicateurs suivis du catalogue (KPI importés), trésorerie, social (administrateurs),
   points d'attention (données incomplètes, écarts à expliquer).
3. **Indicateurs ajoutés** aux KPI existants : CA par nuitée disponible (TRevPAR), frais de personnel en % du CA et
   par nuitée vendue, énergie en % du CA et par nuitée vendue, commissions en % du CA hébergement, effort de loyer,
   marge variable, EBITDAR, marge d'EBITDA, EBITDA par nuitée disponible. Frais de personnel = lignes MEN, PERS_HB
   et CF_REST du compte de résultat de gestion (découpage à valider par le contrôle de gestion).
4. **Calcul** : les montants viennent des fonctions des autres pages (tableau EBITDA, KPI, mesures, trésorerie, DSN,
   analyse des écarts) ; le rapport divise des sommes (ratios de sommes, invariant 4). Une résidence dont la
   comptabilité ne couvre pas tous les mois est écartée des montants et signalée (invariant 1) ; N-1 est comparé sur
   les seules résidences complètes les deux années.
5. **PDF** : impression du seul rapport (A4, « Enregistrer au format PDF »), nom de fichier proposé
   `Rapport_activite_<périmètre>_<mois>`. Option « une page par résidence » pour un groupe. Aucun service externe.
6. **Accès** : chacun voit son parc (lot 12) ; un directeur de site ou régional reçoit un compte en lecture seule sur
   sa résidence ou son groupe. Le bloc social (DSN) reste réservé aux administrateurs (lot 26).

## Conséquences

- Aucune migration. Les chiffres réels ne s'afficheront qu'avec les vraies résidences publiées (étape 2 du lot 19).
- Pas de génération en lot de fichiers séparés par résidence : un PDF par périmètre (ou un PDF avec une page par
  résidence). Envoi automatique par messagerie : non prévu.
