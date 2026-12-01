-- Données de départ de la phase test (lots 12 et 13). Tout est fictif sauf les deux adresses
-- autorisées par la décision 0004. Peut être relancé sans créer de doublons.
--
-- Résidences : les huit résidences de démonstration (interface/demo, generer_demo.py), dont les
-- chiffres sont publiés par GitHub Actions (décision 0007). Les résidences de test RES-901 et
-- RES-902 du lot 12 sont supprimées (nettoyage du 23 novembre 2026).
--
-- Démonstration : Raphael est administrateur et voit tout ; Benjamin est collaborateur, son parc
-- est le groupe des résidences seniors : il ne voit que RES-003, RES-004 et RES-005.

INSERT INTO profils (email, nom, role, fictif) VALUES
  ('raphael.bracq@zenitude-groupe.com',  'Raphael Bracq',    'administrateur', false),
  ('benjamin.gagneur@zenitude-groupe.com', 'Benjamin Gagneur', 'collaborateur',  false)
ON CONFLICT (email) DO NOTHING;

DELETE FROM residences WHERE id IN ('RES-901', 'RES-902');
DELETE FROM groupes WHERE id = 'GRP-PILOTE';

INSERT INTO residences (id, libelle, dossier_pennylane, fictif) VALUES
  ('RES-001', 'Les Terrasses du Port (fictif)',  'DEMO-2001', true),
  ('RES-002', 'Le Belvédère (fictif)',           'DEMO-2002', true),
  ('RES-003', 'Les Tilleuls (fictif)',           'DEMO-2003', true),
  ('RES-004', 'Le Clos Fleuri (fictif)',         'DEMO-2004', true),
  ('RES-005', 'Les Marronniers (fictif)',        'DEMO-2005', true),
  ('RES-006', 'Campus Rive Gauche (fictif)',     'DEMO-2006', true),
  ('RES-007', 'Le Jardin des Sciences (fictif)', 'DEMO-2007', true),
  ('RES-008', 'Les Hauts de Loire (fictif)',     'DEMO-2008', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO groupes (id, libelle, fictif) VALUES
  ('GRP-SENIORS', 'Résidences seniors (fictif)', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO residence_groupe (residence_id, groupe_id) VALUES
  ('RES-003', 'GRP-SENIORS'), ('RES-004', 'GRP-SENIORS'), ('RES-005', 'GRP-SENIORS')
ON CONFLICT DO NOTHING;

INSERT INTO parcs (utilisateur_email, groupe_id)
SELECT 'benjamin.gagneur@zenitude-groupe.com', 'GRP-SENIORS'
WHERE NOT EXISTS (SELECT 1 FROM parcs
                  WHERE utilisateur_email = 'benjamin.gagneur@zenitude-groupe.com'
                    AND groupe_id = 'GRP-SENIORS');

-- Lot 39 : loyers fictifs des résidences de démonstration (zenitude/loyers/calcul.py, sql_demo).
DELETE FROM loyers_negociations WHERE dossier LIKE 'DEMO-%';
DELETE FROM loyers_officiel WHERE dossier LIKE 'DEMO-%';
DELETE FROM loyers_hypotheses WHERE dossier LIKE 'DEMO-%';
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900001, 'DEMO-2001', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900002, 'DEMO-2001', 'Loyer fixé par le tribunal', 'tribunal', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900003, 'DEMO-2001', 'Loyer négocié', 'negocie', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900004, 'DEMO-2002', 'Loyer initial (bail)', 'initial', 'T', 'echu', 0, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900005, 'DEMO-2003', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900006, 'DEMO-2004', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900007, 'DEMO-2005', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900008, 'DEMO-2005', 'Loyer budget', 'budget', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900009, 'DEMO-2006', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900010, 'DEMO-2008', 'Loyer initial (bail)', 'initial', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) OVERRIDING SYSTEM VALUE VALUES (900011, 'DEMO-2008', 'Loyer fixé par le tribunal', 'tribunal', 'M', 'echoir', 1, '2025-10', 0, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900001, 900001, '2025-10', 33000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900002, 900002, '2025-10', 31000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900003, 900003, '2026-04', 30000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900004, 900004, '2025-10', 20000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900005, 900005, '2025-10', 23500000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900006, 900006, '2025-10', 26500000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900007, 900007, '2025-10', 20600000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900008, 900008, '2025-10', 21000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900009, 900009, '2025-10', 16000000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900010, 900009, '2026-10', 16320000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900011, 900010, '2025-10', 22600000, 'fictif');
INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE VALUES (900012, 900011, '2026-01', 21500000, 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2001', 900001, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2001', 900003, '2026-04', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2002', 900004, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2003', 900005, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2004', 900006, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2005', 900007, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2006', 900009, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2008', 900010, '2025-10', 'fictif');
INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) VALUES ('DEMO-2008', 900011, '2026-01', 'fictif');
SELECT set_config('zen.loyers_validation', '1', false);
INSERT INTO loyers_negociations (dossier, objet, hypothese_id, montant_annuel, mois_effet, rendre_officielle, statut, commentaire, decision_commentaire, palier_id) VALUES ('DEMO-2001', 'Baisse demandée aux copropriétaires (fictif)', 900003, 30000000, '2026-04', true, 'validee', 'fictif', 'Accord de l’assemblée (fictif)', 900003);
INSERT INTO loyers_negociations (dossier, objet, hypothese_id, montant_annuel, mois_effet, rendre_officielle, statut, commentaire, decision_commentaire, palier_id) VALUES ('DEMO-2003', 'Renégociation à l’échéance du bail (fictif)', NULL, 22300000, '2027-01', true, 'en_cours', 'fictif', '', NULL);
SELECT set_config('zen.loyers_validation', '', false);
SELECT setval(pg_get_serial_sequence('loyers_hypotheses', 'id'), greatest((SELECT max(id) FROM loyers_hypotheses), 1));
SELECT setval(pg_get_serial_sequence('loyers_paliers', 'id'), greatest((SELECT max(id) FROM loyers_paliers), 1));
