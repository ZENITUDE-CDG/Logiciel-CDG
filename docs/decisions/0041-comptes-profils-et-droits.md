# 0041 - Comptes, profils types et droits par domaine (lot 49)

## Contexte
Certains comptes ne doivent pas tout voir (tableau des acteurs de décembre 2026 : administrateurs, collaborateurs,
lecteurs seuls ; droits, périmètre et onglets différents par service). Faire un accès codé par poste serait long et
rigide : l'administrateur doit pouvoir tout paramétrer lui-même (qui voit quoi), sans changer le code.

## Décision
- **Profils types** modifiables, dupliquables (Président, DG, DAF, CDG, Trésorier, Responsable comptable, Responsable
  RM, DR, DS, Responsable copropriétaires, Responsable RH et paie, RM, Comptable, RH et paie en lecture).
- **Compte** = adresse e-mail + code et libellé saisis à la main + profil + périmètre (tout le parc ou parc attribué).
  **Exceptions** par compte : niveau d'un domaine, page ouverte ou fermée. Affichage « Profil DR + 2 exceptions ».
- **Domaines de données** plutôt qu'onglets : le social couvre la DSN, le budget du personnel, la section sociale du
  rapport et le détail des écritures de personnel, quelle que soit la page.
- **Niveaux** : aucun, consulter, modifier, valider (validation des négociations de loyers et des versions de budget).
- **Vérification dans la base** (invariant 9) : règles restrictives en lecture, déclencheurs en écriture, fonction de
  lecture des chiffres publiés qui retire les données non couvertes. L'affichage des pages n'est qu'un confort.
- **Garde-fous** : un administrateur ne retire pas ses propres droits ; au moins deux administrateurs actifs ; journal.
- **Compatibilité** : un compte sans profil ni exception garde exactement les règles des lots précédents.

## Limites
- Sans le domaine Social, les totaux mensuels des comptes 64 restent visibles (le résultat et l'EBITDA restent justes) ;
  seul le détail des écritures est retiré. Une masse salariale se lit donc dans le compte de résultat.
- Les tables lues par tous les calculs (ajustements, règles de CA, catalogue KPI, lots) restent lisibles par tous ;
  seule leur écriture est gardée.
- Les rôles du module Budget (blocs par service) restent en plus des niveaux : modifier le budget demande les deux.
- La connexion (Supabase, puis Microsoft 365) se crée toujours à part, avec la même adresse.
