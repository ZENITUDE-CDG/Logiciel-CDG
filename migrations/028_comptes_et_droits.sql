-- Migration 028 : comptes, profils types et droits par domaine (lot 49, décision 0041).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 027 sans remise à zéro.
--
-- Principe
--   - Un PROFIL TYPE (Président, DR, DS, Responsable RM...) porte un type de compte (administrateur, collaborateur,
--     lecture), un périmètre par défaut (tout le parc ou le parc attribué) et un niveau par DOMAINE de données :
--     aucun, consulter, modifier, valider. Les administrateurs créent, modifient et dupliquent les profils.
--   - Un COMPTE (table profils) = adresse e-mail + code et libellé saisis à la main + profil type + périmètre.
--     Des EXCEPTIONS par compte changent le niveau d'un domaine ou ouvrent / ferment une page sans toucher au profil.
--   - Un DOMAINE regroupe des données où qu'elles apparaissent (le social n'est pas que la page Social : DSN,
--     budget du personnel, section sociale du rapport, détail des écritures de personnel).
--   - La base vérifie les domaines : lecture des tables du domaine (règle restrictive) et écriture (déclencheur).
--     L'affichage des pages n'est qu'un confort : une page ouverte par erreur ne donne accès à aucune donnée.
--   - Compte sans profil type et sans exception : règles des lots précédents, inchangées (rôle et parc).
--   - Garde-fous : un administrateur ne retire pas ses propres droits ; il reste au moins deux administrateurs actifs.
--   - Toute modification des comptes, profils, parcs et droits est tracée (droits_journal).

SET client_min_messages = warning;

-- ---------------------------------------------------------------------------------------------------------
-- 1. Référentiels : domaines, pages, comptes de personnel
-- ---------------------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS droits_domaines (
    code        text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_-]{1,30}$'),
    libelle     text NOT NULL CHECK (length(btrim(libelle)) > 0),
    description text NOT NULL DEFAULT '',
    ordre       integer NOT NULL DEFAULT 0
);

-- Page du logiciel -> domaine. Une page sans domaine (Accueil, Mes saisies, Mes droits) est toujours visible.
CREATE TABLE IF NOT EXISTS droits_pages (
    page     text PRIMARY KEY CHECK (page ~ '^[a-z0-9_]{1,40}$'),
    libelle  text NOT NULL,
    rubrique text NOT NULL DEFAULT '',
    domaine  text REFERENCES droits_domaines(code) ON UPDATE CASCADE ON DELETE SET NULL,
    ordre    integer NOT NULL DEFAULT 0
);

-- Préfixes des comptes de personnel : leurs écritures ne sont détaillées qu'aux comptes qui ont le domaine Social.
CREATE TABLE IF NOT EXISTS droits_comptes_sociaux (
    prefixe text PRIMARY KEY CHECK (prefixe ~ '^[0-9]{1,8}$'),
    libelle text NOT NULL DEFAULT ''
);

-- ---------------------------------------------------------------------------------------------------------
-- 2. Profils types et exceptions
-- ---------------------------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS profils_types (
    code           text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_-]{1,30}$'),
    libelle        text NOT NULL CHECK (length(btrim(libelle)) > 0),
    type_compte    text NOT NULL CHECK (type_compte IN ('administrateur', 'collaborateur', 'lecture')),
    perimetre_tous boolean NOT NULL DEFAULT false,
    description    text NOT NULL DEFAULT '',
    ordre          integer NOT NULL DEFAULT 0,
    actif          boolean NOT NULL DEFAULT true,
    modifie_par    text,
    modifie_le     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS profils_types_domaines (
    profil_type text NOT NULL REFERENCES profils_types(code) ON UPDATE CASCADE ON DELETE CASCADE,
    domaine     text NOT NULL REFERENCES droits_domaines(code) ON UPDATE CASCADE ON DELETE CASCADE,
    niveau      text NOT NULL CHECK (niveau IN ('aucun', 'consulter', 'modifier', 'valider')),
    PRIMARY KEY (profil_type, domaine)
);

CREATE TABLE IF NOT EXISTS profils_types_pages (
    profil_type text NOT NULL REFERENCES profils_types(code) ON UPDATE CASCADE ON DELETE CASCADE,
    page        text NOT NULL REFERENCES droits_pages(page) ON UPDATE CASCADE ON DELETE CASCADE,
    visible     boolean NOT NULL,
    PRIMARY KEY (profil_type, page)
);

ALTER TABLE profils ADD COLUMN IF NOT EXISTS profil_type text REFERENCES profils_types(code) ON UPDATE CASCADE ON DELETE SET NULL;
ALTER TABLE profils ADD COLUMN IF NOT EXISTS code text CHECK (code IS NULL OR code ~ '^[A-Z0-9_-]{1,30}$');
ALTER TABLE profils ADD COLUMN IF NOT EXISTS libelle text NOT NULL DEFAULT '';
ALTER TABLE profils ADD COLUMN IF NOT EXISTS perimetre_tous boolean;  -- NULL : celui du profil type
ALTER TABLE profils ADD COLUMN IF NOT EXISTS modifie_par text;
ALTER TABLE profils ADD COLUMN IF NOT EXISTS modifie_le timestamptz;
CREATE UNIQUE INDEX IF NOT EXISTS profils_code_unique ON profils (code) WHERE code IS NOT NULL;

CREATE TABLE IF NOT EXISTS comptes_domaines (
    email   text NOT NULL REFERENCES profils(email) ON UPDATE CASCADE ON DELETE CASCADE,
    domaine text NOT NULL REFERENCES droits_domaines(code) ON UPDATE CASCADE ON DELETE CASCADE,
    niveau  text NOT NULL CHECK (niveau IN ('aucun', 'consulter', 'modifier', 'valider')),
    PRIMARY KEY (email, domaine)
);

CREATE TABLE IF NOT EXISTS comptes_pages (
    email   text NOT NULL REFERENCES profils(email) ON UPDATE CASCADE ON DELETE CASCADE,
    page    text NOT NULL REFERENCES droits_pages(page) ON UPDATE CASCADE ON DELETE CASCADE,
    visible boolean NOT NULL,
    PRIMARY KEY (email, page)
);

CREATE TABLE IF NOT EXISTS droits_journal (
    id     bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    objet  text NOT NULL,
    action text NOT NULL,
    avant  jsonb,
    apres  jsonb,
    par    text,
    le     timestamptz NOT NULL DEFAULT now()
);

-- ---------------------------------------------------------------------------------------------------------
-- 3. Données de départ (configuration, pas de données personnelles). Rejouable : rien n'est écrasé.
-- ---------------------------------------------------------------------------------------------------------
INSERT INTO droits_domaines (code, libelle, description, ordre) VALUES
  ('ACTIVITE',     'Activité et KPI',            'Indicateurs suivis, synthèse d’activité, KPI mensuels importés', 1),
  ('COMPTA',       'Comptabilité et résultats',  'Compte de résultat, équilibre financier, contrôles, ajustements, FEES', 2),
  ('ANALYSE',      'Analyses et écarts',         'Écarts à expliquer, coûts par nature, comparaisons, cohérence', 3),
  ('TRESORERIE',   'Trésorerie',                 'Soldes bancaires, prévisions, virements, créances et dettes', 4),
  ('BUDGET',       'Budget',                     'Campagnes, saisie, hypothèses, arbitrages, validation', 5),
  ('LOYERS',       'Loyers',                     'Loyers des copropriétaires, négociations, écarts et alertes', 6),
  ('SOCIAL',       'Social et paie',             'DSN, effectifs, salaires, absentéisme, budget du personnel, détail des écritures de personnel', 7),
  ('RAPPORTS',     'Rapports',                   'Rapport mensuel et prompts Claude', 8),
  ('REFERENTIELS', 'Imports et référentiels',    'Import comptable, sociétés, plan comptable, journaux', 9)
ON CONFLICT (code) DO NOTHING;

INSERT INTO droits_pages (page, libelle, rubrique, domaine, ordre) VALUES
  ('accueil', 'Accueil', 'Accueil', NULL, 1),
  ('saisies', 'Mes saisies', 'Mes saisies', NULL, 2),
  ('rapport_activite', 'Rapport mensuel', 'Piloter', 'RAPPORTS', 10),
  ('synthese', 'Synthèse d’activité', 'Piloter', 'ACTIVITE', 11),
  ('suivi', 'Indicateurs suivis', 'Piloter', 'ACTIVITE', 12),
  ('resultat', 'Compte de résultat', 'Piloter', 'COMPTA', 13),
  ('equilibre', 'Équilibre financier', 'Piloter', 'COMPTA', 14),
  ('an_constats', 'Écarts à expliquer', 'Analyser', 'ANALYSE', 20),
  ('an_budget', 'Écarts au budget', 'Analyser', 'ANALYSE', 21),
  ('an_natures', 'Coûts par nature', 'Analyser', 'ANALYSE', 22),
  ('an_cascade', 'Cascade de l’EBITDA', 'Analyser', 'ANALYSE', 23),
  ('an_volume', 'CA : volume et prix', 'Analyser', 'ANALYSE', 24),
  ('an_fournisseurs', 'Fournisseurs', 'Analyser', 'ANALYSE', 25),
  ('an_benchmark', 'Comparaison des résidences', 'Analyser', 'ANALYSE', 26),
  ('so_synthese', 'Tableau de bord social', 'Analyser', 'SOCIAL', 27),
  ('so_effectifs', 'Effectifs et mouvements', 'Analyser', 'SOCIAL', 28),
  ('so_remun', 'Rémunérations', 'Analyser', 'SOCIAL', 29),
  ('so_absences', 'Absentéisme', 'Analyser', 'SOCIAL', 30),
  ('so_productivite', 'Productivité', 'Analyser', 'SOCIAL', 31),
  ('prompts', 'Prompts Claude', 'Analyser', 'RAPPORTS', 32),
  ('controle', 'Contrôle des données', 'Contrôler', 'COMPTA', 40),
  ('an_anomalies', 'Anomalies et cut-off', 'Contrôler', 'ANALYSE', 41),
  ('an_coherence', 'Cohérence compta et KPI', 'Contrôler', 'ANALYSE', 42),
  ('an_social', 'Cohérence compta et paie', 'Contrôler', 'SOCIAL', 43),
  ('so_paie', 'Contrôles de paie', 'Contrôler', 'SOCIAL', 44),
  ('cp_ca', 'Chiffre d’affaires', 'Contrôler', 'COMPTA', 45),
  ('cp_fees', 'FEES à refacturer', 'Contrôler', 'COMPTA', 46),
  ('provisions', 'Comptes et provisions', 'Contrôler', 'COMPTA', 47),
  ('lissage', 'Lissage de postes', 'Contrôler', 'COMPTA', 48),
  ('bu_pilotage', 'Pilotage de campagne', 'Prévoir', 'BUDGET', 50),
  ('bu_saisie', 'Saisie du budget', 'Prévoir', 'BUDGET', 51),
  ('bu_hypotheses', 'Hypothèses', 'Prévoir', 'BUDGET', 52),
  ('bu_cr', 'Compte de résultat budgété', 'Prévoir', 'BUDGET', 53),
  ('bu_controles', 'Contrôles et validation', 'Prévoir', 'BUDGET', 54),
  ('bu_arbitrages', 'Arbitrages', 'Prévoir', 'BUDGET', 55),
  ('tr_position', 'Position de trésorerie', 'Prévoir', 'TRESORERIE', 56),
  ('tr_banques', 'Comptes bancaires', 'Prévoir', 'TRESORERIE', 57),
  ('tr_previsions', 'Prévisions et virements', 'Prévoir', 'TRESORERIE', 58),
  ('tr_analyse', 'Analyse du solde', 'Prévoir', 'TRESORERIE', 59),
  ('tr_creances', 'Analyse des créances', 'Prévoir', 'TRESORERIE', 60),
  ('tr_dettes', 'Analyse des dettes', 'Prévoir', 'TRESORERIE', 61),
  ('lo_suivi', 'Suivi des loyers', 'Prévoir', 'LOYERS', 62),
  ('lo_alertes', 'Écarts et alertes', 'Prévoir', 'LOYERS', 63),
  ('lo_references', 'Loyers de référence', 'Prévoir', 'LOYERS', 64),
  ('lo_negociations', 'Négociations', 'Prévoir', 'LOYERS', 65),
  ('pennylane', 'Import comptable', 'Administrer', 'REFERENTIELS', 70),
  ('externes', 'KPI mensuels', 'Administrer', 'ACTIVITE', 71),
  ('so_import', 'Import DSN', 'Administrer', 'SOCIAL', 72),
  ('residence', 'Résidences et sociétés', 'Administrer', 'REFERENTIELS', 73),
  ('so_postes', 'Référentiel des postes', 'Administrer', 'SOCIAL', 74),
  ('plan', 'Plan comptable', 'Administrer', 'REFERENTIELS', 75),
  ('journaux', 'Journaux', 'Administrer', 'REFERENTIELS', 76),
  ('parametres', 'Paramètres KPI', 'Administrer', 'ACTIVITE', 77),
  ('cp_parametrage', 'Paramétrage des FEES', 'Administrer', 'COMPTA', 78),
  ('lo_parametres', 'Paramètres des loyers', 'Administrer', 'LOYERS', 79),
  ('bu_parametres', 'Paramètres du budget', 'Administrer', 'BUDGET', 80),
  ('an_parametres', 'Seuils et références', 'Administrer', 'ANALYSE', 81),
  ('ad_droits', 'Comptes et droits', 'Administrer', NULL, 82)
ON CONFLICT (page) DO NOTHING;

INSERT INTO droits_comptes_sociaux (prefixe, libelle) VALUES ('64', 'Charges de personnel')
ON CONFLICT (prefixe) DO NOTHING;

-- Profils types repris du tableau des acteurs (décembre 2026). Modifiables dans Administration.
INSERT INTO profils_types (code, libelle, type_compte, perimetre_tous, description, ordre) VALUES
  ('PRESIDENT',      'Président',                    'administrateur', true,  'Tous les droits', 1),
  ('DG',             'Directeur général',            'administrateur', true,  'Tous les droits', 2),
  ('DAF',            'Directeur administratif et financier', 'administrateur', true, 'Tous les droits', 3),
  ('CDG',            'Contrôle de gestion',          'administrateur', true,  'Tous les droits', 4),
  ('TRESORIER',      'Trésorier',                    'administrateur', true,  'Tous les droits', 5),
  ('RESP_COMPTABLE', 'Responsable comptable',        'collaborateur',  true,  'Consulte tout', 10),
  ('RESP_RM',        'Responsable revenue management', 'collaborateur', true, 'Consulte tout sauf le social ; modifie le budget et les KPI', 11),
  ('DR',             'Directeur régional',           'collaborateur',  false, 'Son parc, tout sauf le social ; modifie le budget sur ses parties', 12),
  ('DS',             'Directeur de site',            'collaborateur',  false, 'Sa résidence, tout sauf le social ; modifie le budget sur ses parties', 13),
  ('RESP_COPRO',     'Responsable copropriétaires',  'collaborateur',  true,  'Voit l’activité et les loyers ; modifie les négociations de loyers', 14),
  ('RESP_RH_PAIE',   'Responsable RH et paie',       'collaborateur',  true,  'Social et budget', 15),
  ('LECT_RM',        'Revenue manager (lecture)',    'lecture',        true,  'KPI et rapport mensuel', 20),
  ('LECT_COMPTABLE', 'Comptable (lecture)',          'lecture',        false, 'Tout, sur son parc', 21),
  ('LECT_RH_PAIE',   'RH et paie (lecture)',         'lecture',        true,  'Social', 22)
ON CONFLICT (code) DO NOTHING;

INSERT INTO profils_types_domaines (profil_type, domaine, niveau)
SELECT p.code, d.code,
  CASE
    WHEN p.type_compte = 'administrateur' THEN 'valider'
    WHEN p.code = 'RESP_COMPTABLE' THEN 'consulter'
    WHEN p.code = 'RESP_RM' THEN CASE d.code WHEN 'SOCIAL' THEN 'aucun' WHEN 'ACTIVITE' THEN 'modifier' WHEN 'BUDGET' THEN 'modifier' ELSE 'consulter' END
    WHEN p.code IN ('DR', 'DS') THEN CASE d.code WHEN 'SOCIAL' THEN 'aucun' WHEN 'BUDGET' THEN 'modifier' ELSE 'consulter' END
    WHEN p.code = 'RESP_COPRO' THEN CASE d.code WHEN 'ACTIVITE' THEN 'consulter' WHEN 'LOYERS' THEN 'modifier' ELSE 'aucun' END
    WHEN p.code = 'RESP_RH_PAIE' THEN CASE d.code WHEN 'SOCIAL' THEN 'modifier' WHEN 'BUDGET' THEN 'modifier' ELSE 'aucun' END
    WHEN p.code = 'LECT_RM' THEN CASE d.code WHEN 'ACTIVITE' THEN 'consulter' WHEN 'RAPPORTS' THEN 'consulter' ELSE 'aucun' END
    WHEN p.code = 'LECT_COMPTABLE' THEN 'consulter'
    WHEN p.code = 'LECT_RH_PAIE' THEN CASE d.code WHEN 'SOCIAL' THEN 'consulter' ELSE 'aucun' END
    ELSE 'aucun'
  END
FROM profils_types p CROSS JOIN droits_domaines d
WHERE p.code IN ('PRESIDENT', 'DG', 'DAF', 'CDG', 'TRESORIER', 'RESP_COMPTABLE', 'RESP_RM', 'DR', 'DS', 'RESP_COPRO', 'RESP_RH_PAIE',
                 'LECT_RM', 'LECT_COMPTABLE', 'LECT_RH_PAIE')
ON CONFLICT (profil_type, domaine) DO NOTHING;

-- Revenue manager en lecture : KPI et rapport mensuel seulement (pas les imports ni les prompts).
INSERT INTO profils_types_pages (profil_type, page, visible) VALUES
  ('LECT_RM', 'externes', false), ('LECT_RM', 'parametres', false), ('LECT_RM', 'prompts', false)
ON CONFLICT (profil_type, page) DO NOTHING;

-- ---------------------------------------------------------------------------------------------------------
-- 4. Calcul des droits
-- ---------------------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION rang_niveau(n text) RETURNS integer
LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE n WHEN 'aucun' THEN 0 WHEN 'consulter' THEN 1 WHEN 'modifier' THEN 2 WHEN 'valider' THEN 3 END
$$;

-- Niveau d'un compte sur un domaine. NULL : compte sans profil type ni exception sur ce domaine
-- (règles des lots précédents). Un compte en lecture ne dépasse jamais « consulter ».
CREATE OR REPLACE FUNCTION niveau_pour(p_email text, p_domaine text) RETURNS text
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  p profils;
  n text;
BEGIN
  SELECT * INTO p FROM profils WHERE email = lower(p_email) AND actif;
  IF NOT FOUND THEN RETURN 'aucun'; END IF;
  IF p.role = 'administrateur' THEN RETURN 'valider'; END IF;
  SELECT niveau INTO n FROM comptes_domaines WHERE email = p.email AND domaine = p_domaine;
  IF n IS NULL AND p.profil_type IS NOT NULL THEN
    SELECT coalesce((SELECT niveau FROM profils_types_domaines WHERE profil_type = p.profil_type AND domaine = p_domaine), 'aucun') INTO n;
  END IF;
  IF n IS NOT NULL AND p.role = 'lecture' AND rang_niveau(n) > 1 THEN n := 'consulter'; END IF;
  RETURN n;
END
$$;

CREATE OR REPLACE FUNCTION niveau_domaine(p_domaine text) RETURNS text
LANGUAGE sql STABLE AS $$ SELECT niveau_pour(email_courant(), p_domaine) $$;

-- Droit minimal sur un domaine, pour les règles restrictives et les déclencheurs.
-- Vrai pour un compte sans profil ni exception (les règles historiques continuent de s'appliquer seules).
CREATE OR REPLACE FUNCTION a_droit(p_domaine text, p_minimum text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE n text;
BEGIN
  IF role_courant() IS NULL THEN RETURN false; END IF;
  n := niveau_pour(email_courant(), p_domaine);
  RETURN n IS NULL OR rang_niveau(n) >= rang_niveau(p_minimum);
END
$$;

-- Droit donné explicitement (profil type ou exception) : ouvre des données jusqu'ici réservées aux administrateurs.
CREATE OR REPLACE FUNCTION a_droit_explicite(p_domaine text, p_minimum text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(rang_niveau(niveau_pour(email_courant(), p_domaine)) >= rang_niveau(p_minimum), false)
$$;

-- Tout le parc : administrateur, ou périmètre « tous » du compte (à défaut, de son profil type).
CREATE OR REPLACE FUNCTION perimetre_tous_courant() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce((SELECT p.role = 'administrateur' OR coalesce(p.perimetre_tous, t.perimetre_tous, false)
                   FROM profils p LEFT JOIN profils_types t ON t.code = p.profil_type
                   WHERE p.email = email_courant() AND p.actif), false)
$$;

-- Lot 12 complété : une résidence (un groupe) est aussi visible avec le périmètre « tous ».
CREATE OR REPLACE FUNCTION voit_residence(r text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(role_courant() = 'administrateur', false) OR (
    role_courant() IS NOT NULL AND (perimetre_tous_courant() OR EXISTS (
      SELECT 1 FROM parcs p
      WHERE p.utilisateur_email = email_courant()
        AND (p.residence_id = r
             OR p.groupe_id IN (SELECT rg.groupe_id FROM residence_groupe rg
                                WHERE rg.residence_id = r))
    ))
  )
$$;

CREATE OR REPLACE FUNCTION voit_groupe(g text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(role_courant() = 'administrateur', false) OR (
    role_courant() IS NOT NULL AND (perimetre_tous_courant() OR EXISTS (
      SELECT 1 FROM parcs p WHERE p.utilisateur_email = email_courant() AND p.groupe_id = g
    ))
  )
$$;

-- Droits de la personne connectée, lus par la page au démarrage (affichage des pages).
CREATE OR REPLACE FUNCTION mes_droits() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  p profils;
  t profils_types;
  dom jsonb := '{}';
  pg jsonb := '{}';
BEGIN
  SELECT * INTO p FROM profils WHERE email = email_courant() AND actif;
  IF NOT FOUND THEN RETURN NULL; END IF;
  SELECT * INTO t FROM profils_types WHERE code = p.profil_type;
  SELECT coalesce(jsonb_object_agg(d.code, niveau_pour(p.email, d.code)), '{}') INTO dom FROM droits_domaines d;
  IF p.role <> 'administrateur' THEN
    SELECT coalesce(jsonb_object_agg(x.page, x.visible), '{}') INTO pg FROM (
      SELECT page, visible FROM profils_types_pages WHERE profil_type = p.profil_type
       AND page NOT IN (SELECT page FROM comptes_pages WHERE email = p.email)
      UNION ALL SELECT page, visible FROM comptes_pages WHERE email = p.email) x;
  END IF;
  RETURN jsonb_build_object(
    'email', p.email, 'type_compte', p.role, 'code', p.code, 'libelle', p.libelle,
    'profil_type', p.profil_type, 'profil_libelle', t.libelle,
    'perimetre_tous', perimetre_tous_courant(),
    'domaines', dom, 'pages', pg,
    'pages_domaines', (SELECT coalesce(jsonb_object_agg(page, domaine), '{}') FROM droits_pages WHERE domaine IS NOT NULL),
    'domaines_libelles', (SELECT coalesce(jsonb_object_agg(code, libelle), '{}') FROM droits_domaines));
END
$$;

-- Niveaux effectifs de tous les comptes (administrateurs seulement) : affichage dans Administration.
CREATE OR REPLACE FUNCTION droits_effectifs() RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT est_administrateur() THEN
    RAISE EXCEPTION 'Réservé aux administrateurs.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN (SELECT coalesce(jsonb_object_agg(p.email, (SELECT jsonb_object_agg(d.code, niveau_pour(p.email, d.code)) FROM droits_domaines d)), '{}')
          FROM profils p);
END
$$;

-- ---------------------------------------------------------------------------------------------------------
-- 5. Comptes : type de compte suivi du profil, garde-fous, journal
-- ---------------------------------------------------------------------------------------------------------
-- (a) Le type de compte (rôle) suit le profil type.
CREATE OR REPLACE FUNCTION droits_role_du_profil() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.profil_type IS NOT NULL THEN
    SELECT type_compte INTO NEW.role FROM profils_types WHERE code = NEW.profil_type;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
    NEW.modifie_le := now();
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS droits_a_role ON profils;
CREATE TRIGGER droits_a_role BEFORE INSERT OR UPDATE ON profils
  FOR EACH ROW EXECUTE FUNCTION droits_role_du_profil();

-- (b) Un administrateur ne retire pas ses propres droits.
CREATE OR REPLACE FUNCTION droits_garde_soi() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.email = email_courant() AND OLD.role = 'administrateur' AND OLD.actif
     AND (TG_OP = 'DELETE' OR NEW.role <> 'administrateur' OR NOT NEW.actif) THEN
    RAISE EXCEPTION 'Vous ne pouvez pas retirer vos propres droits d’administrateur.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END
$$;
DROP TRIGGER IF EXISTS droits_b_garde_soi ON profils;
CREATE TRIGGER droits_b_garde_soi BEFORE UPDATE OR DELETE ON profils
  FOR EACH ROW EXECUTE FUNCTION droits_garde_soi();

-- (c) Il reste au moins deux administrateurs actifs.
CREATE OR REPLACE FUNCTION droits_deux_administrateurs() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.role = 'administrateur' AND OLD.actif
     AND (TG_OP = 'DELETE' OR NEW.role <> 'administrateur' OR NOT NEW.actif)
     AND (SELECT count(*) FROM profils WHERE role = 'administrateur' AND actif) < 2 THEN
    RAISE EXCEPTION 'Il doit toujours rester au moins deux administrateurs actifs.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS droits_c_deux_admins ON profils;
CREATE TRIGGER droits_c_deux_admins AFTER UPDATE OR DELETE ON profils
  FOR EACH ROW EXECUTE FUNCTION droits_deux_administrateurs();

-- (d) Changer le type de compte d'un profil type change celui de ses comptes (garde-fous compris).
CREATE OR REPLACE FUNCTION droits_profil_type_trace() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS droits_profil_type_trace ON profils_types;
CREATE TRIGGER droits_profil_type_trace BEFORE INSERT OR UPDATE ON profils_types
  FOR EACH ROW EXECUTE FUNCTION droits_profil_type_trace();

CREATE OR REPLACE FUNCTION droits_profil_type_suivi() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.type_compte IS DISTINCT FROM OLD.type_compte THEN
    UPDATE profils SET role = NEW.type_compte WHERE profil_type = NEW.code;
  END IF;
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS droits_profil_type_suivi ON profils_types;
CREATE TRIGGER droits_profil_type_suivi AFTER UPDATE ON profils_types
  FOR EACH ROW EXECUTE FUNCTION droits_profil_type_suivi();

-- (e) Journal de toutes les modifications de droits.
CREATE OR REPLACE FUNCTION droits_tracer() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO droits_journal (objet, action, avant, apres, par)
  VALUES (TG_TABLE_NAME, lower(TG_OP),
          CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
          CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END,
          email_courant());
  RETURN NULL;
END
$$;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['profils', 'parcs', 'profils_types', 'profils_types_domaines', 'profils_types_pages',
                           'comptes_domaines', 'comptes_pages', 'droits_domaines', 'droits_pages', 'droits_comptes_sociaux'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS droits_journal ON %I', t);
    EXECUTE format('CREATE TRIGGER droits_journal AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION droits_tracer()', t);
  END LOOP;
END
$$;

-- ---------------------------------------------------------------------------------------------------------
-- 6. Vérification des domaines dans la base
-- ---------------------------------------------------------------------------------------------------------
-- Écriture : refusée sans le niveau « modifier » sur le domaine de la table. S'applique aussi aux écritures
-- faites par les fonctions de la page (budget_ouvrir, loyers_importer...). Le rôle de service (GitHub Actions,
-- sans personne connectée) n'est pas concerné.
CREATE OR REPLACE FUNCTION garde_droit_domaine() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF email_courant() IS NOT NULL AND NOT a_droit(TG_ARGV[0], 'modifier') THEN
    RAISE EXCEPTION 'Vos droits ne permettent pas de modifier ces données (%).',
      coalesce((SELECT libelle FROM droits_domaines WHERE code = TG_ARGV[0]), TG_ARGV[0])
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END
$$;

-- Tables par domaine : [table, domaine, lecture restreinte (L), écriture gardée (E)].
-- Les tables de journal ne sont écrites que par des déclencheurs : seule leur lecture est restreinte.
-- Les tables lues par tous les calculs (ajustements, règles de CA, catalogue KPI...) gardent une lecture libre.
DO $$
DECLARE
  x text[];
  liste text[][] := ARRAY[
    ['mesures_importees', 'ACTIVITE', 'L', 'E'], ['kpi_mois', 'ACTIVITE', 'L', 'E'], ['depots_kpi', 'ACTIVITE', 'L', 'E'],
    ['ajustements', 'COMPTA', '-', 'E'], ['lissages', 'COMPTA', '-', 'E'], ['comptes_simules', 'COMPTA', '-', 'E'],
    ['fees_rubriques', 'COMPTA', 'L', 'E'], ['fees_regles', 'COMPTA', 'L', 'E'], ['fees_clotures', 'COMPTA', 'L', 'E'],
    ['ca_regles', 'COMPTA', '-', 'E'], ['compta_journal', 'COMPTA', 'L', '-'],
    ['ecarts_suivi', 'ANALYSE', 'L', 'E'], ['analyse_parametres', 'ANALYSE', '-', 'E'], ['ecarts_journal', 'ANALYSE', 'L', '-'],
    ['comptes_bancaires', 'TRESORERIE', 'L', 'E'], ['tresorerie_previsions', 'TRESORERIE', 'L', 'E'], ['virements_suivis', 'TRESORERIE', 'L', 'E'],
    ['budget_parametres', 'BUDGET', '-', 'E'], ['budget_blocs', 'BUDGET', '-', 'E'], ['budget_roles', 'BUDGET', '-', 'E'],
    ['budget_campagnes', 'BUDGET', 'L', 'E'], ['budget_versions', 'BUDGET', 'L', 'E'], ['budget_contributions', 'BUDGET', 'L', 'E'],
    ['budget_lignes', 'BUDGET', 'L', 'E'], ['budget_activite', 'BUDGET', 'L', 'E'], ['budget_hypotheses', 'BUDGET', 'L', 'E'],
    ['budget_arbitrages', 'BUDGET', 'L', 'E'], ['budget_notifications', 'BUDGET', 'L', '-'], ['budget_journal', 'BUDGET', 'L', '-'],
    ['loyers_parametres', 'LOYERS', '-', 'E'], ['loyers_residences', 'LOYERS', 'L', 'E'], ['loyers_hypotheses', 'LOYERS', 'L', 'E'],
    ['loyers_paliers', 'LOYERS', 'L', 'E'], ['loyers_officiel', 'LOYERS', 'L', 'E'], ['loyers_negociations', 'LOYERS', 'L', 'E'],
    ['loyers_suivi', 'LOYERS', 'L', 'E'], ['loyers_habilitations', 'LOYERS', 'L', 'E'], ['loyers_journal', 'LOYERS', 'L', '-'],
    ['dsn_etablissements', 'SOCIAL', 'L', 'E'], ['dsn_mois', 'SOCIAL', 'L', 'E'], ['dsn_postes', 'SOCIAL', 'L', 'E'],
    ['dsn_journal', 'SOCIAL', 'L', '-'], ['budget_rh', 'SOCIAL', 'L', 'E'],
    ['missions_claude', 'RAPPORTS', '-', 'E'], ['missions_versions', 'RAPPORTS', '-', 'E'],
    ['paquets_claude', 'RAPPORTS', 'L', 'E'], ['prompts_utilisations', 'RAPPORTS', 'L', 'E'],
    ['parametres_import', 'REFERENTIELS', '-', 'E'], ['historique_fec', 'REFERENTIELS', '-', 'E'],
    ['classements', 'REFERENTIELS', '-', 'E'], ['residence_identifiants', 'REFERENTIELS', '-', 'E'],
    ['kpi_catalogue', 'REFERENTIELS', '-', 'E'], ['kpi_modeles', 'REFERENTIELS', '-', 'E'], ['residence_modele', 'REFERENTIELS', '-', 'E']];
BEGIN
  FOREACH x SLICE 1 IN ARRAY liste LOOP
    CONTINUE WHEN to_regclass('public.' || x[1]) IS NULL;
    EXECUTE format('DROP POLICY IF EXISTS droits_domaine ON %I', x[1]);
    IF x[3] = 'L' THEN
      EXECUTE format('CREATE POLICY droits_domaine ON %I AS RESTRICTIVE FOR SELECT TO authenticated USING ((SELECT a_droit(%L, ''consulter'')))', x[1], x[2]);
    END IF;
    EXECUTE format('DROP TRIGGER IF EXISTS droits_domaine ON %I', x[1]);
    IF x[4] = 'E' THEN
      EXECUTE format('CREATE TRIGGER droits_domaine BEFORE INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION garde_droit_domaine(%L)', x[1], x[2]);
    END IF;
  END LOOP;
END
$$;

-- Niveau « valider » : validation d'une négociation de loyer et d'une version de budget.
CREATE OR REPLACE FUNCTION garde_validation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.statut = 'validee' AND (TG_OP = 'INSERT' OR OLD.statut IS DISTINCT FROM 'validee')
     AND email_courant() IS NOT NULL AND NOT a_droit(TG_ARGV[0], 'valider') THEN
    RAISE EXCEPTION 'Vos droits ne permettent pas de valider (%).',
      coalesce((SELECT libelle FROM droits_domaines WHERE code = TG_ARGV[0]), TG_ARGV[0])
      USING ERRCODE = 'insufficient_privilege';
  END IF;
  RETURN NEW;
END
$$;
DO $$
BEGIN
  IF to_regclass('public.loyers_negociations') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS droits_validation ON loyers_negociations;
    CREATE TRIGGER droits_validation BEFORE INSERT OR UPDATE ON loyers_negociations
      FOR EACH ROW EXECUTE FUNCTION garde_validation('LOYERS');
  END IF;
  IF to_regclass('public.budget_versions') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS droits_validation ON budget_versions;
    CREATE TRIGGER droits_validation BEFORE INSERT OR UPDATE ON budget_versions
      FOR EACH ROW EXECUTE FUNCTION garde_validation('BUDGET');
  END IF;
END
$$;

-- Social : les données de paie, jusqu'ici réservées aux administrateurs, s'ouvrent aux comptes qui ont le domaine
-- Social (profil ou exception), sur leur parc. Les règles des administrateurs (migrations 017 et 018) restent.
DO $$
BEGIN
  IF to_regclass('public.dsn_etablissements') IS NOT NULL THEN
    DROP POLICY IF EXISTS dsn_etablissements_social ON dsn_etablissements;
    CREATE POLICY dsn_etablissements_social ON dsn_etablissements FOR SELECT TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'consulter')) AND voit_dossier(dossier));
    DROP POLICY IF EXISTS dsn_etablissements_social_ecriture ON dsn_etablissements;
    CREATE POLICY dsn_etablissements_social_ecriture ON dsn_etablissements FOR ALL TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'modifier')) AND modifie_dossier(dossier))
      WITH CHECK ((SELECT a_droit_explicite('SOCIAL', 'modifier')) AND modifie_dossier(dossier));
    DROP POLICY IF EXISTS dsn_mois_social ON dsn_mois;
    CREATE POLICY dsn_mois_social ON dsn_mois FOR SELECT TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'consulter')) AND voit_dossier(dossier));
    DROP POLICY IF EXISTS dsn_mois_social_ecriture ON dsn_mois;
    CREATE POLICY dsn_mois_social_ecriture ON dsn_mois FOR ALL TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'modifier')) AND modifie_dossier(dossier))
      WITH CHECK ((SELECT a_droit_explicite('SOCIAL', 'modifier')) AND modifie_dossier(dossier));
    DROP POLICY IF EXISTS dsn_journal_social ON dsn_journal;
    CREATE POLICY dsn_journal_social ON dsn_journal FOR SELECT TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'consulter')) AND (dossier IS NULL OR voit_dossier(dossier)));
  END IF;
  IF to_regclass('public.dsn_postes') IS NOT NULL THEN
    DROP POLICY IF EXISTS dsn_postes_social ON dsn_postes;
    CREATE POLICY dsn_postes_social ON dsn_postes FOR SELECT TO authenticated
      USING ((SELECT a_droit_explicite('SOCIAL', 'consulter')));
  END IF;
END
$$;

-- Chiffres publiés (donnees_residences) : sans le domaine Social, le détail des écritures de personnel est retiré
-- (les totaux mensuels par compte restent, le résultat reste juste) ; sans le domaine Trésorerie, les soldes
-- bancaires sont retirés. Ces personnes lisent par la fonction donnees_residences_lire, jamais la table.
CREATE OR REPLACE FUNCTION compte_social(c text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM droits_comptes_sociaux WHERE c LIKE prefixe || '%')
$$;

CREATE OR REPLACE FUNCTION masquer_contenu(c jsonb, social boolean, tresorerie boolean) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE r jsonb := c;
BEGIN
  IF NOT social AND jsonb_typeof(c -> 'ecritures') = 'array' THEN
    r := jsonb_set(r, '{ecritures}', coalesce((
      SELECT jsonb_agg(e ORDER BY i) FROM jsonb_array_elements(c -> 'ecritures') WITH ORDINALITY AS t(e, i)
       WHERE NOT compte_social(e ->> 4)), '[]'::jsonb));
    r := r || '{"masque_social": true}'::jsonb;
  END IF;
  IF NOT tresorerie AND jsonb_typeof(c -> 'tresorerie') = 'object' THEN
    r := jsonb_set(r, '{tresorerie}', (r -> 'tresorerie') || '{"banques": {}, "position": {}}'::jsonb);
    r := r || '{"masque_tresorerie": true}'::jsonb;
  END IF;
  RETURN r;
END
$$;

CREATE OR REPLACE FUNCTION donnees_residences_lire() RETURNS TABLE (residence_id text, contenu jsonb)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  so boolean := a_droit('SOCIAL', 'consulter');
  tr boolean := a_droit('TRESORERIE', 'consulter');
BEGIN
  IF role_courant() IS NULL THEN RETURN; END IF;
  RETURN QUERY SELECT d.residence_id, masquer_contenu(d.contenu, so, tr)
                 FROM donnees_residences d WHERE voit_residence(d.residence_id) ORDER BY d.residence_id;
END
$$;

DROP POLICY IF EXISTS droits_domaine ON donnees_residences;
CREATE POLICY droits_domaine ON donnees_residences AS RESTRICTIVE FOR SELECT TO authenticated
  USING ((SELECT a_droit('SOCIAL', 'consulter')) AND (SELECT a_droit('TRESORERIE', 'consulter')));

-- ---------------------------------------------------------------------------------------------------------
-- 7. Règles d'accès des nouvelles tables
-- ---------------------------------------------------------------------------------------------------------
ALTER TABLE droits_domaines        ENABLE ROW LEVEL SECURITY;
ALTER TABLE droits_pages           ENABLE ROW LEVEL SECURITY;
ALTER TABLE droits_comptes_sociaux ENABLE ROW LEVEL SECURITY;
ALTER TABLE profils_types          ENABLE ROW LEVEL SECURITY;
ALTER TABLE profils_types_domaines ENABLE ROW LEVEL SECURITY;
ALTER TABLE profils_types_pages    ENABLE ROW LEVEL SECURITY;
ALTER TABLE comptes_domaines       ENABLE ROW LEVEL SECURITY;
ALTER TABLE comptes_pages          ENABLE ROW LEVEL SECURITY;
ALTER TABLE droits_journal         ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE t text;
BEGIN
  -- Référentiels des droits : lisibles par toute personne connectée, modifiés par les administrateurs.
  FOREACH t IN ARRAY ARRAY['droits_domaines', 'droits_pages', 'droits_comptes_sociaux', 'profils_types',
                           'profils_types_domaines', 'profils_types_pages'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_lecture', t);
    EXECUTE format('CREATE POLICY %I ON %I FOR SELECT TO authenticated USING (role_courant() IS NOT NULL)', t || '_lecture', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_admin', t);
    EXECUTE format('CREATE POLICY %I ON %I FOR ALL TO authenticated USING (est_administrateur()) WITH CHECK (est_administrateur())', t || '_admin', t);
  END LOOP;
  -- Exceptions d'un compte : la personne lit les siennes ; les administrateurs gèrent tout.
  FOREACH t IN ARRAY ARRAY['comptes_domaines', 'comptes_pages'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_lecture', t);
    EXECUTE format('CREATE POLICY %I ON %I FOR SELECT TO authenticated USING (email = email_courant() OR est_administrateur())', t || '_lecture', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I', t || '_admin', t);
    EXECUTE format('CREATE POLICY %I ON %I FOR ALL TO authenticated USING (est_administrateur()) WITH CHECK (est_administrateur())', t || '_admin', t);
  END LOOP;
END
$$;
DROP POLICY IF EXISTS droits_journal_lecture ON droits_journal;
CREATE POLICY droits_journal_lecture ON droits_journal FOR SELECT TO authenticated USING (est_administrateur());

REVOKE ALL ON droits_domaines, droits_pages, droits_comptes_sociaux, profils_types, profils_types_domaines,
              profils_types_pages, comptes_domaines, comptes_pages, droits_journal FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON droits_domaines, droits_pages, droits_comptes_sociaux, profils_types,
              profils_types_domaines, profils_types_pages, comptes_domaines, comptes_pages TO authenticated;
GRANT SELECT ON droits_journal TO authenticated;

REVOKE ALL ON FUNCTION mes_droits(), droits_effectifs(), donnees_residences_lire() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION mes_droits(), droits_effectifs(), donnees_residences_lire() TO authenticated;
