# 0024 - Éditeur de prompt structuré et bibliothèque commune (lot 32)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (30 novembre 2026), phase test, données fictives.

## Contexte

Les missions du lot 25 sont des textes libres, écrits et modifiés par les seuls administrateurs. Chacun rédige ses
prompts à sa façon : les rendus de Claude varient d'une personne à l'autre. Le contrôle de gestion veut un éditeur où
chaque utilisateur répond à une question par champ (contexte, mission, règles, périmètre, temporalité, données,
hypothèses, contrôle des données, finalité, livrable, destinataires), avec une structure de prompt toujours la même,
et une bibliothèque commune de modèles réutilisables par tous.

## Décision

1. **Un prompt structuré est une mission** (`missions_claude`, `format = 'structure'`, champs dans `structure`) :
   même code stable, même versionnement, même lien avec les paquets du lot 25. Le prompt assemblé est gardé dans
   `consignes` et sert tel quel dans MISSION.md. Les missions en texte libre restent possibles et se convertissent.
2. **Quinze champs** : les onze demandés, plus Méthode, Forme et ton, Informations manquantes et Exemple de rendu.
   Sept sont obligatoires (contexte, mission, périmètre, temporalité, données, finalité, livrable).
3. **Ordre fixe dans le prompt**, pensé pour Claude : rôle, contexte, objectif, destinataires, périmètre, période,
   données, hypothèses, méthode, règles, contrôles, informations manquantes, livrable, forme, exemple, puis une
   vérification « Avant de livrer ». Un champ vide est omis. Référence : `zenitude/socle/prompt.py` ; la page
   (`promptAssembler`, `promptControler`) produit le même texte et les mêmes contrôles (test).
4. **Variables** `{{perimetre}}`, `{{periode}}`, `{{exercice}}`… remplacées par le ruban et la réglette au moment de
   l'utilisation (simple remplacement de texte, invariant 6). **Champs « à compléter à chaque utilisation »** : le
   modèle reste figé, seule la saisie change.
5. **Source des données** au choix : paquet du logiciel (règles communes du lot 25 ajoutées), fichiers joints ou
   connecteurs de Claude (lecture seule demandée).
6. **Bibliothèque commune** : toute personne active lit, utilise, duplique et crée ; l'auteur ou un administrateur
   modifie et archive ; seul un administrateur supprime (remplace la règle « administrateurs seulement » du lot 25).
7. **Journal des utilisations** (`prompts_utilisations`) : référence PR-000001 posée par la base et citée dans le
   texte copié, périmètre, période, champs saisis, paquet éventuel. Jamais modifié ; lecture : ses lignes,
   administrateur : toutes. Aucun montant.
8. Le logiciel n'appelle toujours aucun service d'IA (invariant 10) : le prompt est copié ou joint par la personne.

## Conséquences

- Migration 021 (rejouable). Sans elle, la page fonctionne en lecture et la copie se fait sans référence.
- Valeurs par défaut issues du premier prompt rédigé par le contrôle de gestion : réponses synthétiques, questions
  posées au début si une information indispensable manque, rubrique absente = détail facultatif.
