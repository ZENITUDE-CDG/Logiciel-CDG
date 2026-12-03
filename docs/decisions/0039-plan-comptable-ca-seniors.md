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
| 70610009, 70612001, 70613001-3, 70614001, 7063…, 70640002, 70650002-6 | … - SENIOR (conduite, promenade, ménage, frais de dossier, SAP, parking, linge) | Services seniors (`SRV_SEN`, lot 48) |
| 70110004, 70130002, 70130005, 70130006, 70630010 | PETIT DEJEUNER / RESTAURATION … - SENIOR | Restauration seniors (`REST_SEN`, lot 48) |
| 7011, 70111, 70110001-3, 7013…, 7014… | Petit-déjeuner, carte, menus | Restauration hôtelière (`REST_HOT`, lot 48) |

## Décision
- `LG_SEN` reconnaît le compte 70611 par son numéro (aussi quand l'export ne donne pas le libellé).
- La règle `7061:SENIOR`, qui envoyait les services aux seniors (7061xxxx « - SENIOR ») dans l'hébergement senior, est
  remplacée par `706:SENIOR` (Services seniors depuis le lot 48) ; la règle la plus longue l'emporte (7062:SENIOR reste en `LG_SEN`).

## Conséquences
- CA hébergement tourisme comptable = `CT_SEJ` + `LG_SEJ` + `LG_ETU` ; CA hébergement senior = `LG_SEN`.
- Le CA hébergement senior baisse et le CA divers augmente du montant des services seniors : à vérifier par le
  contrôle de gestion sur une résidence mixte (ex. Bourgoin-Jallieu).
- Lot 48 : « CA restauration » = Restauration hôtelière + Restauration seniors ; Services seniors dans les annexes.
