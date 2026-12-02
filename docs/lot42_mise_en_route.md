# Lot 42 - J0 : simplification et ergonomie (décision 0034)

## 1. GitHub
Déposer le contenu de l'archive à la racine du dépôt en gardant les dossiers, puis **Commit changes**.
Vérifier la coche verte de « Tests et publication » dans **Actions**. Aucune migration Supabase.

Facultatif (nettoyage, section 5 du cahier des charges) : supprimer dans GitHub les fichiers devenus inutiles
`lot18_consigne_claude_code.md`, `.github/workflows/test-pennylane.yml`,
`.github/workflows/test-pennylane-structure.yml` et `.github/workflows/test-pennylane-balance.yml`
(diagnostics de la connexion Pennylane de novembre, remplacés par « Synchro Pennylane »).

## 2. Ce qui change pour les utilisateurs
| Avant | Après |
| --- | --- |
| Arrivée sur Import comptable | Arrivée sur l'**Accueil** : situation du mois, saisies en attente, accès rapides |
| 11 rubriques par source | 7 entrées par usage : Accueil, Mes saisies, Piloter, Analyser, Contrôler, Prévoir, Administrer |
| Saisies dispersées | **Mes saisies** : tout ce qui manque pour le mois, par résidence, avec un bouton « Ouvrir » |
| Pas de recherche | **Ctrl + K** ou bouton « Rechercher » : pages, résidences, indicateurs |
| « Corrigez dans Paramètres KPI » sans lien | Bouton « Ouvrir Paramètres KPI → » |
| Réglette sur quelques pages | Réglette sur toutes les pages de chiffres, raccourci « Cumul de l'exercice » (lot 43) |
| KPI sans comparaison | KPI de la synthèse avec écart à N-1 et sens écrit |
| Feux de couleur | Feux avec symbole et mot (favorable, à surveiller, défavorable) |
| Petits textes gris clair | Textes plus grands, contrastes conformes WCAG AA |

Où sont passées les pages : voir le tableau de la section 3, ou chercher son nom avec Ctrl + K.

## 3. Correspondance des pages
| Ancienne place | Nouvelle place |
| --- | --- |
| Tableaux de bord | Piloter (Synthèse, Indicateurs suivis, Compte de résultat, Équilibre financier) ; Contrôle des données dans Contrôler |
| Rapports | Rapport mensuel dans Piloter ; Prompts Claude dans Analyser > Outils |
| Analyse des écarts | Analyser > Écarts ; Anomalies, cohérences et seuils dans Contrôler et Administrer |
| Social | Analyser > Social ; contrôles de paie dans Contrôler ; Import DSN et postes dans Administrer |
| Ajustements | Contrôler > Ajustements |
| Comptabilité | Contrôler > Comptabilité du siège ; paramétrage des FEES dans Administrer |
| Trésorerie, Loyers, Budgets | Prévoir |
| Société, Import et paramètres | Administrer (Imports, Référentiels, Paramètres) |
| Indicateurs hôteliers, Écarts Réel → Ajusté, Sections analytiques, Paie et comptabilité (Social), Base budget (Social) | Retirées du menu (doublons) |

## 4. Publication réelle : dernier mois arrêté
Le dernier mois de comptabilité arrêtée n'est plus écrit dans le code. Pour une publication sur données réelles,
ajouter dans GitHub (Settings > Secrets and variables > Actions > Variables) la variable `ZENITUDE_DERNIER_MOIS`
(ex. `2026-11`) : les workflows « Tests et publication » et « Synchro Pennylane » la lisent déjà. Sans elle, le calendrier du jeu de démonstration
(octobre 2026) s'applique. La clôture mensuelle par résidence (jalon J2) remplacera ce réglage.

## 5. Vérifier
1. Se connecter : arrivée sur « Bonjour … » (Accueil).
2. Ctrl + K, taper « loyer », Entrée : Suivi des loyers s'ouvre.
3. Mes saisies : choisir le mois, cliquer « Ouvrir » sur une ligne : la résidence change et l'écran s'ouvre.
4. Piloter > Synthèse : chaque carte KPI indique l'écart à N-1 (ou « N-1 non disponible »).
