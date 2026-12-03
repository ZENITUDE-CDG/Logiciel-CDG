# 0039 - Classement des comptes de CA tourisme / seniors (lot 47)

## Contexte
Pour calculer les indicateurs en vue Ajusté à partir de la comptabilité, le CA hébergement tourisme doit être
séparé du CA hébergement senior. Le plan comptable Pennylane est commun au groupe (relevé sur Bourgoin-Jallieu,
Bordeaux et Annecy, décembre 2026) : la distinction se fait par des comptes distincts, libellés « - SENIOR ».

| Comptes | Libellé Pennylane | Ligne du CR de gestion |
|---|---|---|
| 7061, 70610001 (no show), 70610004/5 (UE, DOM), 70615001 (annulation) | HEBERGEMENT… | Court séjour (`CT_SEJ`) |
| 7062 | LONG SEJOUR | Long séjour (`LG_SEJ`) |
| 70621 | LONG SEJOUR ETUDIANT | Long séjour étudiant (`LG_ETU`) |
| 70611, 70611001 | HEBERGEMENT - SENIOR, HEBERGEMENT CS - SENIOR | Long séjour senior (`LG_SEN`) |
| 70610009, 70612001, 70613001-3, 70614001, 7063…, 70650002-6 | … - SENIOR (conduite, promenade, ménage, frais de dossier, SAP, linge) | CA divers (`CA_DIV`) |
| 70640002 | PARKING - SENIOR | CA parking (`CA_PARK`) |
| 70110004, 70130002, 70130005, 70130006 | PETIT DEJEUNER / RESTAURATION … - SENIOR | CA restauration (`CA_REST`) |

## Décision
- `LG_SEN` reconnaît le compte 70611 par son numéro (aussi quand l'export ne donne pas le libellé).
- La règle `7061:SENIOR`, qui envoyait les services aux seniors (7061xxxx « - SENIOR ») dans l'hébergement senior, est
  remplacée par `706:SENIOR` en CA divers ; la règle la plus longue l'emporte (7062:SENIOR reste en `LG_SEN`).

## Conséquences
- CA hébergement tourisme comptable = `CT_SEJ` + `LG_SEJ` + `LG_ETU` ; CA hébergement senior = `LG_SEN`.
- Le CA hébergement senior baisse et le CA divers augmente du montant des services seniors : à vérifier par le
  contrôle de gestion sur une résidence mixte (ex. Bourgoin-Jallieu).
- Restauration seniors non séparée (reste dans `CA_REST`) : à traiter avec la vue Ajusté des indicateurs.
