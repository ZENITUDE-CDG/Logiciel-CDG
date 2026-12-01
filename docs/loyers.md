# Règles du suivi des loyers (lot 39, décision 0031)

Référence : `zenitude/loyers/calcul.py`. La page (`interface/gabarit.html`, « Lot 39 : loyers ») applique les mêmes
règles ; `tests/test_lot39_page.py` le vérifie. Montants en centimes. Une absence de donnée n'est jamais zéro.

## Loyers de référence
- Hypothèse : résidence, libellé, type (`initial`, `tribunal`, `negocie`, `budget`, `autre`), périodicité (M, T, S, A
  = 1, 3, 6, 12 mois), terme (`echoir`, `echu`), décalage (−3 à 12 mois), première période, taux de TVA.
- Montant daté (palier) : montant annuel HT à partir d'un mois. En vigueur au mois M : le plus récent <= M.
- Charge du mois : A/12 au centime, arrondis répartis pour que 12 mois consécutifs d'un même montant redonnent
  exactement A : arrondi(A × (k+1)/12) − arrondi(A × k/12), k = rang du mois depuis l'effet, modulo 12.
- Loyer officiel : choix daté (résidence, hypothèse, à partir de). Loyer attendu du mois = charge de l'hypothèse
  officielle ce mois-là ; sinon non calculable.

## Échéances
- Les périodes commencent tous les L mois depuis la première période. Échéance due au premier mois de la période
  (à échoir) ou au mois suivant sa fin (échu), plus le décalage.
- HT = somme des charges des mois de la période (mois sans montant exclus) ; TTC = HT × (1 + TVA), au centime.
- Une échéance compte si l'hypothèse est officielle au premier mois de sa période.

## Comptabilisé et payé
- Comptabilisé = débit − crédit des comptes de loyer (préfixes, 6132 par défaut ; propres à une résidence possible ;
  exclusions possibles).
- Payé = crédit − débit des comptes de banque (512 par défaut) des pièces qui portent un compte de loyer, ou une ligne
  fournisseur (40…) lettrée avec une facture de loyer, ou une ligne fournisseur d'un tiers déclaré bailleur.
- Mois après le dernier mois importé, ou sans aucune écriture : non calculable.

## Retards et alertes
- Suivi depuis le premier mois importé de la résidence (ou le mois choisi) jusqu'à l'arrêté (dernier mois réalisé de
  la réglette). Paiements imputés aux échéances dans l'ordre. En retard : reste > 0 et échéance due au plus tard à
  l'arrêté moins la tolérance (1 mois par défaut).
- Tolérance d'écart = max(seuil en €, seuil en % du montant attendu).
- L1|résidence|mois : premier mois réalisé de la période sans loyer attendu.
- L2|résidence|début|fin : |comptabilisé − officiel| > tolérance sur une période du bail terminée, entièrement dans la
  période affichée et le suivi.
- L3|résidence|mois dû|début : reste à payer d'une échéance en retard > tolérance de l'échéance.
- L4|résidence|arrêté : payé − dû depuis le début du suivi > tolérance de la dernière échéance.
- Statuts : à traiter, expliqué, à corriger, ignorée (masquée par défaut). Le montant au moment du commentaire est
  gardé : « montant modifié » s'affiche s'il a changé depuis.

## Droits (migration 022)
| Action | Qui |
|---|---|
| Lire | toute personne active, résidences de son parc |
| Hypothèses, montants datés, commentaires d'alerte, proposer une négociation | administrateur ; collaborateur ou personne habilitée sur son parc |
| Loyer officiel, valider ou refuser une négociation | administrateur ; personne habilitée sur son parc |
| Supprimer une hypothèse, paramètres, réglages par résidence, habilitations | administrateur |

## Import et export Excel (lot 40, décision 0032)
- Feuille « Loyers » : Code résidence, Résidence (information), Hypothèse, Type, Paiement, Terme, Décalage (mois),
  Première période, TVA (%), À partir de, Montant annuel HT (€), Motif. Une ligne par montant daté ; les colonnes de
  l'hypothèse sont identiques sur toutes ses lignes. Ligne sans mois ni montant : hypothèse seule.
- Feuille « Loyer officiel » (facultative) : Code résidence, Résidence, Hypothèse officielle, À partir de, Motif.
- Hypothèse reconnue par résidence + libellé (casse ignorée, hypothèses archivées exclues) ; montant par mois d'effet ;
  choix officiel par résidence + mois. Ajout ou modification seulement, jamais de suppression. Une erreur : rien.

## Trésorerie (lot 40)
- Décaissement prévu = échéance TTC du loyer officiel due un mois postérieur au dernier mois importé, datée du 1er du
  mois dû (ou de la date de référence si elle est plus tardive), sur le compte principal. Case « Loyers à venir ».
