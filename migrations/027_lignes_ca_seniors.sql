-- Lot 48 (décisions 0039 et 0040) : lignes de CA du CR de gestion découpées tourisme / seniors.
-- « CA restauration » devient le total de « Restauration hôtelière » (REST_HOT) et « Restauration seniors »
-- (REST_SEN) ; nouvelle ligne « Services seniors » (SRV_SEN) dans les annexes. Rejouable sans effet.
BEGIN;

UPDATE budget_blocs
   SET lignes = '{CT_SEJ,LG_SEJ,LG_ETU,LG_SEN,CA_PARK,CA_MEN,CA_SPA,CA_INT,CA_ELEC,CA_SALLE,CA_DIV,SRV_SEN,REST_HOT,REST_SEN}',
       modifie_par = 'migration 027', modifie_le = now()
 WHERE code = 'CA' AND 'CA_REST' = ANY (lignes);

-- Lignes de budget déjà saisies sur « CA restauration » : comptes de restauration senior -> REST_SEN, autres -> REST_HOT.
UPDATE budget_lignes SET ligne_cr = 'REST_SEN'
 WHERE ligne_cr = 'CA_REST' AND (compte LIKE '70110004%' OR compte LIKE '70130002%' OR compte LIKE '70130005%'
       OR compte LIKE '70130006%' OR compte = '70630010');
UPDATE budget_lignes SET ligne_cr = 'REST_HOT' WHERE ligne_cr = 'CA_REST';
-- Services aux seniors saisis en CA divers (comptes 7063…) -> SRV_SEN.
UPDATE budget_lignes SET ligne_cr = 'SRV_SEN' WHERE ligne_cr = 'CA_DIV' AND compte LIKE '7063%';

COMMIT;
