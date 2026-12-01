# 0032 - Import et export Excel des loyers, loyers à venir dans la trésorerie (lot 40)

Date : 1er décembre 2026
Statut : décidé par le porteur du projet (1er décembre 2026), phase test, données fictives.

## Contexte

Les loyers d'une centaine de résidences existent déjà dans des fichiers Excel (Loyers_RSS.xlsx…). Les saisir un par
un dans le logiciel serait long. Les loyers à payer manquaient aussi dans la trésorerie prévisionnelle.

## Décision

1. **Export Excel** (Loyers de référence) du périmètre affiché : feuille « Loyers » (une ligne par montant daté d'une
   hypothèse, avec son calendrier de paiement et sa TVA), feuille « Loyer officiel » (choix datés), feuille
   « Lisez-moi ». Le fichier exporté sert de modèle d'import.
2. **Import** du même format. Tout le fichier est contrôlé avant d'appliquer : feuille, ligne et motif de chaque
   erreur ; **une seule erreur bloque tout** (invariant 7). L'import ajoute ou modifie (hypothèse reconnue par
   résidence et libellé ; montant reconnu par son mois d'effet) ; il ne supprime jamais. Aperçu des créations et
   modifications avant validation. Résidence reconnue par son dossier Pennylane, son code, son nom ou ses codes des
   autres outils (lot 31), et seulement dans le périmètre affiché.
3. En ligne, fonction `loyers_importer` (migration 023) : une transaction, droits de la personne connectée (règles de
   la migration 022) ; le loyer officiel reste réservé aux personnes habilitées.
4. **Trésorerie, Prévisions et virements** : case « Loyers à venir » (cochée par défaut) ; les échéances du loyer
   officiel dues après le dernier mois importé sont des décaissements prévus sur le compte principal, au 1er du mois
   dû. Les loyers déjà comptabilisés restent comptés par les pièces fournisseurs ouvertes (pas de double compte).
