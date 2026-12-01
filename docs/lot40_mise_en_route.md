# Lot 40 - Import et export Excel des loyers, loyers à venir en trésorerie (décision 0032)

## 1. GitHub
Déposer le contenu de l'archive en gardant les dossiers (nouveau : `tests/lot40/`), puis **Commit changes**.
Vérifier les deux coches vertes dans Actions.

## 2. Supabase : migration 023
**SQL Editor** : coller tout `migrations/023_import_loyers.sql`, **Run**. Rejouable. Nécessite la migration 022.

## 3. Reprendre les loyers existants
1. Choisir un groupe (ou tout le groupe), **Loyers, Loyers de référence, Exporter en Excel** : on obtient le modèle,
   déjà rempli de ce qui existe.
2. Compléter la feuille « Loyers » : une ligne par montant annuel HT daté (bail initial, indexations, loyer du
   tribunal, budget…), avec le calendrier de paiement et la TVA ; la feuille « Loyer officiel » dit quelle hypothèse
   fait foi à partir de quel mois.
3. **Importer un fichier** : l'aperçu liste les créations et modifications, ou les erreurs (feuille, ligne, motif).
   Une seule erreur : rien n'est importé. Rien n'est jamais supprimé par un import.

## 4. Trésorerie
**Trésorerie, Prévisions et virements** : la case « Loyers à venir » ajoute les échéances du loyer officiel des mois
pas encore importés aux décaissements prévus (compte principal). Clic sur « Décaissements prévus » : le détail.
