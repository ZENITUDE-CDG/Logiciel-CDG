# Lot 39 - Suivi des loyers (décision 0031)

Ajoute la section **Loyers** (après Comptabilité) : Suivi des loyers, Écarts et alertes, Loyers de référence,
Négociations, Paramètres des loyers. Règles : `docs/loyers.md`. La base n'est PAS remise à zéro.

## 1. GitHub
Déposer le contenu de l'archive en gardant les dossiers (nouveaux : `zenitude/loyers/`, `tests/lot39/`), puis
**Commit changes**. Vérifier les deux coches vertes dans Actions.

## 2. Supabase : migration 022
1. **SQL Editor** : coller tout `migrations/022_loyers.sql`, **Run** (« Success. No rows returned »). Rejouable.
2. Facultatif, loyers fictifs des huit résidences de démonstration : coller la fin de `scripts/donnees_test.sql`
   (à partir de « Lot 39 : loyers fictifs »), **Run**.
Sans la migration, les pages affichent « Migration 022 non appliquée ».

## 3. Habiliter le président
**Loyers, Paramètres des loyers**, cadre « Personnes habilitées aux négociations » : saisir son adresse (son compte
doit exister dans Administration), **Habiliter**. Il valide les négociations et choisit le loyer officiel des
résidences de son parc, même avec un profil en lecture seule.

## 4. Essai
1. Choisir une résidence, **Loyers de référence**, **Nouvelle hypothèse** : bail initial, montant annuel, mois
   d'effet, paiement (mensuel, trimestriel…, à échoir ou échu, décalage), TVA ; cocher « Loyer officiel ».
2. Ajouter d'autres hypothèses (tribunal, budget) : le tableau « Comparaison des hypothèses » montre l'écart à
   l'officiel par exercice.
3. **Négociations** : proposer un nouveau montant à partir d'un mois, puis (personne habilitée) **Valider** : le
   montant entre dans l'hypothèse choisie et devient officiel à la date d'effet, sans toucher les mois antérieurs.
4. **Suivi des loyers** : officiel, comptabilisé (classe 6) et payé (compte 5) par mois, trimestre ou période ;
   cliquer un montant pour ses écritures ; échéancier et retards.
5. **Écarts et alertes** : commenter, passer en « expliqué » ou **Ignorer** (rétablir à tout moment).
6. **Paramètres des loyers** (administrateurs) : comptes de loyer et de banque, seuils, tolérance de retard ; par
   résidence, comptes propres, tiers bailleurs (codes fournisseurs Pennylane) et début du suivi.

## 5. Points à vérifier sur des données réelles
- Comptes de loyer réellement utilisés (6132, 6135, 614…) et comptes de banque.
- Lettrage des règlements des copropriétaires dans Pennylane ; sinon déclarer les tiers bailleurs.
- TVA des loyers par résidence ; seuils et tolérance de retard.
