# Lots 32 et 33 - Éditeur de prompt, bibliothèque commune, rapport d'activité (décisions 0024 et 0025)

La base n'est PAS remise à zéro.

## 1. GitHub
Déposer le contenu de l'archive en gardant les dossiers (nouveau : `tests/lot32/`), puis **Commit changes**.
Vérifier les deux coches vertes dans Actions (la publication ajoute la structure des prompts aux données).

## 2. Supabase : migration 021
**SQL Editor** : coller tout `migrations/021_editeur_de_prompt.sql`, **Run** (« Success. No rows returned »).
Rejouable. Sans elle : prompts structurés non enregistrables, copie sans référence d'utilisation.

## 3. Essai de l'éditeur (Rapports, Éditeur de prompt)
1. Remplir les champs (bouton **Reprendre l'exemple** pour voir le niveau attendu), cocher **À compléter à chaque
   utilisation** sur les champs qui changent (souvent Contexte). Insérer `{{perimetre}}` ou `{{periode}}` avec les
   boutons de variables.
2. Lire la **Qualité du prompt** (erreurs en rouge, conseils en gris) et l'**Aperçu**, puis **Enregistrer dans la
   bibliothèque**.
3. **Bibliothèque de prompts** : **Utiliser** un modèle, compléter, **Copier pour Claude** (référence PR-… dans le
   texte et dans « Prompts utilisés ») ou **Préparer le paquet avec ce prompt** (MISSION.md complété).
4. Avec un compte collaborateur ou lecture seule : créer un prompt, vérifier qu'un prompt d'un collègue se
   duplique mais ne se modifie pas.

## 4. Essai du rapport (Rapports, Rapport d'activité)
1. Choisir une résidence, puis le groupe : même présentation ; pour un groupe, tableau par résidence.
2. **Arrêté** : Mois, Cumul de l'exercice, Période de la réglette (fin au dernier mois importé au plus).
3. **Télécharger en PDF** : choisir « Enregistrer au format PDF ». Pour un groupe, cocher **Ajouter une page par
   résidence** pour obtenir le consolidé et une page par résidence dans le même fichier.
4. Directeur de site ou régional : créer son compte en **lecture seule** dans Administration et lui attribuer sa
   résidence ou son groupe : il voit son rapport en se connectant.

## 5. Limites
- Rapport sur données fictives tant que les vraies résidences ne sont pas publiées.
- Bloc social (DSN) visible des administrateurs seulement ; découpage des frais de personnel à valider.
- Un PDF par périmètre : pas de génération en lot de cent fichiers séparés.
