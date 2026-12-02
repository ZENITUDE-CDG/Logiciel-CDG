# 0035 - Une seule période (la réglette) et lots des résidences (lot 43)

Date : 2 décembre 2026
Statut : demandé par le porteur du projet après le J0 (2 décembre 2026), phase test, données fictives.
Le suivi des lots est le point A1 du cahier des charges (référentiel physique des résidences), avancé à la demande.

## Décision
1. **La réglette est le seul réglage de période.** Elle est affichée, toujours ouverte, sur toutes les pages qui
   montrent des chiffres, y compris l'Accueil, Mes saisies, la fiche des résidences, le compte de résultat, le contrôle
   des données, les FEES, le lissage et les négociations de loyers. Le sélecteur « Mois analysé » du lot 42 et le repli
   de la réglette sont retirés.
2. **Pages sans réglette** (aucune période n'y change rien) : imports (Import comptable, Import DSN), référentiels
   (plan comptable, journaux, postes), paramètres, et le module Budget, qui porte sur l'exercice budgété ; sa
   comparaison au réel (Écarts au budget, colonnes Budget) suit la réglette.
3. **Choix de période propres aux pages retirés** : rapport mensuel (mois, cumul de l'exercice ou période déduits de
   la réglette : un mois, du début de l'exercice au dernier mois réalisé, sinon période), écarts au budget (période),
   modèle Excel des KPI (mois de la réglette), FEES à refacturer (dernier mois réalisé de la réglette), lissage
   (exercice du dernier mois de la réglette), contrôle des données (une colonne par mois de la réglette), fiche de la
   résidence (indicateurs et données disponibles de la période), négociations de loyers (en cours toujours visibles ;
   décidées si leur date d'effet est dans la période, « Toutes les négociations décidées » sur demande).
4. **Exceptions qui restent** : les soldes sont calculés à la fin de la période ; les comptes publiés par exercice
   (instantanés figés) restent par exercice, sous le compte de résultat de gestion de la période ; les mini-graphiques
   du rapport mensuel gardent 12 mois de contexte quand la période fait moins de 3 mois (le mois choisi reste en orange).
5. **Lots** : pour chaque résidence, des *situations* datées décrivent tout le parc à partir d'un mois, jusqu'à la
   situation suivante. Chaque ligne : typologie, statut (en gestion, fermé, hors gestion), motif (fermé ou hors gestion),
   nombre. Total = en gestion + fermés + hors gestion. On ne ressaisit qu'en cas de changement ; la série mensuelle est
   déduite. Avant la première situation : « non renseigné », jamais 0 (invariant 1).
6. **Typologies et motifs** : listes communes modifiables par les administrateurs (création, libellé, ordre,
   désactivation ; un code ne change jamais). Départ : Chambre, Studio, T1, T2, T3, T4 et plus ; motifs Travaux et Fin de
   bail, autorisés pour les lots fermés et hors gestion.
7. **Affichage** (page Résidences et sociétés, en tête) : cartes à la fin de la période, barres empilées mensuelles
   (en gestion, fermés, hors gestion), tableau mensuel, contrôle de capacité (lots en gestion × jours du mois comparés à
   la « Capacité totale » des KPI importés, écart > 1 % signalé), détail par typologie, historique des situations ;
   sur un groupe, somme et tableau par résidence.
8. **Base** : migration 025 (tables `lots_typologies`, `lots_motifs`, `lots_situations`, `lots_journal`). Lecture
   selon le parc ; saisie : administrateur ou collaborateur sur son parc ; suppression d'une situation et listes :
   administrateurs. Contrôles des lignes dans la base, identiques à `zenitude/lots/calcul.py` et à la page.

9. **Finitions visuelles** : audit automatique de toutes les pages (trois périmètres, 1 440 et 1 180 px). Corrigés :
   boutons d'action de la bibliothèque de prompts décalés de leur ligne, nombres et boutons coupés sur deux lignes,
   petits textes, adresses e-mail coupées, débordement du ruban à 1 180 px. Un test refait l'audit à chaque dépôt.

## Limites
- Les lots ne servent pas encore de dénominateur aux indicateurs (EBITDA par lot, loyer par lot) : jalon J2.
- Pas d'import Excel des situations (saisie à l'écran) ; à ajouter si la reprise des 100 résidences le demande.
