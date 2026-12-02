# Lot 41 - Module Budget (décision 0033)

## 1. GitHub
Déposer le contenu de l'archive en gardant les dossiers (nouveaux : `zenitude/budget/`, `tests/lot41/`), puis
**Commit changes**. Vérifier les deux coches vertes dans Actions.

## 2. Supabase : migration 024
**SQL Editor** : coller tout `migrations/024_budget.sql`, **Run** (« Success. No rows returned »). Rejouable. La base
n'est pas remise à zéro. Sans la migration, les pages Budgets affichent « Migration 024 non appliquée ».

## 3. Rôles
**Budgets, Paramètres du budget**, « Rôles budget des personnes » : adresse (compte existant dans Administration) et
rôle. Les administrateurs ont déjà la main du contrôle de gestion. Donner « DAF / Direction » à la personne (ou aux
personnes) qui valident. Le parc de chaque personne (Administration) limite toujours ce qu'elle voit et saisit.

## 4. Essai sur la résidence pilote
1. **Pilotage de campagne**, **Nouvelle campagne** : mois de départ (ex. 2026-10) et dates limites.
2. **Ouvrir** le budget de la société : pré-rempli (réel N-1 retraité, KPI, DSN ou comptabilité, loyers, FEES).
3. **Hypothèses** : inflation, revalorisation… puis **Recalculer** dans la saisie.
4. **Lancer** les contributions ; chaque service saisit ses blocs et **dépose** ; la revue DR, l'arbitrage, la
   proposition, la validation (direction) et la clôture se font dans **Contrôles et validation** et le pilotage.
5. **Compte de résultat budgété**, puis **Analyse des écarts, Écarts au budget** et le rapport mensuel une fois validé.
