# CLAUDE.md - Pilotage Zenitude

## Statut du projet
- Cadrage : `ZENITUDE_Cadrage_Claude_Code.md` v0.8, approuvé pour la phase test (`docs/decisions/0001`, `0004`).
- **Référence depuis le 2 décembre 2026 : le cahier des charges « Logiciel de pilotage Zenitude (V1) »** (état des lieux,
  exigences, ergonomie, jalons J0 à J4). **Gel fonctionnel** jusqu'au jalon J2 (décision 0034) : pas de nouveau module ;
  seulement les corrections et les jalons J1 (socle : hébergement, Microsoft 365, secrets, moteur unique) et J2
  (résidence pilote réelle, clôture mensuelle, mapping du CR de gestion validé). Toute nouvelle demande passe par le
  cahier des charges.
- Navigation (lot 42) : menu par usage (Accueil, Mes saisies, Piloter, Analyser, Contrôler, Prévoir, Administrer) ;
  une nouvelle page s'ajoute dans `SOUS.<rubrique>` du bloc « Lot 42 » du gabarit, avec un groupe, jamais comme
  nouvelle rubrique. Textes d'écran en langage métier (pas de numéro de décision, de code interne ni de chemin de fichier).
  Accessibilité : texte ≥ 12 px hors rapport mensuel, contraste ≥ 4,5:1 (vérifié par `tests/test_lot42_page.py`).
- Configuration : `docs/configuration.md` (format du classeur, grammaire des formules, contrôles B1 à B31).
- Tests : `tests/attendus.csv` et `tests/fixtures/`, générés par `tests/generer_fixtures.py`.
- Équipe : deux personnes (porteur du projet et Benjamin), sans développeur dédié. Code simple, documenté, testé.

## Décisions prises (13 novembre 2026)
- Pas de studio sans code : la configuration métier est un classeur Excel (`Zenitude_Configuration_modele.xlsx`).
- Dossier Pennylane inconnu : refusé (B6), sauf déclaré « à créer » (colonne Referentiel), accepté avec avertissement W6.
- Seuils de fraîcheur : 45 jours pour la comptabilité, 2 jours pour l'exploitation. Fréquence de la source obligatoire avec le seuil (B27) ; seuil supérieur à 3 fois la période de la fréquence = avertissement W3.
- Colonnes différées : destinataire externe, périmètre de diffusion et approbation des envois. B30 (partie externe) et B31 ne sont pas implémentés pour l'instant.
- Cas non tranchés (ne pas implémenter) : T-B30-b, T-B31-a, T-B31-b, T-W2 (marqués A_DEFINIR dans `attendus.csv`).

## Périmètre
- Hôtellerie, seniors, étudiants, résidences mixtes. Un dossier comptable Pennylane par résidence.
- Sources : Pennylane (comptabilité, lecture seule) ; KPI mensuels par le modèle Excel du catalogue ; DSN Silae ;
  loyers saisis ou importés. Connexion directe à Mews : différée (cahier des charges, A5).
- Exercices réels Pennylane, dont un exercice de neuf mois et des exercices décalés. Ne jamais supposer janvier-décembre, ni douze mois par exercice, ni proratiser un exercice court.
- CA distingué par comptes. Charges non ventilées par analytique. Aucune marge par activité sans coûts attribuables.
- Prévisions de ventes produites par le revenue management : consommées, jamais recalculées ici. Les simulations du contrôle de gestion sont étiquetées et séparées.
- Trois scénarios initiaux : Référence, Optimiste, Défavorable. Scénario, version et budget approuvé sont trois objets distincts.

## Invariants (ne jamais enfreindre)
1. Une absence de donnée n'est jamais zéro. Elle produit « non calculable » avec un motif.
2. Une division par zéro produit « non calculable ».
3. Un compte appartient à une seule rubrique de base pour un agrégat donné. Un conflit bloque le chargement ; ne jamais trancher par ordre de ligne.
4. Une moyenne de ratios n'est jamais un ratio groupe. Les ratios se calculent sur sommes de numérateurs et dénominateurs compatibles.
5. Une publication conserve sa version de configuration, ses données et ses formules. Une modification crée une révision, jamais une réécriture.
6. Aucune formule Excel, macro ni `eval`/`exec` sur du texte fourni par un utilisateur. La configuration est lue comme des données.
7. Une configuration partiellement valide n'est jamais appliquée.
8. Aucune donnée réelle, aucun secret, aucun export financier réel dans le dépôt, les fixtures, les logs ou tout service d'IA. Données synthétiques uniquement, marquées « fictif ».
9. Les droits sont vérifiés côté serveur : recherches, agrégats, exports, favoris, tâches automatiques.
10. Le produit fonctionne sans IA. Aucune dépendance à un service d'IA dans les parcours livrés.
11. Les identifiants sont en `[A-Z0-9_-]`. Le caractère `&` est interdit (utiliser `PL_`).

## Architecture (proposition à valider avec la DSI)
- Phase test, lots 12 et 13 (décisions 0004, 0006 et 0007) : écart accepté. Site GitHub Pages + base de test Supabase, droits vérifiés dans PostgreSQL par des règles par ligne (`migrations/003_droits.sql`), sans serveur applicatif. Pour l'invariant 9, la base tient lieu de serveur pendant la phase test ; à réexaminer avant toute mise en production. Les chiffres sont calculés par le moteur Python dans GitHub Actions et publiés dans la base (lot 13) ; la page en ligne ne contient aucune donnée.
- Cible initiale (Django, React, Metabase) non retenue pendant la phase test ; architecture définitive à arbitrer avec la DSI
  au jalon J1 (hébergement privé, Microsoft 365, moteur unique côté serveur, secrets hors GitHub).
- Modules : données certifiées, connecteur Pennylane, configuration, moteur de KPI, clôture, budgets, rapports, administration.
- Le moteur de KPI est appelé par tous les écrans et exports. Aucune formule officielle recopiée dans le navigateur. Exception phase test : le calculateur d'ajustements et de lissages de la page (lots 9 et 14, `docs/decisions/0002-calcul-ajustements-navigateur.md`), comparé au moteur par `tests/test_site_ajustements.py` ; le détail des calculs (lot 14) refait des sommes d'écritures pour expliquer un montant et affiche le rapprochement avec le moteur, sans le remplacer.
- Connecteurs séparés du modèle métier : changer de source ne réécrit pas le P&L.
- Cache et précalculs : clés incluant scénario, version et périmètre de droits.

## Commandes
- Installation : `pip install -r requirements.txt`.
- Tests : `python -m pytest` (672 tests au lot 49, dont 114 sur la base PostgreSQL, ignorés sans elle ; détail historique : 70 cas de configuration, 9 du lot 2, 9 du lot 3, 11 du lot 4, 7 du lot 5, 15 du lot 6, 5 du lot 7, 2 du lot 9, 110 du lot 11, 20 du lot 12, 39 du lot 13, 18 du lot 14, 21 du lot 15, 5 du lot 16, 5 du lot 17 ; les tests de page des lots 9, 11, 13 à 17 demandent Playwright et Chromium, sinon ils sont ignorés ; ceux des lots 12 à 15 sur la base demandent PostgreSQL (`ZENITUDE_ENV=test` et `DATABASE_URL`, migrations appliquées), sinon ils sont ignorés).
- Tests et publication automatiques : `.github/workflows/tests-et-publication.yml`. À chaque dépôt, toute la suite tourne sur GitHub (onglet Actions) avec une base PostgreSQL temporaire créée depuis `migrations/` (aucun secret, Supabase jamais touché). Puis, sur main seulement et si les tests passent, `python interface/publier_supabase.py` publie les chiffres dans la base de test avec le secret GitHub `SUPABASE_SECRET_KEY` (décision 0007). Essai sans envoi : `python interface/publier_supabase.py --essai <dossier>`.
- Installation de la base de test : `python scripts/assembler_installation.py` régénère `scripts/installation_supabase.sql` (remise à zéro + migrations + données de départ) ; un test vérifie qu'il est à jour.
- Versions : `python -m zenitude.config versions <dossier> deposer|approuver|appliquer|revenir|publier|statut ...`.
- Configuration de test complète : `python tests/generer_config_complete.py config_modele/Zenitude_Configuration_modele.xlsx tests/fixtures tests/fixtures/ecritures_synthetiques.csv`.
- Écritures synthétiques : `python tests/generer_ecritures.py tests/fixtures`.
- Validation d'un classeur : `python -m zenitude.config check <fichier.xlsx> [--md|--json]`.
- Aperçu des impacts entre deux versions : `python -m zenitude.config impact <ancien.xlsx> <nouveau.xlsx> [--json]`.
- Génération des fixtures : `python tests/generer_fixtures.py config_modele/Zenitude_Configuration_modele.xlsx tests_out`.
- Mesures d'exploitation synthétiques (lot 6) : `python tests/generer_mesures.py tests/fixtures`.
- Configuration de test avec les six KPI (lot 6) : `python tests/generer_config_kpi.py tests/fixtures/config_complete_v1.xlsx tests/fixtures/config_kpi_lot6.xlsx`.
- KPI d'un dossier : `python -m zenitude.kpi calcul <store> <dossier> <ecritures.csv> <exercices.csv> <mesures.csv> [--du AAAA-MM --au AAAA-MM] [--json]`.
- Site (lot 7) : `python interface/generer_demo.py` puis `python interface/generer_site.py` (écrit `index.html` à la racine, affiché par GitHub Pages ; depuis le lot 13, sans aucune donnée). Démonstration complète à ouvrir en local : `python interface/generer_site.py demo.html`.
- Lot 8 (site) : soldes intermédiaires de gestion (`LIGNES_SIG` dans `interface/generer_site.py`, préfixe de compte le plus long, calculés en Python comme le tableau EBITDA) affichés dans la Synthèse d'activité avec un sélecteur EBITDA / SIG ; charte allégée dans `interface/gabarit.html`. Découpage SIG provisoire, à valider par le contrôle de gestion.
- Vue groupe : `python -m zenitude.kpi groupe <store> <ecritures.csv> <mesures.csv> --du AAAA-MM --au AAAA-MM (--dossiers A,B | --activite Seniors) [--json]`.

## Règles de modification
- Un changement de format de classeur est un changement de contrat : mettre à jour `docs/configuration.md`, les fixtures et `attendus.csv` dans le même commit.
- Ajouter un contrôle = ajouter son cas `a` et son cas `b` dans `attendus.csv`.
- Une formule KPI ne s'ajoute pas hors de la grammaire documentée sans révision de `docs/configuration.md`.
- Ne jamais modifier une fixture pour faire passer un test. Si un résultat attendu semble faux, le signaler au contrôle de gestion.
- Un message d'erreur de chargement cite toujours l'onglet, la ligne, le code du contrôle et le motif.

## Premier lot (lecture et validation, sans Pennylane) - STATUT : réalisé
Prérequis : cadrage approuvé pour la phase test, tracé dans `docs/decisions/0001-approbation-cadrage-test.md`.
État : chargeur, contrôles B1 à B31 (sauf B30 partie externe et B31), W1 à W7, CLI et suite de 70 cas au vert.
1. Créer le squelette du dépôt : `docs/`, `tests/fixtures/`, `zenitude/config/`, et un environnement Python avec `openpyxl` et `pytest`.
2. Lire le classeur (neuf onglets, en-têtes par nom) et produire une structure de données typée par onglet. Refuser un onglet ou un en-tête inattendu (B1, B2) avant toute autre validation.
3. Implémenter les contrôles B1 à B31 et W1 à W6, dans l'ordre de `docs/configuration.md`. Chaque contrôle renvoie son code, l'onglet, la ligne et un motif.
4. Analyser les formules KPI selon la grammaire de `docs/configuration.md` §3, sans `eval` ni `exec`.
5. Produire le rapport de chargement : lignes lues par onglet, erreurs, avertissements, empreinte SHA-256 du fichier.
6. Faire passer tous les cas de `tests/attendus.csv` dont le résultat est REFUS ou ACCEPTE (y compris les avertissements attendus).
7. Ne pas implémenter les cas `A_DEFINIR`. Ne pas implémenter P1 à P5, ni les envois, ni Pennylane.

Critère de fin du lot : `pytest` passe, aucun cas d'un autre lot n'est touché, et le rapport de chargement du modèle ne contient aucune erreur.

## Limites d'accès
- Ne pas lire ni écrire hors du dépôt.
- Ne pas installer de dépendance non listée sans l'indiquer dans `docs/decisions/`.
- Ne pas déployer. Ne pas configurer de connexion réelle à Pennylane. Exceptions : la fonction serveur Supabase `lancer-synchro` (décision 0012) ; le site GitHub Pages, la base de test Supabase et la publication des chiffres fictifs par GitHub Actions (décisions 0004, 0006 et 0007) ; la lecture du seul dossier Pennylane de test `PENNY-TEST`, en lecture seule, jeton dans les secrets GitHub (`PENNYLANE_TOKEN_PILOTE`, décision 0011).
- Aucune clé secrète Supabase (« secret » / « service_role »), aucun mot de passe de base dans le dépôt. Seule la clé publique figure dans `app/config.js` (décision 0006). La clé secrète n'existe que dans les secrets GitHub (`SUPABASE_SECRET_KEY`, décision 0007) ; un test vérifie qu'aucune clé secrète n'est versionnée.


## Lot 2 - STATUT : réalisé
Rapport de chargement exportable (Markdown, JSON) et aperçu des impacts entre deux versions, clé par règle datée. Une version refusée est signalée et ne peut pas être appliquée.
Non réalisé : impact sur les données (nombre de lignes reclassées, KPI recalculés) qui exige des données de test ; application et retour arrière de version (lot 3).


## Lot 3 - STATUT : partiellement réalisé
- Référentiel de comptes : PCG officiel (`config_modele/pcg_reference.csv`), numéros et libellés généraux à vérifier contre l'extrait Pennylane.
- Écritures synthétiques équilibrées sur trois dossiers fictifs (exercice décalé, exercice de neuf mois).
- Contrôle P1 (comptes de classe 6 et 7 mouvementés non classés) implémenté comme fonction ; **non encore branché à une publication** (il n'y a pas encore de publication).
- Non réalisé : application d'une version à un jeu de données, retour arrière, figement des publications.


## Lot 4 - STATUT : réalisé
Dépôt (classeur valide uniquement, doublons refusés), approbation (le déposant ne peut pas approuver, une seule approbation par personne), application (version approuvée et fichier inchangé), retour arrière (version déjà remplacée seulement). L'aperçu des impacts est figé au dépôt. Chaque action est journalisée. Les publications gardent la version utilisée à leur création.
Limites : stub de publication (lot 5) ; un seul rédacteur à la fois, sans verrou inter-processus ; une seule approbation suffit (la règle des deux approbateurs de la spec n'est pas imposée, à trancher).


## Lot 5 - STATUT : réalisé (périmètre restreint)
- Compte de résultat par dossier et exercice : CA hébergement, CA services, charges de classe 6, résultat. Montants en Decimal, arrondis au centime en fin de calcul, aucune annualisation.
- Contrôle P1 branché : publication refusée tant qu'un compte de classe 6 ou 7 n'est pas classé ; le refus est journalisé avec la liste des comptes.
- Instantané figé (JSON + empreinte) : version de configuration, empreinte de la configuration, rubriques utilisées, empreinte des données. Vérifiable et détecte toute modification.
- Limites : pas de KPI, pas de vue groupe, pas de rapport PDF/PPTX ; une publication par dossier et exercice ; classement par période d'exercice (pas au jour près) ; les comptes du modèle `Zenitude_Configuration_modele.xlsx` restent incomplets (P1 refuse), la configuration complète est générée pour les tests.


## Lot 6 - STATUT : réalisé (six premiers KPI, vue groupe)
- Module `zenitude/kpi/` : moteur d'évaluation des formules de l'onglet KPI (arbre syntaxique, sans `eval`), appelé par la ligne de commande et destiné à tous les écrans et exports.
- Six KPI de test (`tests/fixtures/config_kpi_lot6.xlsx`, définitions à valider par le contrôle de gestion) : TO-SEN (taux d'occupation), PRIX-MOYEN, REVPAR, REVPAC, DMS (durée moyenne de séjour), CAPTAGE-PDJ.
- Mesures comptables (agrégats de base des Rubriques) calculées par mois à partir des écritures ; mesures d'exploitation (LN_VENDUES, LN_DISPONIBLES, NB_SEJOURS, NUITEES_CLIENTS, COUVERTS_PDJ) lues dans `tests/fixtures/mesures_exploitation.csv` (fictif ; plus tard Mews ou saisie).
- Absence de donnée (ligne absente ou valeur vide, mois sans écriture) : « non calculable » avec mesure, dossier et mois. Dénominateur nul : « non calculable ». Compte non classé (P1) : toutes les mesures comptables du dossier sont non calculables.
- Vue groupe : mesures sommées sur tous les dossiers puis formule appliquée (ratio de sommes). Période obligatoire (exercices décalés). Périmètre par liste de dossiers ou par activité (onglet Referentiel).
- Seuls les KPI au statut « actif » et en vigueur sur la période sont calculés. Le résultat cite la version et l'empreinte de la configuration.
- Limites : MOYENNE_PONDEREE et DERNIERE rendent « non calculable » (grain fin non disponible) ; pas de groupes de l'onglet Groupes (dynamiques, composés) ; pas de publication figée des KPI ; pas de rapport PDF/PPTX ; le modèle `Zenitude_Configuration_modele.xlsx` n'est pas modifié.


## Lot 7 - STATUT : réalisé (site de démonstration)
- `index.html` à la racine : application de pilotage affichée par GitHub Pages (tableau de bord, résidences, compte de résultat, données, configuration ; budgets et rapports annoncés).
- Généré par `interface/generer_site.py` à partir du gabarit `interface/gabarit.html`. Tous les chiffres sont calculés par le moteur réel (lots 5 et 6) puis intégrés à la page : le navigateur affiche, il ne calcule aucune formule.
- Jeu de démonstration distinct des fixtures de test : `interface/demo/` (huit résidences fictives, exercices octobre-septembre et civils, une valeur absente volontaire en août 2026 pour Le Belvédère), produit par `interface/generer_demo.py`.
- Correction du lot 5 : la publication ne retient que les écritures datées dans l'exercice publié.
- Après toute modification du moteur, de la configuration de démonstration ou du gabarit, régénérer `index.html` et le committer.
- Limites : site statique (pas de saisie, pas de dépôt de configuration, pas d'authentification) ; le dossier `maquette/` est remplacé par ce site et peut être supprimé.


## Lot 8 - STATUT : réalisé (charte Zenitude et parcours de connexion)
- Charte graphique Zenitude appliquée au gabarit : bleu foncé #0F506C, bleu clair #007298, gris #333E48, orange #DE7233 (accent), police Montserrat ; logo `interface/logo_zenitude.png` intégré à la page par `generer_site.py`.
- Parcours en trois écrans : connexion (e-mail + mot de passe, factice), choix du périmètre (groupes et résidences), application.
- Le périmètre se change uniquement par le logo Zenitude (retour à la liste) ou le bouton Périmètre (menu déroulant). Il n'y a plus d'onglet Résidences.
- Tableaux de bord : synthèse (6 KPI, graphiques mensuels, tableau jusqu'à l'EBITDA avec colonnes Réalisé / Projection et totaux), indicateurs hôteliers, compte de résultat, contrôle des données.
- Import et paramètres : import comptable Pennylane (factice), données externes, plan comptable, journaux, sections analytiques, paramètres KPI.
- Présentation EBITDA provisoire dans `LIGNES_EBITDA` (`generer_site.py`) : à reporter dans l'onglet Rubriques et à valider par le contrôle de gestion. La projection reprend les écritures fictives tant que le module Budgets n'existe pas.
- Limites : l'authentification n'est pas réelle (point ouvert n° 7) ; pas de connexion Pennylane.


## Lot 9 - STATUT : réalisé (site : thème, période libre, ajustements)
- Thème d'affichage Clair (défaut), Sombre, Auto : bouton à côté de « Se déconnecter », choix mémorisé dans le navigateur.
- Réglette de période : plage libre de mois sur toutes les données de démonstration (octobre 2025 à décembre 2026), raccourcis (dernier mois importé, 12 derniers mois, année, exercice de la résidence, toute la période), clic sur un mois (Maj + clic pour étendre). Elle pilote la Synthèse, les Indicateurs, les Comptes et provisions et les Écarts. Les graphiques montrent toute la frise avec la période en surbrillance ; les tableaux EBITDA et SIG ont une colonne par mois de la période, un total « Réalisé » et un total de période.
- Ajustements (section « Ajustements ») : comptes simulés (exemple 70610000P, classés par le plus long préfixe commun avec les comptes réels) et provisions ou ajustements de compte, par résidence ou pour toutes. Règle = somme de termes (montant fixe par mois, pourcentage d'un ou plusieurs comptes, montant par donnée externe) ou saisie mensuelle pour une résidence. Période d'application optionnelle. Commutateur Réel / Ajusté sur tous les tableaux de bord, page Écarts Réel → Ajusté, export et import JSON.
- Calculateur dans la page (décision 0002) : `generer_site.py` fournit `calcul` (montants mensuels par compte crédit - débit, couverture, données d'exploitation, rubriques, libellés PCG) et les règles des lignes EBITDA et SIG ; `gabarit.html` rejoue les mêmes règles que le moteur Python.
- Limites : ajustements enregistrés dans le navigateur seulement ; la page ne rejoue que les rubriques « tous dossiers, préfixe, sans exception ni date de fin » (le générateur refuse le reste) ; MOYENNE_PONDEREE et DERNIERE restent non calculables ; les publications figées ne tiennent pas compte des ajustements ; pas de validation à deux personnes des ajustements.


## Lot 10 - STATUT : réalisé (site : menu latéral et fiche résidence)
- Les barres du haut (sections et sous-onglets) sont remplacées par un menu latéral à gauche : logo, bouton Périmètre, sections (Tableaux de bord, Résidence, Ajustements, Import et paramètres, Budgets, Rapports) avec leurs pages dépliées sous la section active, puis utilisateur, thème et déconnexion en bas.
- Le menu se réduit en icônes seules (bouton chevron en haut du menu) ; le choix est mémorisé dans le navigateur (`zen-menu-reduit`). Sur écran étroit (900 px et moins) il devient un tiroir ouvert par le bouton de la barre du haut.
- Nouvelle section « Résidence » : sur une résidence, fiche complète (identité du référentiel : code, dossier Pennylane, société, activité, région, marque, dates ; indicateurs du dernier mois importé ; exercices et écritures ; résultat de l'exercice publié ; groupes d'appartenance ; ajustements actifs ; couverture des données). Sur un groupe, liste des résidences du périmètre : un clic ouvre la fiche.
- `generer_site.py` exporte en plus pour chaque résidence : société, marque, date d'ouverture, date d'effet, statut (colonnes déjà présentes dans l'onglet Referentiel).
- La réglette de période reste figée en haut de page quand on fait défiler (Synthèse, Indicateurs, Comptes et provisions, Écarts) : la période se lit et se modifie à tout moment.
- Aucun changement du moteur, de la configuration ni des calculs.


## Lot 11 - STATUT : réalisé (compte de résultat PCG et onglet Trésorerie)
- Référentiel : règlement ANC 2014-03 modifié par ANC 2022-06, **système de base** (art. 821-2), applicable aux exercices ouverts à compter du 1er janvier 2025. Le système développé n'existe plus ; les transferts de charges (791, 796, 797) sont supprimés. Détail et rattachements à valider : `docs/compte_resultat_pcg.md`.
- `zenitude/comptes/pcg.py` : compte de résultat en liste, un compte dans un seul poste (préfixe le plus long), compte non classé = résultat bloqué, absence d'écriture = non calculable, N-1 « n.d. ». Figé dans l'instantané de publication (`compte_resultat`, avec rapprochement sur le résultat du lot 5). Page « Compte de résultat » : liste des publications, détail du modèle ANC, cumul des résidences de même exercice (jamais d'exercices décalés additionnés).
- `zenitude/comptes/tresorerie.py` : position (comptes 51 et 53), créances (411, 413, 416, 418) et dettes (401, 403) avec lettrage, échéance (pièce + 30, 45, 60 jours ou échéance de la pièce), balance âgée, à-nouveaux. Définitions : `docs/tresorerie.md`. Sans lettrage : non calculable. Échéance absente : « échéance inconnue ».
- Section « Trésorerie » du site (position, créances, dettes) : la page additionne les agrégats par dossier fournis par le moteur (décision `docs/decisions/0003-tresorerie-et-compte-de-resultat-pcg.md`), taux = ratio de sommes. Les ajustements du lot 9 ne s'appliquent pas à la trésorerie.
- Écritures : trois colonnes facultatives `tiers`, `lettrage`, `echeance` (changement de contrat, voir `docs/tresorerie.md`). Jeu de démonstration étendu (règlements fictifs jusqu'à octobre 2026, à-nouveaux, un acompte non affecté, un dossier sans échéance) ; les écritures de classes 6 et 7, les mesures et la configuration sont inchangées.
- Limites : N-1 non importé ; lettrage partiel traité comme pièce ouverte ; pas de prévision de trésorerie (module Budgets) ; colonnes tiers, lettrage, échéance à confirmer dans l'extraction Pennylane réelle ; règlement ANC 2026-03 non analysé ; rattachements 708, 709, 608, 648, 649 provisoires.


## Lot 12 - STATUT : réalisé (utilisateurs, rôles, parcs, connexion provisoire)
Décisions : `docs/decisions/0004`, `0005` (dépendances), `0006` (site GitHub Pages et Supabase).
- Base : `migrations/001_profils.sql` (profils : adresse, nom, rôle administrateur / collaborateur / lecture, actif), `002_residences_groupes_parcs.sql` (résidences = dossiers Pennylane, groupes, appartenance, parcs : une résidence ou un groupe par ligne), `003_droits.sql` (règles par ligne). SQL standard PostgreSQL ; rejouables.
- Identité : adresse e-mail du jeton de connexion (`request.jwt.claims`), fonction `email_courant()`. Le passage à Microsoft 365 ne change que les pages de connexion.
- Droits : administrateur voit et gère tout ; collaborateur lit et modifie les résidences de son parc ; lecture seule lit son parc. Donner un groupe donne les résidences ajoutées plus tard. Un compte sans profil actif et une personne non connectée ne voient rien. Création d'utilisateurs, groupes, résidences et parcs : administrateur seulement.
- Site : `connexion.html` (connexion par e-mail et mot de passe), `espace.html` (mon parc, changement de mot de passe), `administration.html` (utilisateurs, rôles, état actif, parcs, résidences, groupes, affectations). Code commun dans `app/` (`config.js`, `zenitude.js`, `style.css`) ; `app/garde.js` renvoie le tableau de bord vers la connexion (confort, ignoré en `file://`).
- Tableau de bord (`interface/gabarit.html`, donc `index.html`) : en ligne, l'utilisateur affiché est celui de la vraie connexion (session `zenitude-session`) et « Se déconnecter » ferme la session (`connexion.html?deconnexion=1`). En `file://` (tests de page des lots 9 et 11), la connexion factice du lot 8 est conservée.
- Données de départ : `scripts/donnees_test.sql` (depuis le lot 13 : Raphael administrateur, Benjamin collaborateur avec le groupe GRP-SENIORS, les huit résidences de démonstration RES-001 à RES-008 ; RES-901 et RES-902 supprimées). Installation Supabase en un collage : `scripts/installation_supabase.sql` (remise à zéro + migrations + données), assemblé à partir des fichiers ci-dessus : le régénérer si l'un d'eux change.
- Tests : `tests/lot12/test_lot12_droits.py` (20 tests : trois profils, lecture, modification, administration, intégrité, démonstration des deux parcs).
- Règle : toute nouvelle table reçoit ses règles par ligne et ses tests de droits dans le même commit. Les calculs restent dans le moteur Python, jamais dans la base.
- Nettoyage (23 novembre 2026) : supprimés `maquette/` (remplacée par le site, lot 7), l'archive `zenitude-pilotage-depot-git.zip`, l'ancienne migration `001_utilisateurs.sql`, l'ancien test `tests/lot12/test_droits.py` et un doublon de la décision 0004 ; ajoutés `.gitignore` et `.github/workflows/tests.yml`.
- Limites : le tableau de bord n'est pas encore filtré par parc (données fictives intégrées à la page) ; pas de mot de passe oublié ; comptes de connexion créés dans Supabase par un administrateur.


## Lot 13 - STATUT : réalisé (chiffres depuis la base, ajustements partagés, lissage)
Décision : `docs/decisions/0007-publication-et-ajustements-partages.md`. Mise en route : `docs/lot13_mise_en_route.md`.
- Publication : `interface/publier_supabase.py` calcule tout avec le moteur (`generer_site.construire`), découpe le résultat en une partie commune (paramètres, KPI, lignes EBITDA et SIG, modèle PCG, classement des comptes, libellés des groupes de configuration : aucune donnée de résidence) et une partie par résidence (référentiel, compte de résultat figé, trésorerie, couverture, exercices, montants mensuels par compte, exploitation, volumes), puis les écrit dans `donnees_communes` et `donnees_residences`. Lancée par GitHub Actions sur main après les tests. Refuse une résidence marquée réelle ; ne publie que pour les résidences créées dans la base.
- Base : `migrations/004_donnees_ajustements.sql` : `donnees_communes`, `donnees_residences` (lecture selon le parc, écriture par le rôle de service seulement, `CHECK (fictif)`), `comptes_simules`, `ajustements` (portée « toutes les résidences » ou liste de dossiers, contenu structuré, actif, révision, auteur et dernier modificateur tracés par la base). Fonctions `voit_dossier`, `modifie_dossier`, `voit_ajustement`, `gere_ajustement`.
- Droits des ajustements : lecture si toutes leurs résidences sont dans le parc (ou portée « toutes ») ; collaborateur : création, modification, suppression sur ses résidences ; « toutes les résidences » : administrateur seulement ; lecture seule : rien. Comptes simulés : création par administrateur et collaborateur, suppression par l'administrateur ou l'auteur.
- Page en ligne (`index.html`) : aucune donnée intégrée. Script de démarrage en fin de `gabarit.html` : connexion, lecture de la base, `assemblerDonnees` (recompose les données du site pour les seules résidences visibles, même résultat que le générateur), puis lancement du code de l'application (`<script type="text/plain" id="code-application">`). Périmètre « Groupe Zenitude » pour l'administrateur, « Mon parc » sinon ; groupes de configuration et groupes créés dans Administration. En `file://` avec données intégrées (tests, démonstration locale), fonctionnement inchangé (ajustements dans le navigateur).
- Ajustements en ligne : enregistrés dans la base, actifs dès leur création, rechargés après chaque écriture ; boutons masqués selon les droits (la base reste seule juge). Import en ligne : ajoute, ne remplace jamais.
- Lissage par compte : remplacé au lot 14 par le lissage d'écritures (Lissage de postes).
- Tests : `tests/test_lot13_publication.py` (15 : découpage sans fuite, garde-fous, requêtes, installation à jour, aucune clé secrète versionnée, page en ligne sans données), `tests/lot13/test_lot13_droits.py` (19, base PostgreSQL), `tests/test_lot13_page.py` (5, navigateur : assemblage identique au générateur, assemblage restreint au parc, démarrage en ligne avec base simulée, lissage).
- Nettoyage : `.gitignore` et le workflow (supprimés ou jamais versionnés par le dépôt par glisser-déposer) recréés ; `requirements.txt` complété (`psycopg[binary]`).
- Limites : calculateur d'ajustements dans la page (décision 0002) ; publications figées sans ajustements ; pas d'historique des publications dans la base ; pas de validation à deux personnes (choix du porteur du projet).


## Lot 14 - STATUT : réalisé (détail des calculs, lissage de postes, compte, logo)
Décision : `docs/decisions/0008-detail-des-calculs-et-lissage-de-postes.md`. Mise en route : `docs/lot14_mise_en_route.md`.
- Écritures : `generer_site._ecritures_detail` ajoute `ecritures` aux données du site (par dossier : identifiant pièce-rang, date, journal, pièce, compte, libellé, montant en centimes crédit - débit, tiers, lettrage, échéance) ; publiées dans la partie de chaque résidence. La frise (`calcul.mois`) va jusqu'à décembre de l'année suivante ; `calcul.fin_donnees` = dernier mois avec écritures.
- Détail des calculs (`interface/gabarit.html`, « Lot 14 : détail des calculs ») : attribut `data-x` (type de montant et paramètres) sur tous les montants des tableaux, cartes et graphiques ; un seul écouteur ouvre le panneau. Types : `lig` (ligne EBITDA ou SIG), `taux`, `cpt` (compte : écritures + ajustements + lissages), `kpi`, `mes` (mesure), `cr` et `crc` (compte de résultat publié), `pub` (résultat du lot 5), `tr` (position de trésorerie), `tt` (créances et dettes, mêmes règles que `tresorerie.py`), `aj` (ajustement). Rapprochement affiché avec les montants du moteur. Export CSV des écritures.
- Lissage de postes (Ajustements) : une résidence, un exercice (N-1, N, N+1) ; tableau par compte (réalisé et lissé E-1, E, E+1, interrupteur par compte) ; fenêtre des écritures du compte (lissée oui ou non, période de début et de fin, parts par mois, masquer les lissées, lisser toutes les écritures). Répartition à parts égales au centime, jusqu'à la fin de la frise, y compris sur des mois sans écriture ; total conservé ; écriture modifiée ou supprimée = lissage signalé et non appliqué. En ligne : table `lissages` (`migrations/005_lissages.sql`) ; en local : navigateur (`zen-lissages`).
- Compte : clic sur le nom et l'adresse en bas à gauche (`#lien-compte`) ; bouton flottant supprimé de `app/garde.js` ; « Mon compte ». Logo de Mon compte et d'Administration : `index.html#choix` ouvre le choix des résidences.
- Tests : `tests/test_lot14_page.py` (12 : toutes les pages de trois périmètres, valeur du détail = valeur affichée et rapprochements exacts ; écritures = soldes du moteur ; compte de résultat publié poste par poste ; trésorerie, créances et dettes sur trois modes d'échéance ; parcours jusqu'aux écritures ; lissage sur l'exercice suivant ; écriture modifiée ; lissage par l'écran ; enregistrement dans la base simulée ; compte et logo), `tests/lot14/test_lot14_droits.py` (6, base PostgreSQL).
- Limites : nombres de lignes (contrôle, imports) non détaillés ; calcul des lissages dans la page (décision 0002).


## Lot 15 - STATUT : réalisé (comptes bancaires, équilibre financier, EBITDA du groupe, import des KPI)
Décision : `docs/decisions/0009-tresorerie-equilibre-ebitda-import-kpi.md`. Mise en route : `docs/lot15_mise_en_route.md`.
- Moteur (`zenitude/comptes/tresorerie.py`) : virements internes (`pieces_internes`) exclus des encaissements et décaissements ; `banques` par compte de disponibilités et par mois (solde, encaissements, décaissements, virements internes reçus et émis) ; `bilan` par arrêté (capitaux, résultat non affecté, ressources et emplois stables, FRNG, stocks, créances, dettes, BFR, disponibilités, concours, TN, écart de contrôle). Publiés avec la trésorerie de chaque résidence. Définitions : `docs/tresorerie.md`.
- Démonstration : compte secondaire 5122 (fournisseur FOU003 payé dessus), virements internes mensuels depuis le 512.
- Pages : Trésorerie, « Comptes bancaires » (administrateurs en ligne ; paramètres libellé, rôle, minimum dans `comptes_bancaires` ; virement conseillé ; export CSV) et « Analyse du solde » (N et N-1, par compte) ; Tableaux de bord, « FRNG, BFR et TN » ; graphiques de la synthèse sur la période de la réglette. Tout montant reste cliquable (types `tr` avec `cpt` et `vir`, `bil`, `bilc`).
- Tableau EBITDA : `LIGNES_EBITDA` et `RATIOS_EBITDA` de `generer_site.py`, modèle de gestion du groupe (règles : `=compte` exact, `préfixe:MOT` sur le libellé du compte, préfixe le plus long ; même règle en Python et dans la page) ; KPI en tête ; éléments hors CR et résultat net (un test vérifie que le résultat net du tableau est le résultat comptable).
- Import des KPI (Données externes) : catalogue `IMPORT_KPI` (`generer_site.py`), modèle Excel et CSV pré-rempli, contrôle complet tout ou rien (`validerImport`), Excel lu par SheetJS chargé à la demande, CSV lu sans bibliothèque ; table `mesures_importees` (administrateurs) ; valeurs appliquées aux KPI de la page (`appliquerMesures`).
- Base : `migrations/006_kpi_et_comptes_bancaires.sql` (règles par ligne, traces d'auteur posées par la base).
- Tests : `tests/test_lot15.py` (8), `tests/lot15/test_lot15_droits.py` (4), `tests/test_lot15_page.py` (9).
- Limites : moteur Python sans les KPI importés ; colonnes du dossier KPI non reprises tant que les KPI ne sont pas validés ; ratios par chambre du modèle CR non repris ; mots-clés inactifs sans libellé de compte ; N-1 non disponible sans historique.


## Lot 16 - STATUT : réalisé (ruban supérieur : exercice de référence et périmètre)
Un ruban bleu (`--bleu-fonce` de la charte) reste en haut de chaque page, avec deux boutons : l'exercice de référence (N en cours, N+1, N-1 quand ils existent) et le périmètre (résidence ou groupe), qui quitte le haut du menu latéral. L'exercice fixe la période de la réglette sur chaque page ; la réglette permet ensuite de l'affiner (le ruban l'indique : « Période modifiée »). Exercices lus dans `D.imports`, jamais supposés janvier-décembre ; pour un groupe, de la première à la dernière date des exercices de même rang (exercices décalés signalés). Un changement de périmètre reprend l'exercice choisi, sauf si la réglette a été réglée à la main. Le raccourci « Exercice de la résidence » de la réglette est retiré (le ruban le remplace). Tests : `tests/test_lot16_page.py`.
## Lot 17 - STATUT : réalisé (ordre du menu latéral, export Excel des pages)
Menu latéral dans l'ordre : Résidence, Import et paramètres, Tableaux de bord, Ajustements, Trésorerie, Budgets, Rapports. Bouton « Exporter en Excel » dans l'en-tête des pages Tableaux de bord, Trésorerie et Écarts Réel → Ajusté : un classeur `.xlsx` avec le Résumé (page, périmètre, exercice, période, vue ajustée ou réelle), les indicateurs, un onglet par tableau (montants en nombres, chaque montant cliquable renvoie par un lien à sa ligne de « Détail des calculs »), les données de tous les graphiques, les ajustements actifs (vue ajustée), « Détail des calculs » (formule, valeur, contrôle), « Composition » et « Écritures » (écritures comptables de chaque montant, jusqu'aux écritures des comptes pour un montant composé ; filtre par Réf.). Le fichier est écrit par le navigateur, sans bibliothèque ni connexion (`docs/decisions/0010-export-excel-et-ordre-du-menu.md`) ; le navigateur ne recalcule rien d'officiel, il reprend les montants de la page et les détails du lot 14.
- Tests : `tests/test_lot17_page.py` (5 : ordre du menu, contenu et liens, écritures = montants, pages concernées, vue réelle).
- Limites : graphiques exportés en données (pas de graphique Excel natif) ; les montants des tableaux sont ceux affichés (arrondis à l'euro) ; ratios et KPI : les écritures listées sont celles du numérateur et du dénominateur, pas un total ; détail limité à 1 000 000 d'écritures et 5 000 sous-calculs par export.

## Lot 18 - STATUT : 18a réalisé (connecteur Pennylane sur le dossier de test)
Décision : `docs/decisions/0011-connecteur-pennylane-dossier-test.md`. Mise en route : `docs/lot18_mise_en_route.md`.
- Connecteur `zenitude/connecteurs/pennylane.py` (lecture seule, bibliothèque standard) : exercices, journaux, comptes, écritures et lignes ; pagination par curseur ; 25 requêtes par 5 secondes ; reprise sur 429 ; liste blanche `PENNY-TEST` ; adresses hors API refusées ; corps des réponses jamais affichés. Produit les lignes de `ecritures.csv` et `exercices.csv` au format de `interface/demo/`. Correspondance des champs dans l'en-tête du module (pièce : `piece_number`, sinon `invoice_number`, sinon `PL<id>` ; tiers : compte 40 ou 41 ; lettrage : groupe `L<plus petit id>` lu pour les comptes 40 et 41 ; échéance : vide).
- Statuts (`ledger_entries.status`, état de traitement de la pièce liée ; relevés le 24 novembre 2026 : `complete`, `validation_needed`, `accounting_needed`, sans statut) : `complete` et `archived` = validées ; `draft`, `entry`, `validation_needed`, `accounting_needed` = brouillard ; sans statut (aucune pièce à traiter) = reprise comme validée (`SANS_STATUT_VALIDE`), comptée par type de journal ; écriture introuvable ou statut inconnu = non validée et signalée. En-tête `X-Use-2026-API-Changes: true` (listes avec brouillons). Mode `valides` (défaut) ou `tous`.
- `interface/source_pennylane.py` : copie temporaire = démonstration + dossier de test ; fiche `RES-TEST` (onglet Referentiel) et rubriques provisoires `PROV-<préfixe>` (PCG de référence, allongé tant qu'il recouvre un préfixe existant : contrôle B13 ; `*`, à partir du 1er janvier 2025) ajoutées à la copie de la configuration, jamais au dépôt. Écritures antérieures au premier mois de la démonstration non reprises (comptées).
- `interface/publier_supabase.py` : avec `PENNYLANE_TOKEN_PILOTE`, lit le dossier de test et le publie avec la démonstration (`source` dans la partie de RES-TEST : mode, date de synchronisation, exercice retenu, comptes provisoires) ; `--pennylane` rend la lecture obligatoire ; sinon une erreur Pennylane publie la démonstration seule (avertissement).
- Workflows : `synchro-pennylane-test.yml` (manuel, choix du mode) ; `tests-et-publication.yml` relit aussi le dossier de test (mode `valides`).
- Base : `RES-TEST` dans `scripts/lot18_residence_test.sql` (ajout sans remise à zéro), inclus à la fin de `installation_supabase.sql` ; `scripts/donnees_test.sql` garde les huit résidences de démonstration (référence des tests de droits des lots 12 et 13).
- Tests : `tests/test_lot18_connecteur.py` (21 : plan de comptes réaliste de 190 comptes accepté, statuts réels, faux serveur Pennylane, pagination, 429, débit, correspondance, statuts, liste blanche, lettrage, rapport sans montant, publication sans changement des résidences de démonstration, partie commune sans le dossier de test, garde-fous).
- 18b réalisé : voir la section « Lot 18b » ci-dessous.
- Limites : `DERNIER_MOIS_IMPORTE` reste celui de la démonstration (les mois suivants du dossier de test apparaissent en projection) ; pas de mesures d'exploitation (KPI non calculables) ; total « Groupe Zenitude » des administrateurs avec le dossier de test ; lecture complète à chaque synchronisation (pas d'incrémental) ; statuts Pennylane réels à confirmer au premier lancement.

## Lot 18b - STATUT : réalisé (synchronisation lancée depuis la page)
Décision : `docs/decisions/0012-synchronisation-depuis-la-page.md`. Mise en route : `docs/lot18b_mise_en_route.md`.
- Page Import comptable (`PAGES.pennylane`, gabarit) : état réel de la connexion (dernière synchronisation, mode, période, exercice retenu) ; période d'import (mois de début et de fin, du début de la frise au mois en cours) ; une seule option « Masquer les écritures en brouillard » (lignes et sommes du brouillard de la dernière synchronisation) ; bouton Synchroniser (résidence ou toutes les résidences du périmètre, administrateurs en ligne) ; tableau « Résidences du périmètre » (connectée / non connectée) ; historique des synchronisations avec suivi automatique (`SYNC_DELAI`, 8 s) et « Recharger les chiffres ». Anciennes options (analytique, à-nouveaux, balances mensuelles, longueur des comptes, import automatique) retirées.
- Données : `X.sources[dossier]` (partie `source` de la résidence) ; `D.parametres_import`, `D.synchronisations` lus par `lireFacultatif` (vides si la migration 007 manque).
- Fonction serveur `supabase/functions/lancer-synchro/index.ts` (Deno) : session + administrateur actif, `controler()` (testé par `controler_test.ts`, `deno test --allow-env`), une synchronisation à la fois (30 min), écrit `parametres_import` et `synchronisations`, lance `synchro-pennylane-test.yml` (entrée `demande`). Secrets dans Supabase : `CLE_SECRETE_SUPABASE`, `GITHUB_JETON_SYNCHRO` ; facultatifs `GITHUB_DEPOT`, `ORIGINES_AUTORISEES`. « Verify JWT with legacy secret » désactivé.
- Migration 007 : `parametres_import` (lecture parc, écriture administrateur, `trace_parametres_import` garde l'auteur fourni par la fonction) et `synchronisations` (lecture administrateur, aucune écriture `authenticated`). `reinitialiser_base_test.sql` et `installation_supabase.sql` à jour.
- `publier_supabase.py` : `--demande ID` (statuts en cours / terminée / échec, jamais bloquée en cours, résultat par dossier : synchronisée, non connectée, échec) ; période et mode lus dans `parametres_import` (la demande prime, puis `PENNYLANE_MODE` au lancement manuel, puis la base) ; `source.periode` et `source.brouillard` publiés.
- Connecteur : `periode` (lignes hors période comptées) ; `rapport["brouillard"]` (lignes, sommes charges / produits des statuts brouillard dans la période ; jamais dans les journaux).
- Workflows : « Synchro Pennylane » (entrées `demande` et `mode`) ; publication automatique dans la file `publication-supabase`.
- Tests : `tests/test_lot18b_synchro.py` (11), `tests/test_lot18b_page.py` (8, navigateur), `tests/lot18/test_lot18_droits.py` (7, base).
- Limites : le réalisé / projection des pages reste calé sur le dernier mois importé du site (`DERNIER_MOIS_IMPORTE`) ; seules les résidences ayant un jeton (aujourd'hui `PENNY-TEST`) sont lues ; heure de synchronisation = heure du serveur GitHub (UTC).

## Lot 18c - STATUT : réalisé (vitesse de la synchronisation)
Mise en route : `docs/lot18c_mise_en_route.md`. Constat : synchronisation n° 2 du dossier de test en 12 min 45 s, presque tout dans la lecture Pennylane (1 628 requêtes, environ 0,45 s chacune) ; moteur environ 5 s pour 36 000 lignes ; installation 3 s.
- Connecteur : `Client.tout_lire` (pages de 1 000 puis repli sur 100 ; filtre de dates `filter=[{"field":"date","operator":"gteq"/"lteq",...}]` demandé à Pennylane puis repli sans filtre sur refus 400 / 422, `RequeteRefusee`) ; écritures et lignes lues en parallèle ; lettrage demandé par 5 lectures parallèles ; limite de débit partagée (verrou). Borne basse du filtre = début de la période ou de la frise ; les lignes antérieures ne sont plus lues (`lignes_anterieures` = 0 quand le filtre est accepté).
- Lettrage mémorisé : `lettrage_memo` ({id de ligne: maj, groupe, lu_le}) ; groupe redemandé si `updated_at` de la ligne a changé ou relevé de plus de 7 jours (`VALIDITE_LETTRAGE`) ; nouveaux relevés dans `rapport["_lettrage_a_memoriser"]` (jamais affiché). Migration 008 : table `lettrages_pennylane` (aucun accès `anon` / `authenticated`, `lu_le` posé par la base). `publier_supabase.py` : `lire_memo_lettrage` (pages de 1 000), `ecrire_memo_lettrage` (paquets de 1 000, après publication), durée de lecture dans le journal.
- Page : `dateHeure` à l'heure de Paris (Intl, Europe/Paris ; une heure sans fuseau est lue comme universelle) ; `synchronise_le` publié en UTC avec fuseau ; rechargement automatique des chiffres 1,5 s après une synchronisation terminée (`RECHARGER`, retour sur la même page par `session("apres-recharge")` dans `demarrer`).
- Tests : `tests/test_lot18c_vitesse.py` (6) ; tests des lots 18 et 18b adaptés au filtrage à la source ; `test_lot18b_page.py` (10) ; droits de `lettrages_pennylane` dans `tests/lot18/test_lot18_droits.py`.
- Pistes suivantes (parc complet) : un jeton par résidence, donc synchronisations de résidences en parallèle ; lecture incrémentale par le journal des modifications Pennylane (`/changelogs/ledger_entry_lines`), qui suppose de stocker les écritures (décision à prendre avec la DSI).

## Lot 18d - STATUT : réalisé (lecture par modifications)
Mise en route : `docs/lot18d_mise_en_route.md`. Constat 18c sur le dossier de test : pages de 1 000 refusées (repli sur 100), filtre de dates accepté, 465 requêtes, 124 s ; plafond de Pennylane 5 requêtes par seconde.
- Tailles de page essayées : 1 000, 500, 250, 200, 100 ; la taille acceptée est conservée (`pennylane_etat.taille_page`) et essayée d'abord.
- Lettrage lu directement sur la ligne (`lettered_ledger_entry_lines.ids`) quand Pennylane le fournit : aucun appel ; sinon mémoire du lettrage (18c) puis appel.
- Lecture par modifications : `Client.journal` (`/changelogs/ledger_entry_lines` et `/changelogs/ledger_entries`, `start_date` puis curseur, 4 semaines de rétention), `Client.par_ids` (filtre `id in` par 100, sinon lecture unitaire), `_evenements` (insert / update / delete), `_increment` (applique les changements aux données conservées, bornées à la période lue ; écritures relues sur la période si leur journal manque), `_balance_identique` (balance `/trial_balance` de Pennylane comparée aux lignes conservées, à 0,01 près ; écart : relecture complète automatique). `rapport["_magasin_maj"]` : changements à conserver (lignes et écritures réduites : `reduire_ligne`, `reduire_ecriture`).
- Migration 009 : `pennylane_lignes`, `pennylane_ecritures` (contenu jsonb réduit), `pennylane_etat` (dernière lecture, dernière relecture complète, bornes, taille de page) ; aucun accès `anon` / `authenticated`.
- `publier_supabase.py` : `lire_magasin` (False si migration absente), `preparer_magasin` (par modifications si relecture complète de moins de 7 jours, dernière lecture de moins de 27 jours, période demandée incluse dans la période lue ; sinon motif), `ecrire_magasin` (complet : état effacé d'abord, réécrit en dernier ; modifications : ajouts, mises à jour, suppressions), après publication.
- Tests : `tests/test_lot18d_increment.py` (9 : résultat identique à une relecture complète, balance différente, journal des écritures absent, journal indisponible, taille de page, lecture par identifiants, événements, choix du mode de lecture, deux synchronisations de suite avec une base simulée) ; droits des tables dans `tests/lot18/test_lot18_droits.py`.
- À vérifier au premier essai réel : format des éléments du journal des modifications (`id` / `operation`) et concordance de la balance de Pennylane (brouillard compris ou non).
- Correctif 18d (25 novembre 2026, premier essai réel) : balance « différente sur 150 compte(s) » à chaque fois (relecture complète) ; relecture et écriture des 35 863 lignes conservées en 26 à 57 s chacune. Corrections : `_balance_identique` rattache nos comptes au plus long numéro de la balance Pennylane qui les commence (comptes de tiers regroupés sous le collectif), compare avec puis sans les écritures en brouillard, et décrit les écarts sans montant (nombre de comptes par nature et racine à deux chiffres) ; contrôle aussi fait après une lecture complète (`controle_balance_lecture_complete`, diagnostic). Migration 010 : `pennylane_magasin` (écritures compressées zlib + base64, morceaux de 900 000 caractères, `pennylane_etat.morceaux`), remplace `pennylane_lignes` et `pennylane_ecritures` ; `lire_magasin` refuse des morceaux incomplets (relecture complète) ; `ecrire_magasin` réécrit tout à chaque synchronisation (état effacé d'abord, écrit en dernier, `derniere_complete` conservée en lecture par modifications). Lettrage conservé sans l'url quand les `ids` sont fournis.

## Lot 19 - STATUT : réalisé, étape 1 (consolidé KPI) ; jetons chiffrés retirés au lot 23
Décision : `docs/decisions/0013-consolide-kpi-et-jetons-par-dossier.md`. Mise en route : `docs/lot19_mise_en_route.md`.
- Consolidé KPI (Données externes) : onglet « Données KPI » de `Consolide_KPI_<année>.xlsx` reconnu (`estConsolide`, `validerConsolide` dans le gabarit) ; import limité au périmètre choisi ; rattachement par code Mews (`residences.code_mews`, préfixe du nom Mews) depuis l'aperçu ; 22 mesures de base (`IMPORT_KPI`, entrées `consolide`, `modele: False` hors du modèle de saisie du lot 15) ; ratios jamais importés, contrôlés (`RATIOS_CONSOLIDE`, écart > 0,1 %) ; structure invalide = tout refusé, valeur illisible ou quantité négative = écartée et listée ; montants `CA_...` signés ; seules les valeurs nouvelles ou modifiées sont envoyées ; statuts des mois (`kpi_mois`) dans la grille « Suivi des mois » et le détail des calculs ; historique (`depots_kpi`) ; groupes du fichier `GR-SEG-`, `GR-REG-`, `GR-RM-`, `GR-RGP-` (création et mise à jour, groupes manuels jamais touchés). Lectures par pages de 1 000 lignes (`lireTout`).
- Jetons Pennylane : le mécanisme des jetons chiffrés dans le navigateur a été **retiré** (lot 23, décision 0017, migration 014). Le jeton en lecture seule reste dans les secrets GitHub (`PENNYLANE_TOKEN_PILOTE` pour `PENNY-TEST`) ; `lancer-synchro` ne traite plus que des synchronisations ; plus de `cryptography`, de `PENNYLANE_CLE_PRIVEE`, de `cle_jetons` ni de `connexions_pennylane`. Dossiers autres que `PENNY-TEST` : « non connectée » (garde-fous `fictif` et `DOSSIERS_AUTORISES` inchangés).
- Base : `migrations/011_kpi_consolide_et_connexions.sql` ; `migrations/014_retrait_jetons_chiffres.sql` retire ses tables de jetons et la colonne `synchronisations.type`.
- Tests : `tests/lot19/test_lot19_droits.py` (base, sans les tests de jetons retirés au lot 23) ; `controler_test.ts` (Deno).
- Limites : rattachement des vraies résidences impossible tant qu'elles ne sont pas dans la base (étape 2) ; le moteur Python ne lit pas encore les mesures importées ; synchronisation multi-dossiers réelle non construite (étape 2) ; lecture du consolidé par SheetJS chargé depuis cdnjs.

## Lot 20 - STATUT : réalisé (suivi KPI paramétrable)
Décision : `docs/decisions/0014-suivi-kpi-parametrable.md`. Mise en route : `docs/lot20_mise_en_route.md`.
- Catalogue (`kpi_catalogue`) : données (valeur mensuelle importée, code stable, `signe` positif ou signé) et indicateurs (facteur x somme(numérateur) / somme(dénominateur), jamais importés), rubrique, ordre, unité, sens, seuil, colonne du consolidé, actif. Modèles de suivi (`kpi_modeles` : Tourisme, Seniors, Étudiants) ; modèle de chaque résidence (`residence_modele`, proposé d'après l'activité : `MODELE_PAR_ACTIVITE`). Contrôles dans la base (formule sur données existantes, donnée utilisée ou importée protégée, code et type figés) et journal écrit par la base (`kpi_journal`). Signe des valeurs importées contrôlé par le catalogue (trigger `controle_signe_mesure`).
- Catalogue de départ : `interface/catalogue_kpi.py` (source unique ; `sql_amorce()` = bloc de la migration 012, vérifié par `tests/test_lot20_catalogue.py` ; reprend exactement les colonnes et ratios du consolidé du lot 19).
- Page : Paramètres KPI (éditeur, contrôles, modèles, journal ; configuration du moteur en bas, `parametresMoteur`), tableau de bord « Indicateurs suivis » (`PAGES.suivi`, `valeurIndicateur` : ratio de sommes sur les couples résidence-mois complets, couverture signalée ; détail `EXPLIQUER.ind`), modèle Excel (`construireModeleExcel`, `validerModeleKpi`, format `ZENITUDE-MODELE-KPI v1`, une feuille par modèle, ligne `#codes`). Consolidé du lot 19 lu d'après le catalogue (`colonne_consolide`). Démonstration locale : catalogue de départ et modifications dans le navigateur.
- Tests : `tests/test_lot20_catalogue.py` (4), `tests/lot20/test_lot20_droits.py` (5, base), `tests/test_lot20_page.py` (7, navigateur, dont fichier Excel relu par openpyxl). Simulateur de base : `range` et `limit`.
- Correctifs : boutons de l'aperçu des dépôts KPI (variable partagée, lot 19) ; test du rechargement automatique (lot 18c) rendu effectif.
- Limites : indicateurs du moteur (classeur) non encore remplacés par le catalogue ; export Excel de la page « Indicateurs suivis » par le mécanisme du lot 17 (tableaux affichés) ; pas de comparaison budget ; le moteur Python ne lit pas encore les mesures importées.

## Lot 21 - STATUT : réalisé (allègement des pages d'import, modèle Mixte)
Décision : `docs/decisions/0015-allegement-des-pages-d-import.md`. Mise en route : `docs/lot21_mise_en_route.md`.
- Arrivée sur Import et paramètres, Import comptable (`etat` initial) ; retour après synchronisation inchangé.
- Historiques à 5 lignes + « Voir plus » (`voirPlus(cle, n)`, clés `histoTout`, `depotsTout`, `journalTout`).
- Données externes : seul le modèle du catalogue (`blocExportModele` : exporter, remplir, redéposer ; `rendreDepot`, `brancherDepot`, `refusDepot`). Retirés : modèle de saisie et CSV du lot 15 (`validerImport`, `lireCsv`, `modeleCsv`, `generer_modele_import.py`, `modeles/`), consolidé du lot 19 (`validerConsolide`, rattachement Mews, groupes du fichier, statuts des mois), grille des mesures disponibles. Tables `kpi_mois` et `residences.code_mews` conservées sans usage.
- Paramètres KPI : modèle `MIXTE` (migration 013, `catalogue_kpi.py` ; amorce de la 012 = `sql_amorce()` sans Mixte, état final vérifié par `tests/lot21/test_lot21_base.py`) ; configuration du moteur et colonne du consolidé retirées de la page.
- Tests : `tests/test_lot21_page.py` (5), `tests/lot21/test_lot21_base.py` (2) ; tests retirés avec les fonctions supprimées (lot 15 : 4, lot 19 : 6).

## Lot 22 - STATUT : réalisé (période d'import N-1 + N)
Décision : `docs/decisions/0016-periode-d-import-n-1-et-n.md`. Mise en route : `docs/lot22_mise_en_route.md`.
- Connecteur : `REGLE_N1_N`, `periode_regle(exercices, aujourdhui)` (début de N-1 -> fin de N, exercices réels du dossier ; sans exercice précédent : N seul) ; `extraire(..., regle=)` ; `rapport["regle"]`, `rapport["exercices_importes"]`, `rapport["anticipees"]` (lignes datées après le jour, mois, sans montant) ; nouvel exercice = relecture complète (motif) même en lecture par modifications.
- `publier_supabase.py` : règle par défaut (synchronisation depuis la page et publication automatique) ; mois explicites d'une demande toujours acceptés ; mois de `parametres_import` ignorés ; source publiée avec `regle`, `exercices_importes`, `anticipees`, `lignes_anterieures`.
- Page Import comptable : cadre « Période importée » (`textePeriodeImport`) à la place des mois ; écritures anticipées (cadre Options, colonne du tableau des résidences) ; historique « N-1 + N ».
- Tests : `tests/test_lot22_periode.py` (6), `tests/test_lot22_page.py` (3) ; tests des lots 18b adaptés (menus de dates retirés).
- Limites : frise du site bornée au jeu de démonstration (lignes antérieures comptées) ; écritures anticipées affichées dans les mois « projection » (dernier mois importé de la démonstration).

## Lot 24 - STATUT : réalisé (comptabilité du siège, trésorerie prévisionnelle)
Décision : `docs/decisions/0018-comptabilite-du-siege-et-tresorerie-previsionnelle.md`. Mise en route : `docs/lot24_mise_en_route.md`.
- Référence : `zenitude/comptabilite/fees.py` (CA selon la règle de la résidence, du groupe ou tous les comptes 7 ; règles datées taux / montant / retour au groupe ; arrondi au centime demi loin de zéro ; répartition sur le montant arrondi ; instantané de clôture ; rubriques et règles de départ, `sql_amorce()` = amorce de la migration 015).
- Page (section Comptabilité avant Trésorerie) : `cp_ca` (CA résidences × mois, au centime), `cp_parametrage` (règle de CA, rubriques, grille des versions, journal), `cp_fees` (tableau du mois, clôture, réouverture, CA modifié après clôture, CSV) ; détail des calculs `ca`, `fee`. Calcul dans la page comme la décision 0002 (`calculerFees`, `caMois`, `regleApplicable`, `appliquerTaux` en BigInt).
- Trésorerie : `tr_previsions` (administrateurs) : solde comptable du jour, pièces ouvertes à l'échéance sur le compte principal, prévisions saisies, virements faits non comptabilisés, point bas, virements proposés dans une même résidence (minimum puis plafond) ; détail `tp`. Plafond `solde_max` dans Comptes bancaires.
- Base : migration 015 (règles par ligne, journal par la base, clôture non modifiable, contrôles des rubriques) ; démonstration locale dans le navigateur (`zen-compta`, `zen-treso-prev`).
- Tests : `tests/test_lot24_fees.py` (6), `tests/test_lot24_page.py` (4, dont page = Python sur toute la démonstration), `tests/test_lot24_page_en_ligne.py` (2), `tests/lot24/test_lot24_droits.py` (5) ; `test_lot17_page.py` adapté (menu).
- Limites : solde comptable et non bancaire temps réel ; FEES non reportés en décaissements prévus ; pas d'écriture de refacturation vers Pennylane.


## Lot 25 - STATUT : réalisé (socle de données et missions Claude)
Décision : `docs/decisions/0019-socle-de-donnees-et-missions-claude.md`. Mise en route : `docs/lot25_mise_en_route.md`. Guide : `docs/missions_claude.md`.
- Principe : le logiciel fournit les chiffres réels standardisés (résidence ou groupe) ; Claude analyse ; hypothèses, scénarios et livrables sont dans les missions, jamais dans le logiciel ni dans le paquet.
- Référence : `zenitude/socle/paquet.py` (`construire`, `definition`, `empreinte`, `texte_mission`) ; ligne de commande `python -m zenitude.socle paquet --perimetre GROUPE --du 2025-10 --au 2026-09 [--synthese] --sortie paquet.zip`. Définition publiée dans les données communes (clé `socle` : fichiers, contrôles, LISEZ-MOI, règles communes des missions).
- Paquet : LISEZ-MOI.md, MISSION.md (si mission), CSV (residences, cr_gestion_mensuel, cr_gestion_periode, groupe_cr_gestion, groupe_residences, balance_mensuelle, balance_fin, tiers_soldes, fournisseurs_mensuel, banque_mensuel, kpi_mensuel, controles ; en complet : ecritures, banque_mouvements) et synthese.xlsx (page seulement). Montants en centimes entiers écrits en euros, chiffres réels sans ajustement, case vide = non disponible. Contrôles C01 à C10 = constats.
- Traçabilité : référence `PQ-000001` posée par la base à l'inscription au journal (avant le téléchargement ; en ligne, pas de téléchargement sans inscription), empreinte SHA-256 des CSV (`socleSha256` dans la page = `hashlib`), document produit noté ensuite.
- Page (Rapports) : `claude` (paquet, contrôles, historique), `missions` (code, catégorie, consignes, livrables, versions, recherche, archivage, copie) ; `rapports` devient « Plaquettes » (à venir). Fonctions : `socleConstruire`, `socleFinaliser`, `socleClasseur`, `socleTelecharger`, `missionEnregistrer`, `paquetInscrire`, `paquetNoterResultat`. `zipper` accepte des fichiers binaires et un type.
- Base : migration 016 (`missions_claude` versionnée par la base, `missions_versions`, `paquets_claude` : seuls `resultat` et `resultat_note` modifiables, par l'auteur ou un administrateur ; ajout limité aux résidences du parc) ; démonstration locale dans le navigateur (`zen-missions`, `zen-paquets`).
- Tests : `tests/test_lot25_socle.py` (11), `tests/test_lot25_page.py` (8, dont page = Python à l'octet près sur 4 périmètres et périodes, avec anomalies fictives), `tests/lot25/test_lot25_droits.py` (2).
- Limites : pas de lien direct entre le logiciel et Claude (paquet joint à la main ; connecteur en lecture seule envisageable plus tard) ; factures en pièces jointes, baux et budgets de CA hors paquet ; données réelles vers Claude soumises à l'accord DSI et DAF.


## Lot 26 - STATUT : réalisé (DSN et indicateurs sociaux)
Décision : `docs/decisions/0020-dsn-et-indicateurs-sociaux.md`. Règles : `docs/dsn.md`. Mise en route : `docs/lot26_mise_en_route.md`.
- Principe : la DSN (Silae, nominative) est lue dans le navigateur, jamais envoyée ; seuls des totaux par SIRET et par mois sont enregistrés, plus une clé anonyme par arrêt de travail. Réservé aux administrateurs.
- Référence : `zenitude/social/dsn.py` (`analyser`, `lire`, `entete`, `agreger`, `jours_arret`) ; centimes, centièmes d'heure, millièmes d'ETP. Codes NEODeS à confirmer sur un premier fichier Silae.
- Page : Import et paramètres, `so_import` (dépôt multi-fichiers, aperçu, rattachement SIRET → résidence, remplacement, suppression, journal) ; section Social : `so_synthese`, `so_effectifs`, `so_absences`, `so_controle` (brut DSN ↔ 641, tolérance 1 % ou 1 €). Fonctions : `dsnAnalyser`, `dsnAgreger`, `dsnJoursArret`, `dsnCouple`, `dsnSomme`, `dsnRatio` ; détail `EXPLIQUER.dsn`, `EXPLIQUER.dsnr`. Section masquée sans page autorisée (`dessinerMenu`). `barres` accepte `unite: "nb"`.
- Base : migration 017 (`dsn_etablissements`, `dsn_mois` unique par SIRET et mois, `dsn_journal` écrit par la base ; résidence imposée par le rattachement ; contenu nominatif refusé) ; démonstration locale dans le navigateur (`zen-dsn`).
- Données fictives : `python tests/generer_dsn.py` (13 DSN dans `interface/demo/dsn/`, brut = 641 de la démonstration, anomalies volontaires).
- Tests : `tests/test_lot26_dsn.py` (6), `tests/test_lot26_page.py` (3, dont page = Python à l'octet près sur les 13 fichiers), `tests/lot26/test_lot26_droits.py` (3, base).
- Limites : pas de lecture des DSN fractionnées ni des annulations (type 04) ; absences hors arrêt de travail non comptées ; ancienneté limitée aux contrats présents dans la DSN ; comptes 641 et 64 à valider (provisions de congés payés).

## Lot 27 - STATUT : réalisé (détail des salaires et indicateurs de pilotage)
Décision : `docs/decisions/0021-detail-des-salaires-et-indicateurs-de-pilotage.md`. Règles : `docs/dsn.md`. Mise en route : `docs/lot27_mise_en_route.md`.
- Référence : `zenitude/social/dsn.py` version 2 : `contenu.salaries` (ligne pseudonymisée par salarié : `pseudonyme`, `normaliser_emploi`, `mois_entre`), arrêts avec `sal`. Page identique à l'octet près (`dsnPseudonyme`, `dsnNormEmploi`, `dsnMoisEntre`).
- Page : Social `so_remun` (regroupement poste, famille, niveau, statut, contrat ; matrice par ancienneté, niveau, résidence ou contrat ; égalité femmes-hommes ; nuage salaire / ancienneté ; détail `EXPLIQUER.sal`), `so_productivite` (`dsnProdLigne`, détail `EXPLIQUER.prod`), `so_paie` (`dsnControles`, `DSN_SMIC`, `DSN_SEUILS`), `so_budget` ; Import et paramètres `so_postes` (`dsnPoste`, `DSN_FAMILLES`). Observations salarié-mois : `dsnObs`, statistiques : `dsnStats`.
- Base : migration 018 (`dsn_postes` journalisé, administrateurs ; contrôle du contenu : aucune clé nominative dans `salaries`, 3 Mo par mois au plus).
- Données fictives : `tests/generer_dsn.py` (grille de postes HCR, salaire de base stable, complément au 641 en heures sup. et primes, anomalies SMIC et variation).
- Tests : `tests/test_lot27_page.py` (4), `tests/lot27/test_lot27_droits.py` (2, base).
- Limites : données pseudonymisées (validation RGPD avant un fichier réel) ; SMIC et seuils dans la page ; niveau = rubrique S21.G00.40.041 selon le paramétrage Silae ; paquet pour Claude (lot 25) sans les données sociales.

## Lots 28 à 30 - STATUT : réalisé (analyse des écarts)
Décision : `docs/decisions/0022-analyse-des-ecarts.md`. Règles : `docs/analyse_ecarts.md`. Mise en route : `docs/lot28_mise_en_route.md`.
- Référence : `zenitude/analyse/ecarts.py` (`analyser(donnees, dossiers, mois, reference, seuils)` : natures, cascade, volume et prix, fournisseurs, coherence, benchmark, constats). Références `n1`, `prec`, `moy12` (facteur appliqué par ligne de base avant les totaux). Résidence retenue seulement si la comptabilité couvre la période ET la référence.
- Page : section `analyse` après Tableaux de bord ; pages `an_constats`, `an_natures`, `an_cascade`, `an_volume`, `an_fournisseurs`, `an_anomalies`, `an_coherence`, `an_social` (administrateurs, DSN), `an_benchmark`, `an_parametres`. Moteur `anCalculer` identique à Python (vue réelle) ; vue ajustée par `soldes` ; `anSocial` (S1 à S4) dans la page seulement. Détail des calculs : `EXPLIQUER.anc` (écart), `anr` (référence), `ane` (période − référence). Export Excel du lot 17 sur toute la section.
- Suivi : `anSuiviEnregistrer` (statut, commentaire, montant au moment du commentaire), modale `anModale` ; seuils `anParamEnregistrer` ; démonstration locale : `zen-ecarts`, `zen-analyse-param`.
- Paquet d'écarts pour Claude : `anFichiers`, `anConstruirePaquet`, `anInscrire` (journal `paquets_claude`, niveau `ecarts`), `anTelechargerPaquet`.
- Base : migration 019 (`ecarts_suivi`, `ecarts_journal` écrit par la base, `analyse_parametres` une ligne ; `paquets_claude.niveau` accepte `ecarts`).
- Tests : `tests/test_lot28_ecarts.py` (9), `tests/test_lot28_page.py` (10, dont page = Python sur 6 périmètres et références), `tests/lot28/test_lot28_droits.py` (4, base). Jeu d'anomalies : `tests/donnees_lot28.py`.
- Limites : pas de comparaison au budget ; contrats Zeendoc non reliés ; seuils et ratios à recaler sur données réelles.

## Lot 31 - STATUT : réalisé (page Société)
Décision : `docs/decisions/0023-societes-modifiables.md`. Mise en route : `docs/lot31_mise_en_route.md`.
- Page : « Résidence » devient « Société » (menu, `TYPES.residence`). `PAGES.residence` : liste (`socListeHtml`, recherche par nom ou code, archivées sur demande, sociétés « en attente de données »), gestion des groupes et classements (`socGestionHtml`, `socModaleGroupe`), journal ; fiche : identité + noms et codes des autres outils (`socIdentHtml`), exercices N-2 à N+2 + « Voir plus » (`socExercicesHtml`), groupes de la société (`socGroupesHtml`), cinq derniers ajustements avec date et auteur (`socAjustementsHtml`), historique.
- État : `SOC` (res, ids, cls, grp, liens, journal) ; `socCharger`, `socAppliquer` (fiche de la base appliquée aux résidences publiées, périmètres recomposés selon les règles d'`assemblerDonnees` ; sans modification, périmètres identiques à l'octet près), `socExecuter` (contrôles `socControle` identiques à la base, puis `SOC_OPS` : base ou navigateur `zen-societes`). Sociétés archivées hors du choix et du déroulant. Codes des autres outils reconnus à l'import KPI (`parCode`).
- Base : migration 020 (colonnes de fiche et archivage sur `residences`, `residence_identifiants` unique par outil et code, `classements` exclusifs, `groupes.classement_id`, groupe d'un parc non supprimable, `societes_journal` écrit par la base). Création, archivage, dossier Pennylane : administrateurs ; autres champs et codes : administrateur ou collaborateur sur son parc.
- Tests : `tests/test_lot31_page.py` (7), `tests/test_lot31_page_en_ligne.py` (2), `tests/lot31/test_lot31_droits.py` (4) ; `test_lot16_page.py` et `test_lot17_page.py` adaptés (libellé Société).
- Limites : groupes et fiche de la configuration publiée non modifiables dans la page (valeurs de départ) ; une société créée n'a de chiffres qu'après la publication suivante.

## Lot 32 - STATUT : réalisé (éditeur de prompt et bibliothèque commune)
Décision : `docs/decisions/0024-editeur-de-prompt-et-bibliotheque-commune.md`. Mise en route : `docs/lot32_mise_en_route.md`.
- Référence : `zenitude/socle/prompt.py` (`SECTIONS` : 15 champs, bloc, ordre dans le prompt, obligatoire, question, exemple, défaut ; `SOURCES`, `VARIABLES`, `FIN_PROMPT` ; `vide`, `remplacer`, `assembler`, `controler` (mode `modele` ou `usage`), `texte_prompt`, `depuis_texte_libre`). Publiée dans `socle.prompt` (données communes). `texte_mission(..., valeurs)` remplace les variables.
- Page : Rapports, `prompt` (éditeur : modèle ou utilisation, variables, champs « à compléter à chaque utilisation », qualité, aperçu, enregistrement, copie, .md, paquet) ; `missions` devient « Bibliothèque de prompts » (format, auteur, Utiliser, Dupliquer, conversion d'une mission en texte libre, historique « Prompts utilisés », Réutiliser). Fonctions : `promptAssembler`, `promptControler`, `promptRemplacer`, `promptTextePrompt`, `promptValeurs`, `promptOuvrir`, `promptInscrire`, `missionPeutModifier`, `missionPourPaquet` (paquet avec la saisie). Démonstration locale : `zen-missions`, `zen-prompts-util`.
- Base : migration 021 (`missions_claude.format`, `structure`, `cree_par` figé ; versions avec structure ; création par toute personne active, modification par l'auteur ou un administrateur, suppression par un administrateur ; `prompts_utilisations` : référence PR-000001, jamais modifiée, lecture de ses lignes ou administrateur).
- Tests : `tests/test_lot32_prompt.py` (6), `tests/test_lot32_page.py` (4, dont page = Python), `tests/test_lot32_page_en_ligne.py` (2), `tests/lot32/test_lot32_droits.py` (2, base) ; `tests/lot25/test_lot25_droits.py` adapté (création par tous).

## Lot 33 - STATUT : réalisé (rapport d'activité)
Décision : `docs/decisions/0025-rapport-d-activite.md`. Mise en route : `docs/lot32_mise_en_route.md` (§ 4).
- Page : Rapports, `rapport_activite` (première page de la section) : cartouche, l'essentiel (règles, sans IA), 8 cartes, tableau de pilotage (`RAP_IND` : période, N-1, évolution, cumul de l'exercice), 12 mois, détail par résidence, indicateurs suivis, trésorerie, social (administrateurs), points d'attention. Arrêté : mois, cumul de l'exercice, réglette ; fin au plus le dernier mois importé (`rapPeriode`). Résidence à comptabilité incomplète écartée et signalée (`rapAnalyse`). PDF : `rapImprimer` (impression du seul rapport, `@media print`), une page par résidence en option.
- Aucun calcul officiel nouveau : montants de `tableauJS`, `resultatFen`, `sommeMesure`, `TR`, DSN, `anCalculer` ; ratios de sommes.
- Tests : `tests/test_lot33_page.py` (4) ; rapport en lecture seule dans `tests/test_lot32_page_en_ligne.py`.
- Limites : frais de personnel = MEN + PERS_HB + CF_REST (à valider) ; pas de génération en lot de fichiers séparés ; données réelles après publication des vraies résidences.

## Lot 34 - STATUT : réalisé (Rapports simplifiés, rapport mensuel de pilotage)
Décision : `docs/decisions/0026-rapports-simplifies-et-rapport-mensuel.md`. Mise en route : `docs/lot34_mise_en_route.md`.
- Menu Rapports : `rapport_activite` (« Rapport mensuel ») et `prompts` (« Prompts Claude »). Retirées : `prompt`, `missions`, `claude`, `rapports` (Plaquettes).
- `PAGES.prompts` : vue `liste` (`promptListe` : bibliothèque, versions, archivés sur demande, historique `promptBlocUtilisations` et `socleBlocHistorique`) et vue `edition` (`promptEdition` : modèle ou utilisation ; à l'utilisation, copie et paquet `socleTelecharger` avec `SOC.usage`). `PR.vue`. Création en texte libre retirée ; une mission libre s'utilise ou se convertit à l'ouverture.
- `promptControler` (et `prompt.controler`) : à l'utilisation, seuls les champs à compléter sont contrôlés.
- Rapport : `rapPageHtml` (tableau de bord `rapFeux`, `rapCartesHtml` avec `rapSpark`, `rapMessages` ; `rapResidencesHtml` ; `rapTableIndic` ; `rapTableCR` ; `rapChargesMouvements` ; `rapPersonnelHtml` ; `rapTreso`/`rapTresoHtml` ; `rapGraphesHtml` ; `rapAttentionHtml` ; `rapGlossaireHtml`). Comparaisons N-1, mois précédent (mode mois) et cumul de l'exercice (`rapAnalyse`, `rapLigne`, `rapLigneCR`), toujours sur les résidences complètes sur les deux périodes. Seuils des feux : `RAP_SEUILS`. Impression : règles `@media print`, A4.
- Tests : `tests/test_lot25_page.py` (parcours par Prompts Claude), `tests/test_lot32_page.py`, `tests/test_lot32_page_en_ligne.py`, `tests/test_lot33_page.py` (5) adaptés.

## Lot 35 - STATUT : réalisé (rapport mensuel : sans écarts comptables, cartes lisibles)
Décision : `docs/decisions/0027-rapport-mensuel-sans-ecarts-comptables-et-cartes-lisibles.md`.
- Retirés : section « Points d'attention », `rapAttentionHtml`, `rapEcartsAttente`, `rapSpark`. `rapQualite` (complétude seulement) alimente le feu « Fiabilité des données » ; `rapObjectifs` (seuils du catalogue) passe dans « À surveiller ».
- `rapRef12` : moyenne des mois précédents (jusqu'à 12, mode mois), ratio de sommes ou montant mensuel moyen (`rapCumulatif`) ; repli des feux (`rapFeux(A, T)`) et de `rapMessages` quand N-1 manque.
- Cartes : `rapMiniBarres` (12 barres, mois du rapport en orange, moyenne en pointillé, axe et plage en HTML), comparaisons M-1, N-1, moyenne.
- Tests : `tests/test_lot33_page.py` (6).

## Lot 36 - STATUT : réalisé (mise en page contrôlée du rapport mensuel)
Décision : `docs/decisions/0028-mise-en-page-controlee-du-rapport.md`.
- Personnel : tableau `rapDsnHtml` (`RAP_DSN`, `rapDsnVal` : `dsnSomme`, `dsnRatio`) à la place des cartes de la section Social.
- Mise en page : textes des cartes à la ligne (`.rap-plage`, `.rap-cmp`), grille souple, tableaux dans `.rap-defile`, tableaux compacts sous 1 200 px et à l'impression ; compte de résultat sans M-1.
- Règle : tout contenu du rapport passe `tests/test_lot33_page.py::test_mise_en_page` (aucun débordement, police ≥ 8,5 px, colonnes ≥ 34 px, pas de défilement sauf téléphone, à 1 400, 1 000, 760, 390 px et en A4).
- Tests : `tests/test_lot33_page.py` (13).

## Lot 37 - STATUT : réalisé (KPI importés prioritaires dans le rapport)
Décision : `docs/decisions/0029-kpi-importes-prioritaires-dans-le-rapport.md`.
- `RAP_KPI` (TO→TO_RES, PM→PM, REVPAR→REVPAR, DMS→DMS, PDJ→CAPTAGE_PDJ), `rapKpiCat`, `rapKpi` : KPI du catalogue seul quand il suit le périmètre, sinon KPI de la configuration. « Autres KPI importés » sans les indicateurs repris.
- Tests : `tests/test_lot33_page.py` (14).

## Lot 38 - STATUT : réalisé (graphiques du rapport selon la réglette)
Décision : `docs/decisions/0030-graphiques-du-rapport-selon-la-reglette.md`.
- `rapMoisGraphes` (mois réalisés de la réglette, 24 au plus ; moins de 3 mois : 12 mois jusqu'au mois du rapport) remplace `rapDouzeMois` dans `rapCartesHtml` et `rapGraphesHtml` ; `rapLibGraphes` pour le titre et la légende.
- Tests : `tests/test_lot33_page.py` (15).

## Lot 39 - STATUT : réalisé (suivi des loyers)
Décision : `docs/decisions/0031-suivi-des-loyers.md`. Règles : `docs/loyers.md`. Mise en route : `docs/lot39_mise_en_route.md`.
- Principe : suivi global par résidence (jamais par copropriétaire) ; hypothèses de loyer à montants annuels HT datés, loyer officiel choisi par période, négociations validées par une personne habilitée ; comparaison officiel / comptabilisé (classe 6) / payé (compte 5).
- Référence : `zenitude/loyers/calcul.py` (`Loyers` : `charge` (arrondis répartis sur 12 mois), `officielle`, `echeances_dues` (périodicité, terme, décalage, TVA), `comptabilise`, `paiements` (lettrage avec une facture de loyer, tiers bailleurs), `analyser` (premier dû premier payé, alertes L1 à L4)) ; `donnees_demo`, `sql_demo` (= fin de `scripts/donnees_test.sql`).
- Page : section `loyers` après Comptabilité ; `lo_suivi` (mois, trimestre, période ; échéancier), `lo_alertes` (commenter, ignorer, rétablir), `lo_references` (hypothèses, montants datés, loyer officiel daté, comparaison par exercice ; vue groupe), `lo_negociations`, `lo_parametres` (comptes, seuils, réglages par résidence, habilitations, journal). Calcul `loAnalyser` identique à Python ; détail `EXPLIQUER.loy`, `EXPLIQUER.loa`. État `LO`, local `zen-loyers` (départ `D.loyers_depart`, non publié).
- Base : migration 022 (`loyers_parametres`, `loyers_residences`, `loyers_hypotheses`, `loyers_paliers`, `loyers_officiel`, `loyers_negociations`, `loyers_suivi`, `loyers_habilitations`, `loyers_journal` écrit par la base ; `negocie_loyers()`, `saisit_loyers(d)` ; `loyers_valider_negociation` tout ou rien ; décision définitive).
- Tests : `tests/test_lot39_loyers.py` (6), `tests/test_lot39_page.py` (3, dont page = Python sur 2 jeux et 4 périodes), `tests/test_lot39_page_en_ligne.py` (3), `tests/lot39/test_lot39_droits.py` (3, base) ; `test_lot17_page.py` adapté (menu).
- Limites : règlement groupé loyer + autre facture compté en entier ; pas encore relié à la Trésorerie prévisionnelle, aux Budgets ni au paquet pour Claude.

## Lot 40 - STATUT : réalisé (import et export Excel des loyers, loyers à venir en trésorerie)
Décision : `docs/decisions/0032-import-excel-des-loyers-et-tresorerie.md`. Règles : `docs/loyers.md`. Mise en route : `docs/lot40_mise_en_route.md`.
- Page : Loyers de référence, « Exporter en Excel » (`loExportFeuilles` : Loyers, Loyer officiel, Lisez-moi) et « Importer un fichier » (`loImportAnalyser` : contrôle de tout le fichier, une erreur bloque tout ; `loImportCharge` : seulement ce qui change ; `loModaleImport` : aperçu ; en local `loImportLocal`, en ligne `rpc("loyers_importer")`). Jamais de suppression.
- Trésorerie : `loDecaissementsPrevus` dans `fluxPrevus` (type `loyer`, compte principal, mois après le dernier mois importé), case `tp-loyers` (`etat.tpLoyers`).
- Base : migration 023 (`loyers_importer(jsonb)`, SECURITY INVOKER, une transaction, règles de la migration 022 ; loyer officiel réservé aux personnes habilitées).
- Tests : `tests/test_lot40_page.py` (3), `tests/test_lot39_page_en_ligne.py` (+1), `tests/lot40/test_lot40_droits.py` (2, base).

## Lot 41 - STATUT : réalisé (module Budget, lots B1 à B5 du cahier des charges)
Décision : `docs/decisions/0033-module-budget.md`. Règles : `docs/budget.md`. Mise en route : `docs/lot41_mise_en_route.md`.
- Référence : `zenitude/budget/calcul.py` (`mul_div`, `repartir`, `base_n1`, `hypothese`, `taux_mensuels`, `reconduction`, `ca_driver`, `vendues`, `cv_driver`, `masse_salariale`, contrôles).
- Page : section `budgets` : `bu_pilotage`, `bu_saisie` (grille compte × mois par bloc, activité, masse salariale, collage Excel, répartition, modèle Excel par bloc), `bu_hypotheses`, `bu_cr`, `bu_controles` (C1 à C7), `bu_arbitrages`, `bu_parametres`. État `BU`, local `zen-budget`. Pré-remplissage `buPreremplir`, recalcul `buCalculerLignes`/`buRecalculer`, workflow `buEtape` (local : `buEtapeLocal`, mêmes règles que la base). Détail : `EXPLIQUER.bu`, `EXPLIQUER.bucr`.
- B5 : `PAGES.an_budget` (Analyse des écarts), colonnes Budget et Écart de `tableauFinancier` (`buColonnesFin`, seulement si une version validée couvre la période), `buRapportHtml` dans le rapport mensuel, `buFichierPaquet` dans le paquet pour Claude.
- Base : migration 024 (tables `budget_*`, `budget_ouvrir`, `budget_etape`, `budget_saisit`, `budget_ligne_du_compte`, interdits du cahier des charges, journal écrit par la base). Lecture au démarrage : `lireBudget`, `appliquerBudget`.
- Tests : `tests/test_lot41_budget.py` (5), `tests/test_lot41_page.py` (3), `tests/test_lot41_page_en_ligne.py` (2), `tests/lot41/test_lot41_droits.py` (4, base).
- Limites : B6 (atterrissage, forecast, N+2 à N+5) à définir ; pièce jointe = lien ; budget du paquet hors empreinte.

## Lot 42 - STATUT : réalisé (J0 du cahier des charges : simplification et ergonomie)
Décision : `docs/decisions/0034-j0-simplification-et-ergonomie.md`. Mise en route : `docs/lot42_mise_en_route.md`.
- Bloc « Lot 42 » à la fin du code de l'application (`interface/gabarit.html`, avant le démarrage) : `J0_RUBRIQUES`, `SOUS.accueil` …
  `SOUS.administrer` ([page, libellé, groupe]) ; `MENU` remplacé ; `allerA` accepte toujours les anciennes sections
  (`j0SectionDe`) ; page réservée aux administrateurs → première page autorisée du même groupe ; `exportable()` évalué
  avec la section d'origine (`j0SectionOrigine`). Pages retirées du menu : `J0_RETIREES` (code conservé).
- Pages : `PAGES.accueil` (fonctions du rapport mensuel : `rapAnalyse`, `rapFeux`, `rapCartesHtml`, `rapMessages`),
  `PAGES.saisies` (`j0Saisies` : `COUV`, `MESURES_IMP`, KPI calculables, `DSN.mois`, `anCalculer` + `anSuiviDe`,
  `loAlertesActives`, `BU.contrib`) ; compteur `#j0-nb-saisies` ; mois analysé `j0MoisAnalyse`.
- Recherche `j0OuvrirRecherche` (Ctrl + K, `#btn-recherche`) ; renvois `j0Renvois` (MutationObserver sur `#contenu`,
  `[data-aller="rubrique|page"]`, `data-aller-d` change de résidence) ; fil d'Ariane `#j0-fil`, date `#j0-date`.
- Raccourci « Cumul de l'exercice » (réglette repliée et « Mois analysé » retirés au lot 43) ; `ruban()` avec écart N-1
  (`j0Comparaison`, `J0_SENS`) ; `rapFeuxHtml` avec symbole et mot.
- CSS : gris `--mut` / `--faible` relevés (≥ 4,5:1), tailles < 12 px portées à 12 px hors règles `rap-` ; bloc CSS « Lot 42 ».
- `generer_site.py` : `ANNEE` déduite du dernier mois importé (remplacé au lot 44 par le dernier mois arrêté par
  société ; `ZENITUDE_DERNIER_MOIS` et `DEMO_DERNIER_MOIS` supprimés).
- Tests : `tests/test_lot42_page.py` (9) ; tests des lots 16, 17, 21, 26, 28 et 31 adaptés à la nouvelle navigation.
- Limites : fusion des présentations du résultat et des KPI dans le moteur (J1) ; colonne « dont ajustements » ;
  dernier mois arrêté par résidence (J2) ; tests utilisateurs (U17) à mener sur ce J0.

## Lot 43 - STATUT : réalisé (période unique et lots des résidences)
Décision : `docs/decisions/0035-periode-unique-et-lots.md`. Règles : `docs/lots.md`. Mise en route : `docs/lot43_mise_en_route.md`.
- Règle : **la réglette est le seul réglage de période**. Toute nouvelle page de chiffres lit `fenetre()` et figure dans
  `PAGES_PERIODE` ; aucune page n'ajoute son propre choix de mois. Exceptions : `L43_SANS_REGLETTE` (imports,
  référentiels, paramètres, saisie du budget). Mois réalisés : `l43Realises()` ; accueil et mes saisies : `j0Periode()`.
- Bloc « Lot 43 » (après le bloc du lot 42) : `l43ModeRapport` (rapport : mois / cumul / période déduits de la réglette),
  `cpMoisRef` (FEES : dernier mois réalisé, `etat.cpMois` prioritaire), `PAGES.an_budget` (période), `PAGES.externes`
  (modèle KPI sur la réglette), `PAGES.lissage` (exercice du dernier mois), `PAGES.resultat` (`blocFinancier` de la
  période puis comptes publiés), `grilleCouverture` et `PAGES.controle` (mois de la réglette ; `D.couverture` publiée sur
  tous les mois des écritures), `PAGES.lo_negociations` (en cours toujours ; décidées si date d'effet dans la période, `etat.loNegTout`).
  `reglerFenetre` et `choisirExercice` effacent `etat.cpMois`, `etat.modDebut`, `etat.modFin`.
- Lots : `zenitude/lots/calcul.py` (`controler`, `etat_mois`, `serie`, `capacite`, `cumuler`, `donnees_demo`) ; page :
  `LOTS`, `lotsCharger`, `lotsControler`, `lotsEtatMois`, `lotsSerie`, `lotsCumuler`, `lotsBlocHtml` (en tête de
  `PAGES.residence`), `lotsModale`, `lotsModaleListes`, `lotsAgir` ; local `zen-lots` (départ `D.lots_depart`, non publié) ;
  en ligne `lireLots` / `appliquerLots` au démarrage, `D.lot43`.
- Base : migration 025 (`lots_typologies`, `lots_motifs`, `lots_situations`, `lots_journal` ; contrôles des lignes,
  auteur et journal posés par la base). `reinitialiser_base_test.sql` et `installation_supabase.sql` à jour.
- Tests : `tests/test_lot43_lots.py` (4), `tests/test_lot43_page.py` (6, dont page = Python), `tests/lot43/test_lot43_droits.py` (3, base) ;
  `test_lot33_page.py` adapté (rapport piloté par la réglette).
- Finitions visuelles (CSS « Lot 43 : finitions visuelles ») : cellule d'actions `td.aj-actions` gardée en cellule de tableau, nombres
  et boutons jamais coupés, `small` ≥ 12 px, adresse e-mail seule d'une cellule non coupée (`.j0-mail`), ruban sans débordement.
  Règle : `tests/test_lot43_page.py::test_finitions_visuelles_sur_toutes_les_pages` passe toutes les pages du menu à 1 180 px
  (aucun débordement, texte ≥ 12 px hors rapport imprimable, cellules et boutons intacts) ; une nouvelle page doit le passer.
  Ne jamais mettre `display:flex` sur un `td` : envelopper les boutons dans un `div`.
- Limites : lots pas encore dénominateurs des indicateurs (J2) ; pas d'import Excel des situations.

## Lot 44 - STATUT : réalisé (exercices, historique FEC, période sans date figée, réglette lisible)
Décision : `docs/decisions/0036-exercices-historique-et-periode.md`.
- Exercices : `exercices_tous.csv` (dossier, début, fin, durée, clôture, origine) ; `exercices.csv` garde l'exercice de
  référence du moteur. `zenitude/connecteurs/historique.py` : `fusionner` (FEC après la source principale, à-nouveaux),
  `rangs` (N-k… N+1, projection), `dernier_mois_auto`. Connecteur Pennylane : `rapport["exercices_liste"]`, règle
  `periode_regle` = début de N-1 sans limite (`SANS_LIMITE`).
- FEC : `zenitude/connecteurs/fec.py` (`lire`, `vers_ecritures`), migration 026 (`historique_fec`,
  `historique_fec_morceaux`, `fec_deposer`, `fec_retirer`) ; `publier_supabase.lire_historiques` ; page : bloc
  « Historique avant Pennylane » d'Import comptable (`blocFec`, `fecLire`, `fecDeposer`).
- Dernier mois arrêté : `residence["dernier_mois"]` (`arretes.csv` sinon automatique) ; page : `majDernierMois` dans
  `rendre`, `dernierMoisPerim` (plus ancien du périmètre), `D.meta.dernier_mois_importe` suit le périmètre.
- Réglette : `vueReglette` (36 mois, `REG_MAX`), `etat.regTout`, `etat.regLibre` ; regroupement `decouper`,
  `grainEffectif`, `etat.grain` (« Détail ») ; `tableauFinancier`, `graphe` et `barres` (`opts.mois`, `agg`).
- Tests : `tests/test_lot44.py` (11), `tests/test_lot44_page.py` (6), `tests/lot44/test_lot44_droits.py` (3) ;
  tests des lots 18, 18b, 18d, 22 et 42 adaptés (lignes antérieures reprises, règle sans limite).
- Limites : clôture mensuelle saisie (J2) ; un FEC par exercice ; KPI Mews des exercices repris à importer.

## Lot 45 - STATUT : réalisé (dépôt direct de l'export du tableau de bord Mews)
Décision : `docs/decisions/0037-depot-export-mews-bi.md`. Mise en route et composition du tableau Mews : `docs/lot45_mise_en_route.md`.
- Données externes : `estExportMewsBi` (onglet « Export info » + feuille « Property name »), `validerExportMewsBi`
  (même structure de résultat que `validerModeleKpi` : aperçu `rendreDepot`, enregistrement `brancherDepot`, historique
  `depots_kpi`). Colonnes reconnues par intitulé : `MEWS_BI_COLONNES` (ajouter une ligne pour une nouvelle colonne,
  jamais par position) ; ventilation : voir lot 46 ; `LOTS_HOT` =
  capacité / jours. Rattachement : `codeMewsDe` (code avant « - » ; un nom réduit à un code, ex. `RES-TEST`, est gardé entier), `parCodeMews` (code Mews de la fiche, codes « Mews »,
  autres codes, dossier). Résidence inconnue = point d'attention, pas un refus.
- Correctif Paramètres KPI : « Enregistrer » (`cat-ok`) et « Proposer » utilisaient la variable `b` partagée de
  `brancherCatalogue`, réaffectée ensuite (null quand toutes les résidences ont un modèle) : TypeError, rien ne
  s'enregistrait. Règle : dans un gestionnaire, utiliser `this` ou une variable propre, jamais `b`.
- Tests : `tests/test_lot45_page.py` (4, données fictives, dont le correctif).
- Limites : `CA_MEWS_FB` à créer dans Paramètres KPI ; taxe de séjour mal classée dans Mews non isolable ; SAP hors
  Mews (modèle du catalogue). Seniors et PDJ : voir lot 46.

## Lot 46 - STATUT : réalisé (seniors et petit-déjeuner depuis l'export Mews)
Décision : `docs/decisions/0038-seniors-et-pdj-depuis-mews.md`. Mise en route : `docs/lot46_mise_en_route.md`.
- Tout vient de Mews sauf le CA SAP (XIMI). Seniors = catégories d'espace « GLS » (métriques `Capacity GLS`,
  `Occupied in GLS`, clients et réservations filtrés sur les catégories d'espace GLS) et catégories comptables
  « - SENIOR » ; PDJ = catégories « Petit-déjeuner… » (CA et `Product volume`). Neuf métriques renommées ajoutées
  au tableau Mews « Test KPI - CDG ».
- `MEWS_BI_COLONNES` : colonnes avec `id` (ordre significatif, `vide0` = cellule vide vaut 0) ; `deriverMewsBi`
  calcule les données du catalogue une seule fois par résidence et par mois, après lecture de toutes les feuilles
  (hôtelier = total − seniors). `MEWS_BI_HOTELIERS` supprimé : totaux importés pour tous les modèles.
- Tests : `tests/test_lot46_page.py` (3, données fictives) ; `tests/test_lot45_page.py` adapté.
- Limites : Téléassistance Senior classée en « autres seniors » (à confirmer) ; une nouvelle catégorie GLS ou
  « - SENIOR » créée dans Mews doit être ajoutée aux filtres des métriques.


## Lot 47 - STATUT : réalisé (classement des comptes de CA tourisme / seniors)
Décision : `docs/decisions/0039-plan-comptable-ca-seniors.md`.
- `LIGNES_EBITDA` (`interface/generer_site.py`) : `LG_SEN` = compte 70611 et sous-comptes (par numéro, même sans
  libellé), 7062 « SENIOR », 7091, 70630009 ; les autres comptes 706… « - SENIOR » (services : conduite, ménage,
  frais de dossier, linge, SAP 7063…) passent en `CA_DIV` (règle `706:SENIOR`), le parking senior en `CA_PARK`.
  Avant : `7061:SENIOR` envoyait ces services dans l'hébergement senior.
- Lot 48 : services seniors en ligne `SRV_SEN` (annexes), restauration découpée `REST_HOT` / `REST_SEN`.
- Tests : `tests/test_lot47.py` (2) ; `tests/test_lot15.py` adapté (70611 sans libellé = `LG_SEN`).

## Lot 48 - STATUT : réalisé (une source par vue pour les indicateurs)
Décision : `docs/decisions/0040-source-unique-des-indicateurs.md`. Migration : `migrations/027_lignes_ca_seniors.sql`.
- CR de gestion : `SRV_SEN` « Services seniors » (7063, 706 « SENIOR ») dans `CA_ANN` ; `CA_REST` devient le total de
  `REST_HOT` (701, 7011, 7074, « RESTAU ») et `REST_SEN` (701 « SENIOR », 70630010). Bloc budget « CA » et lignes de
  budget déjà saisies mis à jour par la migration 027.
- Indicateurs du catalogue : `valeurIndicateur(ind, ds, ms, aj)` ; vue Réel = données Mews ; vue Ajusté = montants
  remplacés par le CR de gestion ajusté (`IND_AJUSTE`, `montantCompta`, cache `CPT_MOIS` vidé par `ajVider`),
  volumes Mews. CA restaurant, PDJ et SAP restent Mews / modèle dans les deux vues.
- KPI du moteur (Synthèse, Rapport, Comparaison…) : `resultatFen` prend la valeur de l'indicateur du catalogue
  équivalent (`KPI_CAT` : TO-SEN→TO_RES, PRIX-MOYEN→PM, REVPAR, REVPAC, DMS, CAPTAGE-PDJ→CAPTAGE_PDJ) ; le détail du
  calcul renvoie à celui du catalogue. Sans catalogue (migration 012 absente), formule du moteur inchangée.
- « Indicateurs suivis » a désormais le choix de vue (retirée de `PAGES_SANS_VUE`) et affiche la source.
- Tests : `tests/test_lot48_page.py` (2) ; `tests/test_lot47.py` adapté (3).

## Lot 49 - STATUT : réalisé (comptes, profils types et droits par domaine)
Décision : `docs/decisions/0041-comptes-profils-et-droits.md`. Migration : `migrations/028_comptes_et_droits.sql`.
Mise en route : `docs/lot49_mise_en_route.md`. Demandé hors gel (décision 0034) : socle de sécurité, comme J1.
- Domaines (`droits_domaines`, codes fixes) : ACTIVITE, COMPTA, ANALYSE, TRESORERIE, BUDGET, LOYERS, SOCIAL, RAPPORTS,
  REFERENTIELS ; niveaux aucun < consulter < modifier < valider. Page → domaine dans `droits_pages` (modifiable).
- Profil type (`profils_types`, 14 de départ repris du tableau des acteurs) : type de compte, périmètre « tous »,
  niveau par domaine, pages ouvertes / fermées. Compte (`profils`) : code, libellé, profil, périmètre ; exceptions
  `comptes_domaines`, `comptes_pages`. Le rôle suit le profil (déclencheur).
- Calcul : `niveau_pour(email, domaine)` ; administrateur = valider ; lecture plafonnée à consulter ; compte sans profil
  ni exception = NULL, règles des lots précédents inchangées (`a_droit` vrai, `a_droit_explicite` faux).
- Base : lecture restreinte (règle RESTRICTIVE `droits_domaine`) et écriture gardée (déclencheur `droits_domaine`,
  `garde_droit_domaine`) par table ; validation (loyers, budget) au niveau valider ; DSN ouverte aux comptes qui ont
  Social explicitement ; `voit_residence` / `voit_groupe` acceptent le périmètre « tous ».
- Chiffres publiés : `donnees_residences_lire()` retire le détail des écritures des comptes de personnel
  (`droits_comptes_sociaux`, 64 au départ) sans Social et les soldes bancaires sans Trésorerie ; lecture directe de la
  table fermée à ces comptes.
- Garde-fous : pas de retrait de ses propres droits d'administrateur ; au moins deux administrateurs actifs ; journal
  `droits_journal`. Admin : `droits_effectifs()`. Page : `mes_droits()`.
- Page : `pageVisible`, `sousVisibles`, `allerA` (bloc « Lot 49 » du gabarit), bandeau « Consultation seule », page
  Administrer › Comptes et droits (`ad_droits`). `administration.html` : onglets Comptes et parcs, Profils types, Pages et
  domaines, Journal des droits.
- Une nouvelle page s'ajoute aussi dans `droits_pages` (migration) : `tests/test_lot49_page.py` le vérifie.
- Tests : `tests/lot49/test_lot49_droits.py` (9, base) ; `tests/test_lot49_page.py` (8) ; `tests/test_lot43_page.py`
  adapté (`ad_droits` sans réglette).
