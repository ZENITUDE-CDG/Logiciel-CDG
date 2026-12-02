# 0035 - Exercices, historique avant Pennylane et période sans date figée (lot 44)

Date : 2 décembre 2026
Statut : demandé par le porteur du projet, phase test, données fictives. Correction de fond, compatible avec le gel
fonctionnel (décision 0034) : c'est un préalable au jalon J2 (résidence pilote réelle, clôture mensuelle).

## Constat
1. Le logiciel ne gardait qu'un exercice par société ; N-1 et N+1 étaient déduits par décalage de douze mois. Aucun
   exercice antérieur à 2025 ne pouvait apparaître (les sociétés sont entrées dans Pennylane en 2025, souvent avec un
   premier exercice court) et les écritures du dossier de test antérieures à la démonstration (octobre 2025) étaient
   écartées.
2. Pennylane n'ouvre les exercices que deux ans à l'avance (fin septembre 2028 pour un exercice octobre-septembre).
   La règle d'import « N-1 + N » s'arrêtait à la fin de N.
3. La réglette plaçait tous les mois de la frise sur une seule piste : illisible au-delà de trois ou quatre exercices ;
   tableaux et graphiques affichaient une colonne ou une barre par mois.
4. Le dernier mois importé était une date du code (`DEMO_DERNIER_MOIS = "2026-10"`) remplaçable par une variable
   GitHub : le dossier de test mis à jour jusqu'en décembre 2026 restait affiché « à fin octobre 2026 ».

## Décision
1. **Tous les exercices connus** de chaque société sont conservés (`exercices_tous.csv` : dates, clôture, origine
   Pennylane, FEC ou démonstration). Le connecteur lit toutes les années fiscales Pennylane et leur clôture. Le rang
   (N-6… N+1) est calculé autour de l'exercice de référence (inchangé : celui qui contient la date du jour) ; si
   l'exercice suivant n'est pas encore ouvert, il est ajouté en **projection** (douze mois après la fin de N), marqué
   « pas encore ouvert », pour prolonger la frise (lissages sur l'exercice suivant) sans jamais porter de résultat.
2. **Historique avant Pennylane par FEC** (format normalisé, article A.47 A-1 du LPF, exporté par tout logiciel
   comptable) : dépôt par un administrateur dans Import comptable, un fichier par exercice. La page lit et contrôle le
   fichier (colonnes, dates, montants, équilibre débit = crédit, écritures déséquilibrées, lignes illisibles) et
   propose les dates de l'exercice (fin lue dans le nom normalisé `SIRENFECAAAAMMJJ`, début = date des à-nouveaux),
   que l'administrateur confirme. Le fichier d'origine est conservé compressé (migration 025), avec son empreinte
   SHA-256 et un résumé sans montant ; GitHub Actions le relit avec `zenitude/connecteurs/fec.py`, la référence.
   - Pennylane (ou la source principale) est **prioritaire** : une ligne FEC datée dans un exercice qui a déjà des
     écritures de la source principale est écartée et comptée.
   - **À-nouveaux** : ceux d'un exercice dont l'exercice précédent, contigu, est chargé sont écartés (sinon les soldes
     de bilan seraient comptés deux fois). Journal normalisé « AN ».
   - Un exercice FEC qui chevauche un exercice Pennylane de dates différentes : l'exercice Pennylane fait foi.
   - Phase test (invariant 8) : dépôt refusé par la base sur une société marquée réelle ; la publication ignore aussi
     tout historique d'une société réelle.
   - Un nouveau fichier pour un exercice déjà déposé exige « Remplacer » ; l'ancien est retiré (qui, quand), jamais
     effacé. Retrait possible par un administrateur.
3. **Période d'import sans date de fin** : la règle par défaut devient « début de N-1, sans limite ». Les exercices
   suivants (2029, 2030…) et les écritures passées d'avance sont repris dès que Pennylane les contient, sans rien
   changer dans le logiciel. Dans la page, fin proposée « Sans limite » ; début au plus tôt : premier exercice connu.
   Une publication sans demande (dépôt sur GitHub) reprend les mois de la dernière synchronisation enregistrés dans
   `parametres_import` (le lot 22 les ignorait) : un historique déjà importé n'est jamais perdu.
4. **Frise** : du premier mois avec écritures à la fin du dernier exercice N+1 (connu ou projeté), plus de
   `ANNEE + 1`. Avant la première écriture d'une société, ses soldes de trésorerie sont inconnus (`None`), jamais
   zéro (invariant 1) ; un mois où une société du périmètre n'a pas encore de donnée est « non disponible » dans les
   graphiques de trésorerie.
5. **Réglette lisible** : la piste montre au plus 36 mois autour de la période, décalables (‹ Avant, Après ›), ou
   « Tout l'historique » ; au-delà de 48 mois visibles, graduations par année. Choisir un exercice ou un raccourci
   recentre la vue.
6. **Regroupement automatique** des colonnes et des barres (choix « Détail » de la réglette, mémorisé) : jusqu'à
   24 mois, par mois ; jusqu'à 60, par trimestre civil ; au-delà, par exercice (ceux de la société, ou communs à toutes
   les sociétés du périmètre ; sinon année civile). Une colonne regroupée est **recalculée sur ses mois** (ratios sur
   les sommes, invariant 4) ; colonne coupée par la période marquée « * » ; flux sommés, soldes et effectifs au
   dernier mois ; un mois manquant rend la colonne « non disponible » (jamais une somme incomplète).
7. **Dernier mois arrêté par société** : clôture saisie (`arretes.csv` ; démonstration : fin octobre 2026 ; à terme
   la clôture mensuelle du jalon J2), sinon dernier mois complet (avant le mois en cours) qui a des écritures. Un
   périmètre prend le plus ancien de ses sociétés (une société en retard n'est jamais comptée comme complète) ; le
   ruban l'indique (« 3 sociétés déjà plus avancées »). Suppression de `ZENITUDE_DERNIER_MOIS` et de
   `DEMO_DERNIER_MOIS`. `ZENITUDE_AUJOURDHUI` (AAAA-MM-JJ) permet seulement de rejouer un calcul à une date donnée.

## Conséquences
- Le dossier de test reprend désormais ses écritures antérieures à octobre 2025 ; la frise commune peut commencer
  plus tôt (mois vides pour les autres sociétés).
- Rubriques de démonstration et rubriques provisoires en vigueur depuis le 1er janvier 2000 (un historique repris
  reste classé).
- Limites : saisie manuelle de la clôture mensuelle (J2) ; un FEC multi-exercices doit être découpé par exercice ;
  FEC au format « Montant + Sens » accepté, autres variantes (BNC, colonnes renommées) à ajouter si besoin ; les KPI
  d'exploitation (Mews) des exercices repris restent à importer par le modèle Excel.
