# Lot 49 - Mise en route : comptes, profils types et droits

1. Déposer sur GitHub les fichiers de l'archive (mêmes chemins).
2. Supabase : exécuter `migrations/028_comptes_et_droits.sql` dans l'éditeur SQL. Rejouable. Rien ne change pour les
   comptes existants tant qu'aucun profil ne leur est donné.
3. Vérifier qu'il y a au moins deux administrateurs actifs (la base l'exige ensuite pour toute modification).
4. **Administration › Profils types** : relire les 14 profils de départ (niveaux par domaine, pages), les ajuster.
5. **Administration › Comptes et parcs** : pour chaque compte, choisir le profil, saisir code et libellé, le périmètre
   (celui du profil, toutes les résidences ou parc attribué). Bouton **Droits…** : exceptions par domaine et par page.
6. **Administration › Pages et domaines** : rattachement de chaque page à un domaine ; préfixes des comptes de
   personnel (64 au départ ; ajouter par exemple 621 si besoin).
7. Contrôle : se connecter avec un compte non administrateur (ou demander à un DS) et ouvrir
   **Administrer › Comptes et droits** : niveaux par domaine et pages visibles.
