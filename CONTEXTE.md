# Contexte pour reprise du projet

Ce fichier résume l'état du projet pour une nouvelle conversation ou un nouveau contributeur.
À lire avant CLAUDE.md.

## Où en est-on (2 décembre 2026)

- Phase : **test uniquement**. Données fictives. Pennylane : seul le dossier de test `PENNY-TEST` est lu, en lecture seule (lot 18, décision 0011) ; le jeton (lecture seule) est dans les secrets GitHub (lot 23, décision 0017). Pas d'envoi de mail. Site GitHub Pages et base de test Supabase (décisions 0004, 0006, 0007) ; rien en local. Les chiffres sont calculés par GitHub Actions et publiés dans la base ; la page en ligne ne contient aucune donnée.
- Cadrage : ZENITUDE v0.8 approuvé pour la phase test (`docs/decisions/0001-approbation-cadrage-test.md`).
  Approbations DAF, contrôle de gestion et DSI : **non tracées**.
- Équipe : deux personnes (porteur du projet et Benjamin), développement avec Claude Code.
- **Référence : cahier des charges « Logiciel de pilotage Zenitude (V1) » du 2 décembre 2026** (état des lieux, ce qu'il
  faut garder, supprimer, modifier, ajouter ; ergonomie ; jalons J0 à J4). J0 livré (lot 42). **Gel fonctionnel** jusqu'à
  J2 : prochaines étapes J1 (hébergement privé, Microsoft 365, secrets hors GitHub, moteur unique) puis J2 (résidence
  pilote réelle, clôture mensuelle, mapping du CR de gestion validé).

## Ce qui est fait

| Lot | Contenu | Tests |
| --- | --- | --- |
| 1 | Chargeur et validateur du classeur de configuration (contrôles B1 à B31, W1 à W7) | 70 cas |
| 2 | Rapport de chargement (Markdown, JSON) et aperçu des impacts entre versions | 9 |
| 3 | Référentiel PCG, écritures synthétiques équilibrées, contrôle P1 (comptes non classés) | 9 |
| 4 | Dépôt, approbation, application, retour arrière de version, journal | 11 |
| 5 | Compte de résultat par dossier et exercice, instantané figé, P1 bloquant | 7 |
| 6 | Moteur de KPI (TO, prix moyen, RevPAR, RevPAC, DMS, captage PDJ) et vue groupe | 15 |
| 7 | Site de démonstration (`index.html`, GitHub Pages) calculé par le moteur réel | 5 |
| 8 | Charte Zenitude, connexion, choix du périmètre, tableau EBITDA, onglet Import et paramètres | - |
| 9 | Thème clair / sombre / auto, réglette de période libre, ajustements (comptes simulés, provisions), vue Réel / Ajusté | 2 (navigateur) |
| 10 | Menu latéral réductible (remplace les barres du haut), page Résidence (fiche complète) | - |
| 12 | Utilisateurs, rôles (administrateur, collaborateur, lecture seule), parcs (résidences et groupes), droits vérifiés dans la base, vraie connexion, écran d'administration | 20 (base PostgreSQL, GitHub Actions) |
| 11 | Compte de résultat PCG (système de base, ANC 2022-06) figé dans la publication ; section Trésorerie (position, créances, dettes) ; colonnes tiers, lettrage, échéance | 110 |
| 15 | Comptes bancaires par résidence (trésorier) et analyse du solde N / N-1 ; FRNG, BFR, TN ; graphiques liés à la réglette ; tableau EBITDA du modèle de gestion du groupe ; import des KPI mensuels (modèle Excel, tout ou rien) | 21 |
| 14 | Clic sur tout montant : formule, éléments et écritures d’origine (rapprochés avec le moteur) ; lissage de postes écriture par écriture comme Waibi (exercice suivant compris) ; compte ouvert par l’adresse en bas à gauche ; logo vers le choix des résidences depuis toute page | 18 |
| 18a | Connecteur Pennylane (lecture seule) sur le dossier de test : écritures publiées comme résidence RES-TEST, visible des administrateurs ; synchronisation manuelle avec choix du mode (validées / validées et brouillard) | 17 |
| 18d | Lecture par modifications (journal des modifications Pennylane) avec contrôle de la balance, écritures conservées entre deux synchronisations, tailles de page intermédiaires | 17 |
| 18c | Synchronisation plus rapide (pages de 1 000, filtre de dates, lectures parallèles, lettrage mémorisé), heures de Paris, rechargement automatique des chiffres | 17 |
| 22 | Période d'import automatique : exercice N-1 complet + exercice N jusqu'à sa fin (écritures anticipées comprises), par dossier | 9 |
| 21 | Arrivée sur Import comptable ; historiques à 5 lignes + « Voir plus » ; Données externes réduites au modèle du catalogue (consolidé et modèle du lot 15 retirés) ; modèle de suivi Mixte | 7 |
| 20 | Suivi KPI paramétrable : catalogue de données et d'indicateurs (création, activation, ordre, seuils), modèles de suivi par activité, modèle Excel exporté puis redéposé, tableau de bord « Indicateurs suivis » | 16 |
| 19 | Dépôt du consolidé KPI (onglet « Données KPI », périmètre groupe ou résidence, rattachement par code Mews, statuts des mois, groupes du fichier)  (jetons chiffrés retirés au lot 23, décision 0017) | 32 |
| 24 | Comptabilité du siège : CA par résidence (comptes 7 ou règle propre), paramétrage des FEES (rubriques, versions datées, journal), FEES à refacturer avec clôture figée ; trésorerie : prévisions, point bas, virements de compte à compte proposés, plafond | 17 |
| 25 | Socle de données pour Claude : paquet standard (résidence ou groupe) de chiffres réels, contrôles C01 à C10, référence et empreinte ; missions versionnées par catégorie ; historique des paquets et documents produits | 21 |
| 28-30 | Analyse des écarts : écarts à expliquer (statut, commentaire, historique), coûts par nature, cascade de l'EBITDA, volume et prix, fournisseurs, anomalies et cut-off, cohérence compta / KPI / paie, comparaison des résidences, seuils, paquet d'écarts pour Claude | 23 |
| 18b | Synchronisation lancée depuis la page Import comptable (résidence ou groupe), période d'import, masquage du brouillard, historique | 17 |
| 31 | Page des résidences et sociétés : création, archivage, codes des autres outils, groupes et classements | 13 |
| 32-34 | Éditeur de prompt, bibliothèque commune, rapports simplifiés | 14 |
| 33-38 | Rapport mensuel de pilotage (PDF, feux, cartes, budget) | 15 |
| 39-40 | Suivi des loyers (hypothèses, loyer officiel, négociations, alertes), import et export Excel, loyers en trésorerie | 15 |
| 41 | Module Budget (campagne, saisie, hypothèses, CR budgété, contrôles, arbitrages, écarts au budget) | 14 |
| 42 | J0 du cahier des charges : menu par usage, Accueil, Mes saisies, recherche Ctrl + K, renvois cliquables, période repliée, KPI comparés à N-1, feux lisibles sans couleur, contrastes et tailles de texte, dernier mois paramétrable | 9 |
| 43 | Une seule période (réglette sur toutes les pages de chiffres, choix propres aux pages retirés) ; lots des résidences (situations datées par typologie, statut et motif, typologies et motifs modifiables, graphique mensuel, contrôle de capacité avec les KPI) | 13 |
| 44 | Exercices en nombre libre (Pennylane, FEC, projection), historique avant Pennylane par fichier FEC, import sans date de fin, frise et dernier mois arrêté par société sans date figée, réglette sur 36 mois ou tout l'historique, colonnes et barres regroupées par trimestre ou exercice | 20 |
| 13 | Chiffres publiés dans la base par GitHub Actions et lus selon le parc (compte de résultat, tableaux de bord, trésorerie) ; ajustements et comptes simulés partagés dans la base, actifs dès leur création ; lissage ; nettoyage des résidences de test (huit résidences de démonstration) | 39 |

Site (`index.html`, lot 7) : application de pilotage affichée par GitHub Pages, sur huit résidences fictives (`interface/demo/`). Charte graphique Zenitude appliquée (lot 8). Depuis le lot 12, on y entre par `connexion.html` (vraie connexion, base de test Supabase).

## Décisions prises

- Lot 44 (`docs/decisions/0036`) : tous les exercices conservés ; historique avant Pennylane par FEC (Pennylane
  prioritaire, à-nouveaux non doublés, sociétés fictives seulement en phase test) ; règle d'import « début de N-1, sans
  limite » ; dernier mois arrêté par société (`ZENITUDE_DERNIER_MOIS` supprimée) ; réglette et regroupement automatique.

- Lot 43 (`docs/decisions/0035`) : la réglette est le seul réglage de période ; lots des résidences (migration 025).
- Lot 42 (`docs/decisions/0034`) : J0 du cahier des charges ; gel fonctionnel jusqu'à J2 ; menu par usage ; doublons retirés du menu
  (Indicateurs hôteliers, Écarts Réel → Ajusté, Sections analytiques, Paie et comptabilité du Social, Base budget du Social) ;
  `ZENITUDE_DERNIER_MOIS` remplace les dates figées.
- Lots 31 à 41 : décisions 0023 à 0033 (sociétés, prompts, rapport mensuel, loyers, budget).

- Lots 28 à 30 (`docs/decisions/0022`) : écarts recalculés à chaque affichage (référence Python `zenitude/analyse/ecarts.py`, page identique), jamais stockés ; seuls statut, commentaire et seuils sont en base (migration 019) ; résidence retenue seulement si la comptabilité couvre période et référence ; références N-1, période précédente, moyenne 12 mois.

- Pas de studio sans code : la configuration métier est un classeur Excel.
- Dossier Pennylane inconnu : refusé, sauf déclaré « à créer » (accepté avec avertissement W6).
- Seuils de fraîcheur : 45 jours (comptabilité), 2 jours (exploitation). Fréquence de la source obligatoire.
- Comptes : Plan comptable général officiel (libellés à vérifier contre l'extrait Pennylane).
- Une seule approbation distincte du déposant suffit pour appliquer une version (règle à confirmer).
- Une règle datée est une version : changer une date d'effet crée un retrait et un ajout.
- Lot 12 : Supabase comme base de test, droits par règles par ligne dans PostgreSQL, SQL standard migrable (`docs/decisions/0004`, `0005`, `0006`). Identité par l'adresse e-mail du jeton ; comptes créés dans Supabase par un administrateur ; clé publique visible dans `app/config.js`.
- Phase test : le calcul des ajustements se fait dans la page (`docs/decisions/0002-calcul-ajustements-navigateur.md`), le moteur Python reste la référence et un test compare les deux.
- Lot 15 (`docs/decisions/0009`) : virements internes exclus des flux ; vue bancaire réservée aux administrateurs ; import des KPI réservé aux administrateurs, tout ou rien ; EBITDA au format du groupe (structure seulement du fichier réel fourni, aucun montant).
- Lot 17 (`docs/decisions/0010`) : menu latéral réordonné (Résidence en haut) ; export Excel de chaque page de données : tableaux, données des graphiques, détail des calculs et écritures comptables.
- Lot 16 : ruban bleu en haut de chaque page (exercice de référence + résidence ou groupe) ; l'exercice fixe la période de la réglette, le périmètre quitte le menu latéral.
- Lot 14 (`docs/decisions/0008`) : détail des écritures publié par résidence ; lissage comme Waibi (répartition possible sur l'exercice suivant, mois sans écriture compris).
- Lot 25 (`docs/decisions/0019`) : le logiciel fournit les chiffres réels standardisés, Claude analyse, les hypothèses restent dans les missions ; paquet construit dans la page, jamais stocké ; référence PQ et empreinte citées dans chaque document ; missions dans la base (jamais dans le dépôt), versionnées.
- Lot 24 (`docs/decisions/0018`) : section Comptabilité avant Trésorerie ; CA = comptes 7 par défaut, règle par résidence ; taux et montants en versions datées ; mois clôturés figés ; paramétrage et clôtures par les administrateurs ; virements proposés seulement à l'intérieur d'une résidence ; calcul dans la page comparé à `zenitude/comptabilite/fees.py`.
- Lot 22 (`docs/decisions/0016`) : période d'import = N-1 + N, calculée par dossier ; plus de choix de mois.
- Lot 21 (`docs/decisions/0015`) : un seul chemin d'import des KPI (modèle du catalogue) ; modèle Mixte ; page d'arrivée Import comptable.
- Lot 20 (`docs/decisions/0014`) : KPI paramétrables dans la page (administrateurs, effet immédiat, journal) ; données importées et indicateurs calculés séparés ; un modèle de suivi par résidence ; modèle Excel une feuille par modèle.
- Lot 19 (`docs/decisions/0013`) : consolidé KPI déposé tel quel (valeurs aberrantes écartées et listées, ratios recalculés et contrôlés) ; jetons Pennylane dans les secrets GitHub (décision 0017, qui remplace les jetons chiffrés). Étape 2 (données réelles dans la base) à approuver par la DSI et la DAF.
- Lot 18b (`docs/decisions/0012`) : fonction serveur Supabase `lancer-synchro` (jeton GitHub limité aux Actions du dépôt, dans les secrets Supabase) ; tables `parametres_import` et `synchronisations`.
- Lot 18 (`docs/decisions/0011`) : connexion Pennylane autorisée pour le seul dossier de test, lecture seule, liste blanche ; classement provisoire des comptes non classés du dossier de test ; aucune valeur dans les journaux.
- Lot 13 (`docs/decisions/0007`) : publication par GitHub Actions avec la clé secrète dans les secrets GitHub ; ajustements partagés, actifs dès leur création, sans validation à deux personnes ; lissage ; base de test = huit résidences de démonstration (Benjamin : groupe GRP-SENIORS).

## Points ouverts

1. Libellés PCG et sous-comptes réels : à remplacer par l'extrait Pennylane anonymisé.
2. Catalogue des mesures KPI (`LN_VENDUES`, `CA_HEBERGEMENT`, etc.) : à valider par le contrôle de gestion.
3. Colonnes différées : destinataire externe, périmètre de diffusion, approbation des envois (B30 partie externe, B31).
4. Cas non tranchés (`A_DEFINIR` dans `tests/attendus.csv`) : T-B30-b, T-B31-a, T-B31-b, T-W2.
5. Dossiers Pennylane fermés : procédure non définie.
6. Concurrence : un seul rédacteur à la fois, pas de verrou entre processus.
7. Authentification : connexion provisoire par e-mail en place (lot 12). Reste : Microsoft 365, rattacher les dépôts et approbations de configuration à la personne connectée, mot de passe oublié. Requis par la DSI avant tout usage réel.
8. Hébergement définitif, plateforme Git, dépôt public, accès : décisions DSI. Phase test : GitHub Pages et Supabase (décision 0006).
15. Lot 12 : filtrage du tableau de bord par parc, réalisé au lot 13.
9. Lot 5 limité : pas de PDF/PPTX, une publication par dossier et exercice.
11. Lot 6 : définitions des six KPI à valider par le contrôle de gestion (notamment RevPAC : CA hébergement + services / nuitées clients ; captage PDJ : couverts / nuitées clients). Source réelle des mesures d'exploitation (Mews, saisie) à décider. Groupes de l'onglet Groupes non encore utilisés par la vue groupe. Pas de publication figée des KPI.
12. Calculateur d'ajustements de la page (lot 9) : à remplacer par le backend en production, avec la même structure d'ajustement. Validation à deux personnes des ajustements et droits non définis.
13. Lot 11 : colonnes `tiers`, `lettrage`, `echeance` à confirmer dans l'extraction Pennylane réelle (sans lettrage, créances et dettes sont non calculables).
14. Lot 11 : rattachements PCG provisoires (708, 709, 608, 648, 649) et comptes non classés (643, 644, 646, 681 sans subdivision, 697, 768) à valider par la direction financière ; règlement ANC 2026-03 (titre V du PCG) à analyser ; exercice N-1 à importer pour remplir la colonne N-1.
10. Charte graphique : appliquée au lot 8. Présentation EBITDA à valider par le contrôle de gestion.

18. Lots 28 à 30 : comparaison au budget (module Budgets) ; seuils et ratios à recaler sur données réelles ; lien avec les contrats Zeendoc.
17. Lot 25 : envoi de données réelles à Claude (paquet) à faire approuver par la DSI et la DAF ; connecteur Claude en lecture seule sur le logiciel à étudier.
16. Lot 19, étape 2 : données réelles dans la base (résidences réelles, contrainte « fictif », lecture des dossiers connectés, synchronisation de plusieurs dossiers) : décision DSI et DAF.

## Comment reprendre

```
pip install -r requirements.txt
python -m pytest            # 623 tests (lot 43, dont 102 sur une base PostgreSQL) (les tests de page demandent Playwright, ceux des lots 12 et 13 sur la base une base PostgreSQL)
                            # sur GitHub : onglet Actions, lancé automatiquement à chaque dépôt
sh demo.sh                  # démonstration complète
python interface/generer_site.py   # régénère index.html (en ligne, sans données)
python interface/generer_site.py demo.html   # démonstration complète à ouvrir en local
```

## Fichiers à ne jamais committer

Données réelles de quelque nature que ce soit. Le dépôt ne contient que des données fictives
(`tests/fixtures/`, `config_modele/`). Les sorties `publications/`, `state.json` et les dossiers
de store sont exclus par `.gitignore`. Le fichier `.env` (secrets) aussi. Aucune clé secrète Supabase ni
mot de passe de base dans le dépôt : seule la clé publique figure dans `app/config.js` (décision 0006).
