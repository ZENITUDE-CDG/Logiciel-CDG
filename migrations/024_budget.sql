-- Migration 024 : module Budget (lot 41, décision 0033, règles docs/budget.md).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 023 sans remise à zéro.
--
-- Le budget est construit par société (dossier Pennylane), par compte et par mois. Les groupes sont des
-- consolidations calculées par la page, jamais saisies. La base garde les saisies, les montants calculés par la
-- page au moment de l'enregistrement (figés dans la version), le workflow et le journal ; elle juge seule des
-- droits et des interdits du cahier des charges :
--   - jamais de modification d'une version proposée ou validée (réouverture motivée par le contrôle de gestion) ;
--   - jamais de suppression d'une version, d'un arbitrage, d'une contribution ou du journal ;
--   - jamais de saisie hors de son parc ou hors des blocs de son rôle ;
--   - jamais deux versions validées pour la même société et la même campagne ;
--   - jamais de validation avec un bloc obligatoire manquant.
--
-- budget_parametres     : seuils (commentaire obligatoire, contrôles), comptes des modules, segments (une ligne).
-- budget_blocs          : blocs du CR de gestion (lignes EBITDA), rôles qui les saisissent, bloc obligatoire.
-- budget_roles          : rôles budget des personnes (rm, ds, dr, rh, copro, cdg, direction), en plus du profil.
-- budget_campagnes      : un exercice budgété, son mois de départ et son calendrier (échéances par étape).
-- budget_versions       : version d'une société dans une campagne (travail, proposée, validée, révisée) et étape.
-- budget_contributions  : avancement de chaque service (RM, RH, DS, DR) sur une version.
-- budget_lignes         : montants mensuels d'un compte (centimes, sens naturel), mode de calcul, paramètres,
--                         référence N-1, commentaire, pièce jointe (lien).
-- budget_activite       : drivers d'activité par segment (unités disponibles, occupation, prix moyen).
-- budget_rh             : lignes de masse salariale (poste, ETP, salaire, entrées et sorties).
-- budget_hypotheses     : hypothèses groupe, région ou groupe de résidences, société ; valeur, mois d'effet, statut.
-- budget_arbitrages     : registre des arbitrages (objet, demande, décision, décideur, date, impact).
-- budget_notifications  : messages aux contributeurs (ligne corrigée par le CDG, relance, renvoi…).
-- budget_journal        : toute modification (auteur, date, avant, après, commentaire), écrit par la base.

CREATE TABLE IF NOT EXISTS budget_parametres (
    id                     integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    seuil_commentaire_pct  numeric(6,2) NOT NULL DEFAULT 10 CHECK (seuil_commentaire_pct BETWEEN 0 AND 1000),
    seuil_commentaire_eur  bigint NOT NULL DEFAULT 500000 CHECK (seuil_commentaire_eur >= 0),
    seuil_variation_pct    numeric(6,2) NOT NULL DEFAULT 15 CHECK (seuil_variation_pct BETWEEN 0 AND 1000),
    seuil_coherence_pts    numeric(6,2) NOT NULL DEFAULT 10 CHECK (seuil_coherence_pts BETWEEN 0 AND 1000),
    seuil_mediane_pct      numeric(6,2) NOT NULL DEFAULT 30 CHECK (seuil_mediane_pct BETWEEN 0 AND 1000),
    tolerance_historique   numeric(6,2) NOT NULL DEFAULT 5 CHECK (tolerance_historique BETWEEN 0 AND 100),
    comptes                jsonb NOT NULL DEFAULT '{"salaires": "6411", "charges": "645", "fees": {"DROIT_MARQUE": "6511", "*": "6113"}, "loyers": "6132"}',
    segments               jsonb NOT NULL DEFAULT '[{"code": "HEB", "libelle": "Hébergement"}]',
    modifie_par            text,
    modifie_le             timestamptz NOT NULL DEFAULT now(),
    CHECK (jsonb_typeof(comptes) = 'object' AND jsonb_typeof(segments) = 'array')
);
INSERT INTO budget_parametres (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS budget_blocs (
    code         text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_]{2,20}$'),
    libelle      text NOT NULL CHECK (length(btrim(libelle)) BETWEEN 1 AND 80),
    lignes       text[] NOT NULL DEFAULT '{}',
    roles        text[] NOT NULL DEFAULT '{}' CHECK (roles <@ ARRAY['rm', 'ds', 'dr', 'rh', 'copro', 'cdg', 'direction']),
    obligatoire  boolean NOT NULL DEFAULT false,
    automatique  boolean NOT NULL DEFAULT false,
    ordre        integer NOT NULL DEFAULT 0,
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now()
);
-- Blocs de départ : lignes de détail du CR de gestion (LIGNES_EBITDA de interface/generer_site.py).
INSERT INTO budget_blocs (code, libelle, lignes, roles, obligatoire, automatique, ordre) VALUES
  ('ACTIVITE', 'Activité (unités, occupation, prix moyen)', '{}', '{rm}', true, false, 10),
  ('CA', 'Chiffre d''affaires', '{CT_SEJ,LG_SEJ,LG_ETU,LG_SEN,CA_PARK,CA_MEN,CA_SPA,CA_INT,CA_ELEC,CA_SALLE,CA_DIV,CA_REST}', '{rm}', true, false, 20),
  ('CV', 'Charges variables', '{COMM,MEN_ST,BLANCH,PROD_ENT,PROD_ACC,EAU,ELEC,GAZ,ACH_REST}', '{ds}', false, false, 30),
  ('PERSONNEL', 'Masse salariale', '{MEN_SAL,MEN_CS,MEN_CP,MEN_PRI,MEN_INT,SAL_HB,CS_HB,CP_HB,PRI_HB,INT_HB,REST_SAL,REST_CS,REST_CP,REST_PRI,REST_INT}', '{rh}', true, false, 40),
  ('CF', 'Charges d''exploitation fixes', '{MISSION,VOYAGE,PETITES,FOURN_ADM,LOC_POUB,LOC_TV,LOC_INFO,LOC_VEH,LOC_AUT,ENTRET,MAINT,MAINT_INFO,GARD,POSTE,ASSUR,HONO,BANQUE,CH_LOC,TEOM,PUB,TAXES,DIVERS,TRANSF}', '{ds}', true, false, 50),
  ('SIEGE', 'Frais de siège (FEES)', '{DROIT_MARQ,SERV_INT,FEES_EXT,MKT_EXT,DM_EXT}', '{}', false, true, 60),
  ('LOYERS', 'Loyers propriétaires', '{LOY_COPRO,LOY_PC}', '{}', false, true, 70),
  ('HORS', 'Éléments hors CR', '{H_SUBV,H_FIN,H_EXC,H_DOT,H_IS}', '{}', false, false, 80)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS budget_roles (
    email     text NOT NULL REFERENCES profils (email) ON DELETE CASCADE,
    role      text NOT NULL CHECK (role IN ('rm', 'ds', 'dr', 'rh', 'copro', 'cdg', 'direction')),
    cree_par  text,
    cree_le   timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (email, role)
);

CREATE TABLE IF NOT EXISTS budget_campagnes (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    libelle      text NOT NULL CHECK (length(btrim(libelle)) BETWEEN 1 AND 80),
    debut        text NOT NULL CHECK (debut ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    statut       text NOT NULL DEFAULT 'ouverte' CHECK (statut IN ('ouverte', 'close')),
    echeances    jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(echeances) = 'object'),
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS budget_versions (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    campagne_id  bigint NOT NULL REFERENCES budget_campagnes (id),
    dossier      text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    numero       integer NOT NULL DEFAULT 1 CHECK (numero BETWEEN 1 AND 999),
    statut       text NOT NULL DEFAULT 'travail' CHECK (statut IN ('travail', 'proposee', 'validee', 'revisee')),
    etape        text NOT NULL DEFAULT 'ouverture' CHECK (etape IN ('ouverture', 'contributions', 'revue_dr', 'arbitrage', 'validation', 'cloture', 'close')),
    mois_debut   text NOT NULL CHECK (mois_debut ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mois_fin     text NOT NULL CHECK (mois_fin ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    nb_mois      integer NOT NULL CHECK (nb_mois BETWEEN 1 AND 24),
    base         jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(base) = 'object'),
    revision_de  bigint REFERENCES budget_versions (id),
    motif        text NOT NULL DEFAULT '' CHECK (length(motif) <= 2000),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    propose_par  text,
    propose_le   timestamptz,
    valide_par   text,
    valide_le    timestamptz,
    cloture_par  text,
    cloture_le   timestamptz,
    UNIQUE (campagne_id, dossier, numero),
    CHECK (mois_fin >= mois_debut)
);
CREATE UNIQUE INDEX IF NOT EXISTS budget_versions_une_validee ON budget_versions (campagne_id, dossier) WHERE statut = 'validee';
CREATE UNIQUE INDEX IF NOT EXISTS budget_versions_une_ouverte ON budget_versions (campagne_id, dossier) WHERE statut IN ('travail', 'proposee');
CREATE INDEX IF NOT EXISTS budget_versions_dossier ON budget_versions (dossier);

CREATE TABLE IF NOT EXISTS budget_contributions (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    version_id   bigint NOT NULL REFERENCES budget_versions (id),
    dossier      text NOT NULL DEFAULT '',
    service      text NOT NULL CHECK (service IN ('rm', 'rh', 'ds', 'dr')),
    statut       text NOT NULL DEFAULT 'a_faire' CHECK (statut IN ('a_faire', 'en_cours', 'depose', 'force', 'renvoye')),
    echeance     date,
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (version_id, service)
);

CREATE TABLE IF NOT EXISTS budget_lignes (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    version_id   bigint NOT NULL REFERENCES budget_versions (id),
    dossier      text NOT NULL DEFAULT '',
    compte       text NOT NULL CHECK (compte ~ '^[67][0-9A-Z]{2,12}$'),
    ligne_cr     text CHECK (ligne_cr IS NULL OR ligne_cr ~ '^[A-Z0-9_]{1,30}$'),
    bloc         text,
    mode         text NOT NULL DEFAULT 'saisie' CHECK (mode IN ('reconduction', 'saisie', 'driver_ca', 'driver_cv', 'volume_prix', 'module')),
    params       jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(params) = 'object'),
    montants     bigint[] NOT NULL,
    reference    bigint,
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    piece        text NOT NULL DEFAULT '' CHECK (length(piece) <= 500 AND (piece = '' OR piece ~* '^https?://')),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (version_id, compte),
    CHECK (cardinality(montants) BETWEEN 1 AND 24 AND array_position(montants, NULL) IS NULL)
);
CREATE INDEX IF NOT EXISTS budget_lignes_dossier ON budget_lignes (dossier);

CREATE TABLE IF NOT EXISTS budget_activite (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    version_id   bigint NOT NULL REFERENCES budget_versions (id),
    dossier      text NOT NULL DEFAULT '',
    segment      text NOT NULL CHECK (segment ~ '^[A-Z0-9_]{1,20}$'),
    libelle      text NOT NULL DEFAULT '' CHECK (length(libelle) <= 80),
    compte       text NOT NULL CHECK (compte ~ '^7[0-9A-Z]{2,12}$'),
    unites       bigint[] NOT NULL,
    to_bp        integer[] NOT NULL,
    pm           bigint[] NOT NULL,
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    UNIQUE (version_id, segment),
    CHECK (cardinality(unites) BETWEEN 1 AND 24 AND cardinality(to_bp) = cardinality(unites) AND cardinality(pm) = cardinality(unites)),
    CHECK (array_position(unites, NULL) IS NULL AND array_position(to_bp, NULL) IS NULL AND array_position(pm, NULL) IS NULL),
    CHECK (0 <= ALL (unites) AND 0 <= ALL (to_bp) AND 10000 >= ALL (to_bp) AND 0 <= ALL (pm))
);

CREATE TABLE IF NOT EXISTS budget_rh (
    id             bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    version_id     bigint NOT NULL REFERENCES budget_versions (id),
    dossier        text NOT NULL DEFAULT '',
    poste          text NOT NULL CHECK (length(btrim(poste)) BETWEEN 1 AND 80),
    libelle        text NOT NULL DEFAULT '' CHECK (length(libelle) <= 120),
    type           text NOT NULL DEFAULT 'present' CHECK (type IN ('present', 'entree', 'sortie')),
    etp_centi      integer NOT NULL CHECK (etp_centi BETWEEN 0 AND 100000),
    salaire        bigint NOT NULL CHECK (salaire BETWEEN 0 AND 10000000000),
    mois_debut     text CHECK (mois_debut IS NULL OR mois_debut ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mois_fin       text CHECK (mois_fin IS NULL OR mois_fin ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    taux_charges_bp integer CHECK (taux_charges_bp IS NULL OR taux_charges_bp BETWEEN 0 AND 20000),
    compte_salaire text NOT NULL DEFAULT '6411' CHECK (compte_salaire ~ '^6[0-9A-Z]{2,12}$'),
    compte_charges text NOT NULL DEFAULT '645' CHECK (compte_charges ~ '^6[0-9A-Z]{2,12}$'),
    origine        text NOT NULL DEFAULT 'saisie' CHECK (origine IN ('dsn', 'compta', 'saisie')),
    reference      bigint,
    commentaire    text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    cree_par       text,
    cree_le        timestamptz NOT NULL DEFAULT now(),
    modifie_par    text,
    modifie_le     timestamptz NOT NULL DEFAULT now(),
    CHECK (mois_fin IS NULL OR mois_debut IS NULL OR mois_fin >= mois_debut)
);
CREATE INDEX IF NOT EXISTS budget_rh_version ON budget_rh (version_id);

CREATE TABLE IF NOT EXISTS budget_hypotheses (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    campagne_id  bigint NOT NULL REFERENCES budget_campagnes (id),
    niveau       text NOT NULL CHECK (niveau IN ('groupe', 'region', 'societe')),
    cible        text NOT NULL DEFAULT '' CHECK (cible ~ '^[A-Za-z0-9_-]*$' AND length(cible) <= 60),
    code         text NOT NULL CHECK (code ~ '^[A-Z0-9_]{2,40}$'),
    valeur       numeric(12,4) NOT NULL CHECK (valeur BETWEEN -1000 AND 1000),
    mois_effet   text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    statut       text NOT NULL DEFAULT 'travail' CHECK (statut IN ('travail', 'validee', 'proposee', 'refusee')),
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    decide_par   text,
    decide_le    timestamptz,
    CHECK ((niveau = 'groupe' AND cible = '') OR (niveau <> 'groupe' AND cible <> ''))
);
CREATE INDEX IF NOT EXISTS budget_hypotheses_campagne ON budget_hypotheses (campagne_id);

CREATE TABLE IF NOT EXISTS budget_arbitrages (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    campagne_id  bigint NOT NULL REFERENCES budget_campagnes (id),
    dossier      text CHECK (dossier IS NULL OR dossier ~ '^[A-Z0-9_-]+$'),
    objet        text NOT NULL CHECK (length(btrim(objet)) BETWEEN 1 AND 200),
    demande      text NOT NULL DEFAULT '' CHECK (length(demande) <= 4000),
    decision     text NOT NULL DEFAULT '' CHECK (length(decision) <= 4000),
    statut       text NOT NULL DEFAULT 'demande' CHECK (statut IN ('demande', 'accepte', 'refuse', 'sans_suite')),
    impact       bigint,
    demande_par  text,
    demande_le   timestamptz NOT NULL DEFAULT now(),
    decide_par   text,
    decide_le    timestamptz,
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS budget_notifications (
    id       bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    email    text NOT NULL,
    dossier  text,
    objet    text NOT NULL,
    texte    text NOT NULL DEFAULT '',
    lu       boolean NOT NULL DEFAULT false,
    par      text,
    le       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS budget_notifications_email ON budget_notifications (email);

CREATE TABLE IF NOT EXISTS budget_journal (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    objet       text NOT NULL,
    cle         text,
    dossier     text,
    version_id  bigint,
    action      text NOT NULL,
    avant       jsonb,
    apres       jsonb,
    commentaire text NOT NULL DEFAULT '',
    par         text,
    le          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS budget_journal_dossier ON budget_journal (dossier);
CREATE INDEX IF NOT EXISTS budget_journal_version ON budget_journal (version_id);

-- ---------------------------------------------------------------------------------------------- droits
CREATE OR REPLACE FUNCTION budget_a_role(r text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT role_courant() IS NOT NULL AND EXISTS (SELECT 1 FROM budget_roles b WHERE b.email = email_courant() AND b.role = r)
$$;

-- Contrôle de gestion : administrateurs et personnes au rôle budget « cdg ». Il garde la main de bout en bout.
CREATE OR REPLACE FUNCTION budget_cdg() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT est_administrateur() OR budget_a_role('cdg')
$$;

CREATE OR REPLACE FUNCTION budget_direction() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT budget_a_role('direction')
$$;

-- Ligne du CR de gestion d'un compte : classement publié (plan_comptes, libellé de la ligne EBITDA) ; pour un
-- compte inconnu du plan, compte exact puis préfixe le plus long des règles de la ligne (même règle que la page,
-- fonction ligneDuCompte, sans libellé de compte).
CREATE OR REPLACE FUNCTION budget_ligne_du_compte(c text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  WITH site AS (SELECT contenu FROM donnees_communes WHERE id = 'SITE'),
  lignes AS (SELECT l FROM site, jsonb_array_elements(coalesce(site.contenu -> 'lignes_ebitda', '[]')) AS l),
  du_plan AS (SELECT (SELECT l ->> 'code' FROM lignes WHERE l ->> 'libelle' = site.contenu -> 'plan_comptes' -> c ->> 'ligne_ebitda' LIMIT 1) AS code FROM site),
  regles AS (SELECT l ->> 'code' AS code, p FROM lignes, jsonb_array_elements_text(coalesce(l -> 'regle' -> 'prefixes', '[]')) AS p)
  SELECT coalesce(
    (SELECT code FROM du_plan),
    (SELECT code FROM regles WHERE p = '=' || c LIMIT 1),
    (SELECT code FROM regles WHERE left(p, 1) <> '=' AND position(':' IN p) = 0 AND c LIKE p || '%' ORDER BY length(p) DESC, code LIMIT 1))
$$;

CREATE OR REPLACE FUNCTION budget_bloc_de(ligne text) RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT code FROM budget_blocs WHERE ligne = ANY (lignes) ORDER BY ordre, code LIMIT 1
$$;

-- Saisie d'un bloc sur une version : version en travail, société du parc ; contrôle de gestion à toute étape ;
-- sinon rôle autorisé sur le bloc, étape « contributions » et contribution du service pas encore déposée.
CREATE OR REPLACE FUNCTION budget_saisit(v_id bigint, b text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v budget_versions;
BEGIN
  SELECT * INTO v FROM budget_versions WHERE id = v_id;
  IF NOT FOUND OR v.statut <> 'travail' OR role_courant() IS NULL OR NOT voit_dossier(v.dossier) THEN RETURN false; END IF;
  IF budget_cdg() THEN RETURN true; END IF;
  IF v.etape <> 'contributions' OR b IS NULL THEN RETURN false; END IF;
  RETURN EXISTS (
    SELECT 1 FROM budget_blocs bl JOIN budget_roles r ON r.role = ANY (bl.roles) AND r.email = email_courant()
     WHERE bl.code = b AND NOT bl.automatique
       AND NOT EXISTS (SELECT 1 FROM budget_contributions c WHERE c.version_id = v_id AND c.service = r.role AND c.statut IN ('depose', 'force')));
END
$$;

CREATE OR REPLACE FUNCTION budget_voit_version(v_id bigint) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM budget_versions v WHERE v.id = v_id AND voit_dossier(v.dossier))
$$;

-- ---------------------------------------------------------------------------------------------- traces et journal
CREATE OR REPLACE FUNCTION trace_budget() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE qui text := email_courant(); j jsonb := to_jsonb(NEW);
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF j ? 'cree_par' THEN NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', coalesce(qui, j ->> 'cree_par'), 'cree_le', now())); END IF;
    IF j ? 'demande_par' THEN NEW := jsonb_populate_record(NEW, jsonb_build_object('demande_par', coalesce(qui, j ->> 'demande_par'), 'demande_le', now())); END IF;
  ELSE
    IF j ? 'cree_par' THEN NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', to_jsonb(OLD) -> 'cree_par', 'cree_le', to_jsonb(OLD) -> 'cree_le')); END IF;
    IF j ? 'demande_par' THEN NEW := jsonb_populate_record(NEW, jsonb_build_object('demande_par', to_jsonb(OLD) -> 'demande_par', 'demande_le', to_jsonb(OLD) -> 'demande_le')); END IF;
  END IF;
  IF j ? 'modifie_par' THEN NEW := jsonb_populate_record(NEW, jsonb_build_object('modifie_par', coalesce(qui, j ->> 'modifie_par'), 'modifie_le', now())); END IF;
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION journal_budget() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE o jsonb := CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END;
        n jsonb := CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END;
        x jsonb := coalesce(n, o);
BEGIN
  IF TG_OP = 'UPDATE' AND (o - 'modifie_le' - 'modifie_par') = (n - 'modifie_le' - 'modifie_par') THEN RETURN NULL; END IF;
  INSERT INTO budget_journal (objet, cle, dossier, version_id, action, avant, apres, commentaire, par)
  VALUES (TG_TABLE_NAME, coalesce(x ->> 'id', x ->> 'code', x ->> 'email'), nullif(coalesce(x ->> 'dossier', CASE WHEN x ->> 'niveau' = 'societe' THEN x ->> 'cible' END), ''),
          CASE WHEN TG_TABLE_NAME = 'budget_versions' THEN (x ->> 'id')::bigint ELSE (x ->> 'version_id')::bigint END,
          lower(TG_OP), o, n, coalesce(x ->> 'commentaire', ''), email_courant());
  RETURN NULL;
END
$$;

-- ---------------------------------------------------------------------------------------------- contrôles
-- Lignes, activité et masse salariale : la société vient de la version ; une version qui n'est pas en travail
-- est figée (interdit n° 1) ; le classement d'un compte est posé par la base.
CREATE OR REPLACE FUNCTION controle_budget_contenu() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v budget_versions; nb integer; ligne text; p budget_parametres; ecart bigint; seuil bigint; total bigint;
BEGIN
  IF TG_OP = 'DELETE' THEN
    SELECT * INTO v FROM budget_versions WHERE id = OLD.version_id;
    IF v.statut <> 'travail' THEN RAISE EXCEPTION 'Version % figée (%) : rouvrir le budget pour le modifier.', v.numero, v.statut USING ERRCODE = 'check_violation'; END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.version_id <> OLD.version_id THEN
    RAISE EXCEPTION 'Une ligne ne change pas de version.' USING ERRCODE = 'check_violation';
  END IF;
  SELECT * INTO v FROM budget_versions WHERE id = NEW.version_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Version introuvable.' USING ERRCODE = 'foreign_key_violation'; END IF;
  IF v.statut <> 'travail' THEN
    RAISE EXCEPTION 'Version % figée (%) : rouvrir le budget pour le modifier.', v.numero, v.statut USING ERRCODE = 'check_violation';
  END IF;
  NEW.dossier := v.dossier;
  IF TG_TABLE_NAME = 'budget_lignes' THEN
    IF cardinality(NEW.montants) <> v.nb_mois THEN
      RAISE EXCEPTION 'Une ligne compte % mois pour un exercice de % mois.', cardinality(NEW.montants), v.nb_mois USING ERRCODE = 'check_violation';
    END IF;
    ligne := budget_ligne_du_compte(NEW.compte);
    IF ligne IS NOT NULL THEN NEW.ligne_cr := ligne;
    ELSIF NOT budget_cdg() THEN
      RAISE EXCEPTION 'Compte % non classé dans le CR de gestion : seul le contrôle de gestion le crée.', NEW.compte USING ERRCODE = 'insufficient_privilege';
    END IF;
    NEW.bloc := budget_bloc_de(NEW.ligne_cr);
    IF TG_OP = 'UPDATE' AND NOT budget_cdg() THEN NEW.reference := OLD.reference; END IF;
    -- Commentaire obligatoire au-delà du seuil d'écart (montants saisis ; les montants calculés s'expliquent par leur formule).
    IF NEW.mode IN ('saisie', 'volume_prix') AND NEW.reference IS NOT NULL AND btrim(NEW.commentaire) = ''
       AND coalesce(current_setting('zen.budget_creation', true), '') <> '1' THEN
      SELECT * INTO p FROM budget_parametres WHERE id = 1;
      SELECT coalesce(sum(x), 0) INTO total FROM unnest(NEW.montants) AS x;
      ecart := abs(total - NEW.reference);
      seuil := greatest(p.seuil_commentaire_eur, round(abs(NEW.reference) * p.seuil_commentaire_pct / 100)::bigint);
      IF ecart > seuil THEN
        RAISE EXCEPTION 'Compte % : écart de % € avec la référence N-1, commentaire obligatoire.', NEW.compte, round(ecart / 100.0) USING ERRCODE = 'check_violation';
      END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'budget_activite' THEN
    IF cardinality(NEW.unites) <> v.nb_mois THEN
      RAISE EXCEPTION 'L''activité compte % mois pour un exercice de % mois.', cardinality(NEW.unites), v.nb_mois USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  RETURN NEW;
END
$$;

-- Le contrôle de gestion corrige une ligne déposée par un autre : la base prévient l'auteur précédent.
CREATE OR REPLACE FUNCTION notifier_budget_ligne() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.modifie_par IS NOT NULL AND OLD.modifie_par <> coalesce(email_courant(), '') AND budget_cdg()
     AND (OLD.montants IS DISTINCT FROM NEW.montants OR OLD.mode IS DISTINCT FROM NEW.mode) THEN
    INSERT INTO budget_notifications (email, dossier, objet, texte, par)
    VALUES (OLD.modifie_par, NEW.dossier, 'Ligne corrigée par le contrôle de gestion',
            'Compte ' || NEW.compte || ' : ' || coalesce(nullif(NEW.commentaire, ''), 'sans commentaire'), email_courant());
  END IF;
  RETURN NULL;
END
$$;

-- Versions et contributions : seules les fonctions budget_ouvrir et budget_etape les créent ou les font avancer.
CREATE OR REPLACE FUNCTION controle_budget_workflow() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF coalesce(current_setting('zen.budget_workflow', true), '') = '1' THEN RETURN coalesce(NEW, OLD); END IF;
  IF TG_TABLE_NAME = 'budget_contributions' AND TG_OP = 'UPDATE' AND budget_cdg()
     AND (to_jsonb(NEW) - 'echeance' - 'modifie_par' - 'modifie_le') = (to_jsonb(OLD) - 'echeance' - 'modifie_par' - 'modifie_le') THEN
    RETURN NEW; -- le CDG ajuste une date limite
  END IF;
  RAISE EXCEPTION 'Versions et étapes : utiliser les actions de la page (fonctions budget_ouvrir et budget_etape).' USING ERRCODE = 'insufficient_privilege';
END
$$;

-- Hypothèses : le CDG fixe tout ; les autres proposent une hypothèse de leur société (statut « proposée »).
CREATE OR REPLACE FUNCTION controle_budget_hypothese() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF budget_cdg() THEN
    IF NEW.statut IN ('validee', 'refusee') AND (TG_OP = 'INSERT' OR OLD.statut IS DISTINCT FROM NEW.statut) THEN
      NEW.decide_par := email_courant(); NEW.decide_le := now();
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.niveau <> 'societe' THEN
    RAISE EXCEPTION 'Seul le contrôle de gestion fixe les hypothèses groupe et région.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.statut <> 'proposee' THEN
    RAISE EXCEPTION 'Hypothèse déjà décidée par le contrôle de gestion.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  NEW.statut := 'proposee'; NEW.decide_par := NULL; NEW.decide_le := NULL;
  RETURN NEW;
END
$$;

-- Arbitrages : une demande se crée ; seuls le CDG et la direction décident ; une décision ne se modifie plus.
CREATE OR REPLACE FUNCTION controle_budget_arbitrage() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.statut <> 'demande' AND NOT (budget_cdg() OR budget_direction()) THEN
      RAISE EXCEPTION 'Seuls le contrôle de gestion et la direction décident un arbitrage.' USING ERRCODE = 'insufficient_privilege';
    END IF;
  ELSE
    IF OLD.statut <> 'demande' THEN
      RAISE EXCEPTION 'Arbitrage déjà décidé : il ne se modifie plus.' USING ERRCODE = 'check_violation';
    END IF;
    IF (NEW.campagne_id, NEW.dossier) IS DISTINCT FROM (OLD.campagne_id, OLD.dossier) THEN
      RAISE EXCEPTION 'La campagne et la société d''un arbitrage ne changent pas.' USING ERRCODE = 'check_violation';
    END IF;
    IF NEW.statut <> 'demande' AND NOT (budget_cdg() OR budget_direction()) THEN
      RAISE EXCEPTION 'Seuls le contrôle de gestion et la direction décident un arbitrage.' USING ERRCODE = 'insufficient_privilege';
    END IF;
  END IF;
  IF NEW.statut <> 'demande' THEN NEW.decide_par := email_courant(); NEW.decide_le := now(); END IF;
  RETURN NEW;
END
$$;

-- Le rôle « cdg » donne la main sur tout le budget : seul un administrateur l'attribue (ou SQL Editor, sans connexion).
CREATE OR REPLACE FUNCTION controle_budget_role() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF ((TG_OP <> 'DELETE' AND NEW.role = 'cdg') OR (TG_OP <> 'INSERT' AND OLD.role = 'cdg')) AND email_courant() IS NOT NULL AND NOT est_administrateur() THEN
    RAISE EXCEPTION 'Seul un administrateur attribue le rôle contrôle de gestion.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  IF TG_OP = 'INSERT' THEN NEW.cree_par := email_courant(); NEW.cree_le := now(); END IF;
  RETURN NEW;
END
$$;

-- Interdit n° 2 : ni version, ni contribution, ni arbitrage, ni journal ne se suppriment.
CREATE OR REPLACE FUNCTION budget_sans_suppression() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  RAISE EXCEPTION 'Suppression interdite (%): l''historique du budget est conservé.', TG_TABLE_NAME USING ERRCODE = 'insufficient_privilege';
END
$$;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['budget_parametres', 'budget_blocs', 'budget_campagnes', 'budget_versions', 'budget_contributions', 'budget_lignes',
                           'budget_activite', 'budget_rh', 'budget_hypotheses', 'budget_arbitrages'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_trace', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION trace_budget()', t || '_trace', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['budget_parametres', 'budget_blocs', 'budget_roles', 'budget_campagnes', 'budget_versions', 'budget_contributions',
                           'budget_lignes', 'budget_activite', 'budget_rh', 'budget_hypotheses', 'budget_arbitrages'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_journal', t);
    EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION journal_budget()', t || '_journal', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['budget_lignes', 'budget_activite', 'budget_rh'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_controle', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION controle_budget_contenu()', t || '_controle', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['budget_versions', 'budget_contributions'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_workflow', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION controle_budget_workflow()', t || '_workflow', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['budget_campagnes', 'budget_versions', 'budget_contributions', 'budget_arbitrages', 'budget_journal'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_sans_suppression', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE DELETE ON %I FOR EACH ROW EXECUTE FUNCTION budget_sans_suppression()', t || '_sans_suppression', t);
  END LOOP;
END
$$;
DROP TRIGGER IF EXISTS budget_lignes_notifier ON budget_lignes;
CREATE TRIGGER budget_lignes_notifier AFTER UPDATE ON budget_lignes FOR EACH ROW EXECUTE FUNCTION notifier_budget_ligne();
DROP TRIGGER IF EXISTS budget_hypotheses_controle ON budget_hypotheses;
CREATE TRIGGER budget_hypotheses_controle BEFORE INSERT OR UPDATE ON budget_hypotheses FOR EACH ROW EXECUTE FUNCTION controle_budget_hypothese();
DROP TRIGGER IF EXISTS budget_arbitrages_controle ON budget_arbitrages;
CREATE TRIGGER budget_arbitrages_controle BEFORE INSERT OR UPDATE ON budget_arbitrages FOR EACH ROW EXECUTE FUNCTION controle_budget_arbitrage();
DROP TRIGGER IF EXISTS budget_roles_controle ON budget_roles;
CREATE TRIGGER budget_roles_controle BEFORE INSERT OR UPDATE OR DELETE ON budget_roles FOR EACH ROW EXECUTE FUNCTION controle_budget_role();

-- ---------------------------------------------------------------------------------------------- actions
CREATE OR REPLACE FUNCTION budget_notifier_role(p_role text, p_dossier text, p_objet text, p_texte text) RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n integer;
BEGIN
  INSERT INTO budget_notifications (email, dossier, objet, texte, par)
  SELECT b.email, p_dossier, p_objet, p_texte, email_courant()
    FROM budget_roles b JOIN profils pr ON pr.email = b.email AND pr.actif
   WHERE b.role = p_role
     AND (pr.role = 'administrateur' OR EXISTS (
          SELECT 1 FROM residences r JOIN parcs pa ON pa.utilisateur_email = b.email
           WHERE r.dossier_pennylane = p_dossier
             AND (pa.residence_id = r.id OR pa.groupe_id IN (SELECT rg.groupe_id FROM residence_groupe rg WHERE rg.residence_id = r.id))));
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END
$$;

-- Blocs obligatoires sans aucune donnée dans une version (« ACTIVITE » : segments d'activité ; « PERSONNEL » :
-- lignes de masse salariale ou comptes du bloc).
CREATE OR REPLACE FUNCTION budget_blocs_manquants(v_id bigint) RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(array_agg(b.code ORDER BY b.ordre), '{}') FROM budget_blocs b
   WHERE b.obligatoire AND NOT (
     CASE WHEN b.code = 'ACTIVITE' THEN EXISTS (SELECT 1 FROM budget_activite a WHERE a.version_id = v_id)
          ELSE EXISTS (SELECT 1 FROM budget_lignes l WHERE l.version_id = v_id AND l.bloc = b.code)
            OR (b.code = 'PERSONNEL' AND EXISTS (SELECT 1 FROM budget_rh h WHERE h.version_id = v_id)) END)
$$;

-- Ouverture du budget d'une société (contrôle de gestion) : version 1 en travail, contributions des services avec
-- les dates limites de la campagne, et contenu pré-rempli calculé par la page (réel N-1 retraité, saisonnalité,
-- indexation, drivers, modules). Tout ou rien. Renvoie l'identifiant de la version.
CREATE OR REPLACE FUNCTION budget_ouvrir(p_campagne bigint, p_dossier text, p_mois_debut text, p_nb_mois integer,
                                         p_base jsonb DEFAULT '{}', p_lignes jsonb DEFAULT '[]', p_activite jsonb DEFAULT '[]',
                                         p_rh jsonb DEFAULT '[]')
RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE c budget_campagnes; v_id bigint; fin text; x jsonb; s text;
BEGIN
  IF NOT budget_cdg() OR NOT voit_dossier(p_dossier) THEN
    RAISE EXCEPTION 'Seul le contrôle de gestion ouvre le budget d''une société de son parc.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT * INTO c FROM budget_campagnes WHERE id = p_campagne;
  IF NOT FOUND OR c.statut <> 'ouverte' THEN RAISE EXCEPTION 'Campagne introuvable ou close.' USING ERRCODE = 'check_violation'; END IF;
  IF EXISTS (SELECT 1 FROM budget_versions WHERE campagne_id = p_campagne AND dossier = p_dossier) THEN
    RAISE EXCEPTION 'Le budget de % est déjà ouvert dans cette campagne.', p_dossier USING ERRCODE = 'unique_violation';
  END IF;
  IF p_nb_mois IS NULL OR p_nb_mois NOT BETWEEN 1 AND 24 THEN RAISE EXCEPTION 'Exercice de 1 à 24 mois.' USING ERRCODE = 'check_violation'; END IF;
  fin := to_char(to_date(p_mois_debut || '-01', 'YYYY-MM-DD') + make_interval(months => p_nb_mois - 1), 'YYYY-MM');
  PERFORM set_config('zen.budget_workflow', '1', true);
  PERFORM set_config('zen.budget_creation', '1', true);
  INSERT INTO budget_versions (campagne_id, dossier, numero, statut, etape, mois_debut, mois_fin, nb_mois, base)
  VALUES (p_campagne, p_dossier, 1, 'travail', 'ouverture', p_mois_debut, fin, p_nb_mois, coalesce(p_base, '{}'))
  RETURNING id INTO v_id;
  FOREACH s IN ARRAY ARRAY['rm', 'rh', 'ds', 'dr'] LOOP
    INSERT INTO budget_contributions (version_id, dossier, service, echeance)
    VALUES (v_id, p_dossier, s, nullif(c.echeances ->> CASE WHEN s = 'dr' THEN 'revue_dr' ELSE 'contributions' END, '')::date);
  END LOOP;
  FOR x IN SELECT * FROM jsonb_array_elements(coalesce(p_lignes, '[]')) LOOP
    INSERT INTO budget_lignes (version_id, compte, ligne_cr, mode, params, montants, reference, commentaire)
    VALUES (v_id, x ->> 'compte', x ->> 'ligne_cr', coalesce(x ->> 'mode', 'reconduction'), coalesce(x -> 'params', '{}'),
            ARRAY(SELECT (e)::bigint FROM jsonb_array_elements_text(x -> 'montants') e), (x ->> 'reference')::bigint, coalesce(x ->> 'commentaire', ''));
  END LOOP;
  FOR x IN SELECT * FROM jsonb_array_elements(coalesce(p_activite, '[]')) LOOP
    INSERT INTO budget_activite (version_id, segment, libelle, compte, unites, to_bp, pm)
    VALUES (v_id, x ->> 'segment', coalesce(x ->> 'libelle', ''), x ->> 'compte',
            ARRAY(SELECT (e)::bigint FROM jsonb_array_elements_text(x -> 'unites') e),
            ARRAY(SELECT (e)::integer FROM jsonb_array_elements_text(x -> 'to_bp') e),
            ARRAY(SELECT (e)::bigint FROM jsonb_array_elements_text(x -> 'pm') e));
  END LOOP;
  FOR x IN SELECT * FROM jsonb_array_elements(coalesce(p_rh, '[]')) LOOP
    INSERT INTO budget_rh (version_id, poste, libelle, type, etp_centi, salaire, mois_debut, mois_fin, taux_charges_bp, compte_salaire, compte_charges, origine, reference)
    VALUES (v_id, x ->> 'poste', coalesce(x ->> 'libelle', ''), coalesce(x ->> 'type', 'present'), (x ->> 'etp_centi')::integer, (x ->> 'salaire')::bigint,
            x ->> 'mois_debut', x ->> 'mois_fin', (x ->> 'taux_charges_bp')::integer, coalesce(x ->> 'compte_salaire', '6411'),
            coalesce(x ->> 'compte_charges', '645'), coalesce(x ->> 'origine', 'saisie'), (x ->> 'reference')::bigint);
  END LOOP;
  PERFORM set_config('zen.budget_creation', '', true);
  PERFORM set_config('zen.budget_workflow', '', true);
  RETURN v_id;
END
$$;

-- Avancement du workflow d'une version. Actions :
--   lancer (CDG)            ouverture → contributions ; services en cours ; notification des contributeurs
--   deposer (service, CDG)  contribution du service déposée ; tous les services déposés → revue DR
--   forcer (CDG, motif)     contribution d'un service en retard forcée (le CDG saisit à sa place)
--   renvoyer_service (CDG)  contribution rouverte (retour aux contributions)
--   relancer (CDG)          notification aux personnes du service sur cette société
--   fin_revue (DR, CDG)     revue DR terminée → arbitrage
--   arbitrer (CDG)          passage direct à l'arbitrage
--   proposer (CDG)          version proposée à la direction (blocs obligatoires présents)
--   valider (direction)     version validée, l'ancienne validée passe en « révisée » ; étape clôture
--   renvoyer (direction)    retour au CDG avec commentaire obligatoire
--   reprendre (CDG)         retrait d'une version proposée (retour à l'arbitrage)
--   cloturer (CDG)          la version validée devient la référence de l'exercice
--   rouvrir (CDG, motif)    nouvelle version de travail copiée de la version validée ; l'ancienne reste consultable
-- Renvoie l'identifiant de la version concernée (la nouvelle pour « rouvrir »).
CREATE OR REPLACE FUNCTION budget_etape(p_version bigint, p_action text, p_service text DEFAULT NULL, p_commentaire text DEFAULT '')
RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v budget_versions; cdg boolean := budget_cdg(); com text := btrim(coalesce(p_commentaire, '')); manq text[]; n_id bigint; restant integer;
BEGIN
  SELECT * INTO v FROM budget_versions WHERE id = p_version FOR UPDATE;
  IF NOT FOUND OR role_courant() IS NULL OR NOT voit_dossier(v.dossier) THEN
    RAISE EXCEPTION 'Version introuvable.' USING ERRCODE = 'no_data_found';
  END IF;
  PERFORM set_config('zen.budget_workflow', '1', true);
  IF p_action = 'lancer' THEN
    IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'travail' OR v.etape <> 'ouverture' THEN RAISE EXCEPTION 'Contributions déjà lancées.' USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET etape = 'contributions' WHERE id = v.id;
    UPDATE budget_contributions SET statut = 'en_cours' WHERE version_id = v.id AND service <> 'dr';
    PERFORM budget_notifier_role(s, v.dossier, 'Budget ouvert à la saisie', 'Votre contribution au budget de ' || v.dossier || ' est attendue.')
       FROM unnest(ARRAY['rm', 'rh', 'ds']) AS s;
  ELSIF p_action IN ('deposer', 'forcer', 'renvoyer_service', 'relancer') THEN
    IF p_service IS NULL OR p_service NOT IN ('rm', 'rh', 'ds', 'dr') THEN RAISE EXCEPTION 'Service inconnu.' USING ERRCODE = 'check_violation'; END IF;
    IF v.statut <> 'travail' THEN RAISE EXCEPTION 'Version figée (%).', v.statut USING ERRCODE = 'check_violation'; END IF;
    IF p_action = 'deposer' THEN
      IF NOT (cdg OR budget_a_role(p_service)) THEN RAISE EXCEPTION 'Seul le service % dépose sa contribution.', p_service USING ERRCODE = 'insufficient_privilege'; END IF;
      IF v.etape <> 'contributions' AND NOT (p_service = 'dr' AND v.etape = 'revue_dr') THEN
        RAISE EXCEPTION 'Dépôt possible pendant l''étape des contributions.' USING ERRCODE = 'check_violation';
      END IF;
      UPDATE budget_contributions SET statut = 'depose', commentaire = left(com, 2000) WHERE version_id = v.id AND service = p_service;
    ELSIF p_action = 'forcer' THEN
      IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
      IF com = '' THEN RAISE EXCEPTION 'Motif obligatoire pour forcer une étape.' USING ERRCODE = 'check_violation'; END IF;
      UPDATE budget_contributions SET statut = 'force', commentaire = left(com, 2000) WHERE version_id = v.id AND service = p_service;
      PERFORM budget_notifier_role(p_service, v.dossier, 'Contribution reprise par le contrôle de gestion', com);
    ELSIF p_action = 'renvoyer_service' THEN
      IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
      UPDATE budget_contributions SET statut = 'renvoye', commentaire = left(com, 2000) WHERE version_id = v.id AND service = p_service;
      IF p_service <> 'dr' AND v.etape IN ('revue_dr', 'arbitrage') THEN UPDATE budget_versions SET etape = 'contributions' WHERE id = v.id; END IF;
      PERFORM budget_notifier_role(p_service, v.dossier, 'Contribution renvoyée par le contrôle de gestion', com);
    ELSE
      IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
      PERFORM budget_notifier_role(p_service, v.dossier, 'Relance : budget de ' || v.dossier, coalesce(nullif(com, ''), 'Votre contribution est attendue.'));
    END IF;
    IF p_action IN ('deposer', 'forcer') AND v.etape = 'contributions' THEN
      SELECT count(*) INTO restant FROM budget_contributions WHERE version_id = v.id AND service IN ('rm', 'rh', 'ds') AND statut NOT IN ('depose', 'force');
      IF restant = 0 THEN
        UPDATE budget_versions SET etape = 'revue_dr' WHERE id = v.id;
        UPDATE budget_contributions SET statut = 'en_cours' WHERE version_id = v.id AND service = 'dr' AND statut IN ('a_faire', 'renvoye');
        PERFORM budget_notifier_role('dr', v.dossier, 'Budget prêt pour la revue', 'Les contributions de ' || v.dossier || ' sont déposées.');
      END IF;
    END IF;
    IF p_action IN ('deposer', 'forcer') AND p_service = 'dr' AND v.etape = 'revue_dr' THEN
      UPDATE budget_versions SET etape = 'arbitrage' WHERE id = v.id;
    END IF;
  ELSIF p_action = 'fin_revue' THEN
    IF NOT (cdg OR budget_a_role('dr')) THEN RAISE EXCEPTION 'Action réservée au directeur régional et au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'travail' OR v.etape <> 'revue_dr' THEN RAISE EXCEPTION 'La version n''est pas en revue DR.' USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_contributions SET statut = 'depose', commentaire = left(com, 2000) WHERE version_id = v.id AND service = 'dr';
    UPDATE budget_versions SET etape = 'arbitrage' WHERE id = v.id;
  ELSIF p_action = 'arbitrer' THEN
    IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'travail' OR v.etape IN ('ouverture', 'arbitrage') THEN RAISE EXCEPTION 'Passage à l''arbitrage impossible depuis cette étape.' USING ERRCODE = 'check_violation'; END IF;
    IF com = '' THEN RAISE EXCEPTION 'Motif obligatoire pour forcer une étape.' USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET etape = 'arbitrage' WHERE id = v.id;
  ELSIF p_action = 'proposer' THEN
    IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'travail' OR v.etape <> 'arbitrage' THEN RAISE EXCEPTION 'La version doit être à l''étape d''arbitrage.' USING ERRCODE = 'check_violation'; END IF;
    manq := budget_blocs_manquants(v.id);
    IF cardinality(manq) > 0 THEN RAISE EXCEPTION 'Bloc obligatoire manquant : %.', array_to_string(manq, ', ') USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET statut = 'proposee', etape = 'validation', propose_par = email_courant(), propose_le = now() WHERE id = v.id;
    PERFORM budget_notifier_role('direction', v.dossier, 'Budget proposé à la validation', 'Budget de ' || v.dossier || ', version ' || v.numero || '.');
  ELSIF p_action = 'valider' THEN
    IF NOT budget_direction() THEN RAISE EXCEPTION 'Validation finale réservée à la direction.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'proposee' THEN RAISE EXCEPTION 'Seule une version proposée se valide.' USING ERRCODE = 'check_violation'; END IF;
    manq := budget_blocs_manquants(v.id);
    IF cardinality(manq) > 0 THEN RAISE EXCEPTION 'Bloc obligatoire manquant : %.', array_to_string(manq, ', ') USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET statut = 'revisee' WHERE campagne_id = v.campagne_id AND dossier = v.dossier AND statut = 'validee';
    UPDATE budget_versions SET statut = 'validee', etape = 'cloture', valide_par = email_courant(), valide_le = now() WHERE id = v.id;
  ELSIF p_action IN ('renvoyer', 'reprendre') THEN
    IF p_action = 'renvoyer' AND NOT budget_direction() THEN RAISE EXCEPTION 'Action réservée à la direction.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF p_action = 'reprendre' AND NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'proposee' THEN RAISE EXCEPTION 'Seule une version proposée se renvoie.' USING ERRCODE = 'check_violation'; END IF;
    IF com = '' THEN RAISE EXCEPTION 'Commentaire obligatoire.' USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET statut = 'travail', etape = 'arbitrage', propose_par = NULL, propose_le = NULL WHERE id = v.id;
    IF p_action = 'renvoyer' THEN PERFORM budget_notifier_role('cdg', v.dossier, 'Budget renvoyé par la direction', com); END IF;
  ELSIF p_action = 'cloturer' THEN
    IF NOT cdg THEN RAISE EXCEPTION 'Action réservée au contrôle de gestion.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'validee' OR v.etape <> 'cloture' THEN RAISE EXCEPTION 'Seule une version validée se clôture.' USING ERRCODE = 'check_violation'; END IF;
    UPDATE budget_versions SET etape = 'close', cloture_par = email_courant(), cloture_le = now() WHERE id = v.id;
  ELSIF p_action = 'rouvrir' THEN
    IF NOT cdg THEN RAISE EXCEPTION 'Seul le contrôle de gestion rouvre un budget validé.' USING ERRCODE = 'insufficient_privilege'; END IF;
    IF v.statut <> 'validee' THEN RAISE EXCEPTION 'Seul un budget validé se rouvre.' USING ERRCODE = 'check_violation'; END IF;
    IF com = '' THEN RAISE EXCEPTION 'Motif obligatoire pour rouvrir un budget validé.' USING ERRCODE = 'check_violation'; END IF;
    IF EXISTS (SELECT 1 FROM budget_versions WHERE campagne_id = v.campagne_id AND dossier = v.dossier AND statut IN ('travail', 'proposee')) THEN
      RAISE EXCEPTION 'Une version révisée est déjà en cours.' USING ERRCODE = 'unique_violation';
    END IF;
    INSERT INTO budget_versions (campagne_id, dossier, numero, statut, etape, mois_debut, mois_fin, nb_mois, base, revision_de, motif)
    SELECT campagne_id, dossier, (SELECT max(numero) + 1 FROM budget_versions WHERE campagne_id = v.campagne_id AND dossier = v.dossier),
           'travail', 'arbitrage', mois_debut, mois_fin, nb_mois, base, id, left(com, 2000)
      FROM budget_versions WHERE id = v.id RETURNING id INTO n_id;
    INSERT INTO budget_contributions (version_id, dossier, service, statut, echeance, commentaire)
    SELECT n_id, dossier, service, statut, echeance, commentaire FROM budget_contributions WHERE version_id = v.id;
    PERFORM set_config('zen.budget_creation', '1', true);
    INSERT INTO budget_lignes (version_id, compte, ligne_cr, mode, params, montants, reference, commentaire, piece)
    SELECT n_id, compte, ligne_cr, mode, params, montants, reference, commentaire, piece FROM budget_lignes WHERE version_id = v.id;
    INSERT INTO budget_activite (version_id, segment, libelle, compte, unites, to_bp, pm, commentaire)
    SELECT n_id, segment, libelle, compte, unites, to_bp, pm, commentaire FROM budget_activite WHERE version_id = v.id;
    INSERT INTO budget_rh (version_id, poste, libelle, type, etp_centi, salaire, mois_debut, mois_fin, taux_charges_bp, compte_salaire, compte_charges, origine, reference, commentaire)
    SELECT n_id, poste, libelle, type, etp_centi, salaire, mois_debut, mois_fin, taux_charges_bp, compte_salaire, compte_charges, origine, reference, commentaire
      FROM budget_rh WHERE version_id = v.id;
    PERFORM set_config('zen.budget_creation', '', true);
  ELSE
    RAISE EXCEPTION 'Action inconnue : %.', p_action USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO budget_journal (objet, cle, dossier, version_id, action, apres, commentaire, par)
  VALUES ('etape', p_action, v.dossier, coalesce(n_id, v.id), p_action, jsonb_build_object('service', p_service), left(com, 2000), email_courant());
  PERFORM set_config('zen.budget_workflow', '', true);
  RETURN coalesce(n_id, v.id);
END
$$;

-- ---------------------------------------------------------------------------------------------- règles par ligne
ALTER TABLE budget_parametres    ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_blocs         ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_roles         ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_campagnes     ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_versions      ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_contributions ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_lignes        ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_activite      ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_rh            ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_hypotheses    ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_arbitrages    ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE budget_journal       ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS budget_parametres_lecture ON budget_parametres;
CREATE POLICY budget_parametres_lecture ON budget_parametres FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS budget_parametres_cdg ON budget_parametres;
CREATE POLICY budget_parametres_cdg ON budget_parametres FOR UPDATE TO authenticated USING (budget_cdg()) WITH CHECK (budget_cdg());

DROP POLICY IF EXISTS budget_blocs_lecture ON budget_blocs;
CREATE POLICY budget_blocs_lecture ON budget_blocs FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS budget_blocs_cdg ON budget_blocs;
CREATE POLICY budget_blocs_cdg ON budget_blocs FOR ALL TO authenticated USING (budget_cdg()) WITH CHECK (budget_cdg());

DROP POLICY IF EXISTS budget_roles_lecture ON budget_roles;
CREATE POLICY budget_roles_lecture ON budget_roles FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS budget_roles_cdg ON budget_roles;
CREATE POLICY budget_roles_cdg ON budget_roles FOR ALL TO authenticated USING (budget_cdg()) WITH CHECK (budget_cdg());

DROP POLICY IF EXISTS budget_campagnes_lecture ON budget_campagnes;
CREATE POLICY budget_campagnes_lecture ON budget_campagnes FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS budget_campagnes_ajout ON budget_campagnes;
CREATE POLICY budget_campagnes_ajout ON budget_campagnes FOR INSERT TO authenticated WITH CHECK (budget_cdg());
DROP POLICY IF EXISTS budget_campagnes_modif ON budget_campagnes;
CREATE POLICY budget_campagnes_modif ON budget_campagnes FOR UPDATE TO authenticated USING (budget_cdg()) WITH CHECK (budget_cdg());

DROP POLICY IF EXISTS budget_versions_lecture ON budget_versions;
CREATE POLICY budget_versions_lecture ON budget_versions FOR SELECT TO authenticated USING (voit_dossier(dossier));

DROP POLICY IF EXISTS budget_contributions_lecture ON budget_contributions;
CREATE POLICY budget_contributions_lecture ON budget_contributions FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS budget_contributions_echeance ON budget_contributions;
CREATE POLICY budget_contributions_echeance ON budget_contributions FOR UPDATE TO authenticated
  USING (budget_cdg() AND voit_dossier(dossier)) WITH CHECK (budget_cdg() AND voit_dossier(dossier));

DROP POLICY IF EXISTS budget_lignes_lecture ON budget_lignes;
CREATE POLICY budget_lignes_lecture ON budget_lignes FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS budget_lignes_ajout ON budget_lignes;
CREATE POLICY budget_lignes_ajout ON budget_lignes FOR INSERT TO authenticated WITH CHECK (budget_saisit(version_id, bloc));
DROP POLICY IF EXISTS budget_lignes_modif ON budget_lignes;
CREATE POLICY budget_lignes_modif ON budget_lignes FOR UPDATE TO authenticated
  USING (budget_saisit(version_id, bloc)) WITH CHECK (budget_saisit(version_id, bloc));
DROP POLICY IF EXISTS budget_lignes_suppr ON budget_lignes;
CREATE POLICY budget_lignes_suppr ON budget_lignes FOR DELETE TO authenticated USING (budget_saisit(version_id, bloc));

DROP POLICY IF EXISTS budget_activite_lecture ON budget_activite;
CREATE POLICY budget_activite_lecture ON budget_activite FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS budget_activite_ecriture ON budget_activite;
CREATE POLICY budget_activite_ecriture ON budget_activite FOR ALL TO authenticated
  USING (budget_saisit(version_id, 'ACTIVITE')) WITH CHECK (budget_saisit(version_id, 'ACTIVITE'));

DROP POLICY IF EXISTS budget_rh_lecture ON budget_rh;
CREATE POLICY budget_rh_lecture ON budget_rh FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS budget_rh_ecriture ON budget_rh;
CREATE POLICY budget_rh_ecriture ON budget_rh FOR ALL TO authenticated
  USING (budget_saisit(version_id, 'PERSONNEL')) WITH CHECK (budget_saisit(version_id, 'PERSONNEL'));

DROP POLICY IF EXISTS budget_hypotheses_lecture ON budget_hypotheses;
CREATE POLICY budget_hypotheses_lecture ON budget_hypotheses FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL AND (niveau <> 'societe' OR voit_dossier(cible)));
DROP POLICY IF EXISTS budget_hypotheses_ajout ON budget_hypotheses;
CREATE POLICY budget_hypotheses_ajout ON budget_hypotheses FOR INSERT TO authenticated
  WITH CHECK (budget_cdg() OR (niveau = 'societe' AND voit_dossier(cible) AND EXISTS (SELECT 1 FROM budget_roles b WHERE b.email = email_courant())));
DROP POLICY IF EXISTS budget_hypotheses_modif ON budget_hypotheses;
CREATE POLICY budget_hypotheses_modif ON budget_hypotheses FOR UPDATE TO authenticated
  USING (budget_cdg() OR (cree_par = email_courant() AND statut = 'proposee'))
  WITH CHECK (budget_cdg() OR (niveau = 'societe' AND voit_dossier(cible)));
DROP POLICY IF EXISTS budget_hypotheses_suppr ON budget_hypotheses;
CREATE POLICY budget_hypotheses_suppr ON budget_hypotheses FOR DELETE TO authenticated
  USING (budget_cdg() AND statut IN ('travail', 'proposee', 'refusee'));

DROP POLICY IF EXISTS budget_arbitrages_lecture ON budget_arbitrages;
CREATE POLICY budget_arbitrages_lecture ON budget_arbitrages FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL AND (dossier IS NULL OR voit_dossier(dossier)));
DROP POLICY IF EXISTS budget_arbitrages_ajout ON budget_arbitrages;
CREATE POLICY budget_arbitrages_ajout ON budget_arbitrages FOR INSERT TO authenticated
  WITH CHECK ((budget_cdg() OR budget_direction() OR EXISTS (SELECT 1 FROM budget_roles b WHERE b.email = email_courant()))
              AND (dossier IS NULL AND (budget_cdg() OR budget_direction()) OR voit_dossier(dossier)));
DROP POLICY IF EXISTS budget_arbitrages_modif ON budget_arbitrages;
CREATE POLICY budget_arbitrages_modif ON budget_arbitrages FOR UPDATE TO authenticated
  USING ((budget_cdg() OR budget_direction() OR demande_par = email_courant()) AND (dossier IS NULL OR voit_dossier(dossier)))
  WITH CHECK ((budget_cdg() OR budget_direction() OR demande_par = email_courant()) AND (dossier IS NULL OR voit_dossier(dossier)));

DROP POLICY IF EXISTS budget_notifications_lecture ON budget_notifications;
CREATE POLICY budget_notifications_lecture ON budget_notifications FOR SELECT TO authenticated USING (email = email_courant());
DROP POLICY IF EXISTS budget_notifications_lu ON budget_notifications;
CREATE POLICY budget_notifications_lu ON budget_notifications FOR UPDATE TO authenticated
  USING (email = email_courant()) WITH CHECK (email = email_courant());

DROP POLICY IF EXISTS budget_journal_lecture ON budget_journal;
CREATE POLICY budget_journal_lecture ON budget_journal FOR SELECT TO authenticated
  USING (CASE WHEN dossier IS NULL THEN role_courant() IS NOT NULL ELSE voit_dossier(dossier) END);

REVOKE ALL ON budget_parametres, budget_blocs, budget_roles, budget_campagnes, budget_versions, budget_contributions, budget_lignes,
              budget_activite, budget_rh, budget_hypotheses, budget_arbitrages, budget_notifications, budget_journal FROM anon;
REVOKE ALL ON FUNCTION budget_ouvrir(bigint, text, text, integer, jsonb, jsonb, jsonb, jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION budget_etape(bigint, text, text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION budget_notifier_role(text, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON budget_parametres TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON budget_blocs, budget_roles, budget_lignes, budget_activite, budget_rh, budget_hypotheses TO authenticated;
GRANT SELECT, INSERT, UPDATE ON budget_campagnes, budget_arbitrages TO authenticated;
GRANT SELECT ON budget_versions, budget_journal TO authenticated;
GRANT SELECT, UPDATE ON budget_contributions, budget_notifications TO authenticated;
GRANT EXECUTE ON FUNCTION budget_ouvrir(bigint, text, text, integer, jsonb, jsonb, jsonb, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION budget_etape(bigint, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION budget_blocs_manquants(bigint) TO authenticated;
