-- INSTALLATION COMPLÈTE DE LA BASE DE TEST SUPABASE (lots 12 à 32). À coller en une fois dans SQL Editor.
-- Fichier assemblé par scripts/assembler_installation.py : remise à zéro + migrations + données de départ.
-- Remet la base de test à zéro : données fictives uniquement. Ne jamais exécuter sur une base réelle.
-- Après l'avoir lancé, relancer la publication des données (GitHub, Actions, « Run workflow »).

-- ===================== scripts/reinitialiser_base_test.sql =====================
-- Remise à zéro de la BASE DE TEST Supabase (données fictives uniquement).
-- Supprime les tableaux et fonctions des lots 12 à 43, y compris ceux d'une version précédente.
-- Ne jamais exécuter sur une base contenant des données réelles.

DROP TABLE IF EXISTS historique_fec_morceaux, historique_fec, lots_journal, lots_situations, lots_motifs, lots_typologies, loyers_journal, loyers_habilitations, loyers_suivi, loyers_negociations, loyers_officiel, loyers_paliers, loyers_hypotheses, loyers_residences, loyers_parametres, prompts_utilisations, societes_journal, residence_identifiants, classements, ecarts_journal, ecarts_suivi, analyse_parametres, dsn_postes, dsn_journal, dsn_mois, dsn_etablissements, paquets_claude, missions_versions, missions_claude, virements_suivis, tresorerie_previsions, compta_journal, fees_clotures, ca_regles, fees_regles, fees_rubriques, residence_modele, kpi_journal, kpi_catalogue, kpi_modeles, connexions_pennylane, cle_jetons, depots_kpi, kpi_mois, pennylane_magasin, pennylane_etat, pennylane_ecritures, pennylane_lignes, lettrages_pennylane, synchronisations, parametres_import, mesures_importees, comptes_bancaires, lissages, ajustements, comptes_simules, donnees_residences, donnees_communes,
  parcs, residence_groupe, groupes, residences, profils CASCADE;

DROP FUNCTION IF EXISTS fec_deposer(text, date, date, text, text, bigint, jsonb, text[], boolean), fec_retirer(bigint), journal_lots(), trace_lots(), controle_lots_liste(), controle_lots_situation(), loyers_importer(jsonb), loyers_valider_negociation(bigint, bigint, boolean, text), journal_loyers(), controle_loyers_suivi(), controle_loyers_negociation(), controle_loyers_officiel(), controle_loyers_hypothese(), controle_loyers_palier(), trace_loyers(), saisit_loyers(text), negocie_loyers(), trace_societe(), trace_auteur(), garde_groupe_parc(), controle_classement_exclusif(), controle_groupe_classement(), journal_societes(), trace_ecart_suivi(), journal_ecart_suivi(), trace_analyse_parametres(), trace_dsn_poste(), trace_dsn_etablissement(), suivre_dsn_etablissement(), trace_dsn_mois(), journal_dsn_mois(), trace_mission_claude(), trace_paquet_claude(), controle_fees_rubrique(), trace_compta(), garde_cloture(), trace_virement(), journal_compta(), controle_kpi_catalogue(), journal_kpi_catalogue(), trace_residence_modele(), controle_signe_mesure(), trace_connexion_pennylane(), trace_cle_jetons(), trace_kpi(), garde_code_mews(), trace_lettrage(), trace_parametres_import(), trace_import(), gere_ajustement(boolean, text[]), voit_ajustement(boolean, text[]),
  modifie_dossier(text), voit_dossier(text), ajustements_trace(),
  voit_groupe(text), voit_residence(text), modifie_residence(text),
  est_administrateur(), role_courant(), email_courant(), utilisateur_courant() CASCADE;

-- Rôle d'une version précédente du lot 12, devenu inutile.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_utilisateur') THEN
    BEGIN
      EXECUTE 'REVOKE ALL ON SCHEMA public FROM app_utilisateur';
      EXECUTE 'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM app_utilisateur';
      EXECUTE 'DROP ROLE app_utilisateur';
    EXCEPTION WHEN others THEN
      RAISE NOTICE 'Rôle app_utilisateur non supprimé : %', SQLERRM;
    END;
  END IF;
END
$$;

-- ===================== migrations/001_profils.sql =====================
-- Migration 001 : profils des utilisateurs (lot 12, décisions 0004 et 0006).
-- SQL standard PostgreSQL. Aucune donnée réelle : les comptes de connexion sont gérés
-- par le service de connexion (Supabase aujourd'hui, Microsoft 365 demain) ; ce tableau
-- ne contient que l'adresse, le nom affiché et le rôle dans le logiciel.

CREATE TABLE IF NOT EXISTS profils (
    email   text PRIMARY KEY CHECK (email = lower(email) AND position('@' in email) > 1),
    nom     text NOT NULL,
    role    text NOT NULL CHECK (role IN ('administrateur', 'collaborateur', 'lecture')),
    actif   boolean NOT NULL DEFAULT true,
    fictif  boolean NOT NULL DEFAULT true
);

-- ===================== migrations/002_residences_groupes_parcs.sql =====================
-- Migration 002 : résidences, groupes, appartenance et parcs (lot 12).
-- Une résidence correspond à un dossier Pennylane. Identifiants en [A-Z0-9_-] (invariant 11).

CREATE TABLE IF NOT EXISTS residences (
    id                text PRIMARY KEY CHECK (id ~ '^[A-Z0-9_-]+$'),
    libelle           text NOT NULL,
    dossier_pennylane text CHECK (dossier_pennylane IS NULL OR dossier_pennylane ~ '^[A-Z0-9_-]+$'),
    fictif            boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS groupes (
    id      text PRIMARY KEY CHECK (id ~ '^[A-Z0-9_-]+$'),
    libelle text NOT NULL,
    fictif  boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS residence_groupe (
    residence_id text NOT NULL REFERENCES residences(id) ON UPDATE CASCADE ON DELETE CASCADE,
    groupe_id    text NOT NULL REFERENCES groupes(id) ON UPDATE CASCADE ON DELETE CASCADE,
    PRIMARY KEY (residence_id, groupe_id)
);

-- Un élément de parc donne à un utilisateur UNE résidence ou UN groupe.
-- Donner un groupe donne aussi les résidences ajoutées plus tard à ce groupe.
CREATE TABLE IF NOT EXISTS parcs (
    id                bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    utilisateur_email text NOT NULL REFERENCES profils(email) ON UPDATE CASCADE ON DELETE CASCADE,
    residence_id      text REFERENCES residences(id) ON UPDATE CASCADE ON DELETE CASCADE,
    groupe_id         text REFERENCES groupes(id) ON UPDATE CASCADE ON DELETE CASCADE,
    CHECK ((residence_id IS NULL) <> (groupe_id IS NULL))
);

CREATE UNIQUE INDEX IF NOT EXISTS parcs_unique_residence
    ON parcs (utilisateur_email, residence_id) WHERE residence_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS parcs_unique_groupe
    ON parcs (utilisateur_email, groupe_id) WHERE groupe_id IS NOT NULL;

-- ===================== migrations/003_droits.sql =====================
-- Migration 003 : droits d'accès vérifiés dans la base (lot 12, décisions 0004 et 0006).
--
-- Qui est connecté ? L'adresse e-mail présente dans le jeton de connexion
-- (réglage standard 'request.jwt.claims', rempli par PostgREST, utilisé par Supabase).
-- Le passage à Microsoft 365 ne change rien ici : le jeton contiendra toujours l'adresse.
--
-- Rôles PostgreSQL : 'authenticated' (personne connectée) et 'anon' (personne non connectée).
-- Ils existent déjà sur Supabase ; ils sont créés ici s'ils manquent (autre serveur, tests).

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
END
$$;

-- Adresse de la personne connectée (NULL si personne).
CREATE OR REPLACE FUNCTION email_courant() RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT nullif(lower(coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::json ->> 'email'), '')
$$;

-- Rôle dans le logiciel de la personne connectée (NULL si inconnue ou désactivée).
CREATE OR REPLACE FUNCTION role_courant() RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT role FROM profils WHERE email = email_courant() AND actif
$$;

CREATE OR REPLACE FUNCTION est_administrateur() RETURNS boolean
LANGUAGE sql STABLE AS $$
  SELECT coalesce(role_courant() = 'administrateur', false)
$$;

-- Une résidence est visible si elle est dans le parc, directement ou par un groupe.
CREATE OR REPLACE FUNCTION voit_residence(r text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(role_courant() = 'administrateur', false) OR (
    role_courant() IS NOT NULL AND EXISTS (
      SELECT 1 FROM parcs p
      WHERE p.utilisateur_email = email_courant()
        AND (p.residence_id = r
             OR p.groupe_id IN (SELECT rg.groupe_id FROM residence_groupe rg
                                WHERE rg.residence_id = r))
    )
  )
$$;

-- Modifier une résidence : administrateur, ou collaborateur sur son parc.
CREATE OR REPLACE FUNCTION modifie_residence(r text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(role_courant() IN ('administrateur', 'collaborateur'), false) AND voit_residence(r)
$$;

-- Un groupe est visible s'il figure dans le parc.
CREATE OR REPLACE FUNCTION voit_groupe(g text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT coalesce(role_courant() = 'administrateur', false) OR (
    role_courant() IS NOT NULL AND EXISTS (
      SELECT 1 FROM parcs p WHERE p.utilisateur_email = email_courant() AND p.groupe_id = g
    )
  )
$$;

ALTER TABLE profils          ENABLE ROW LEVEL SECURITY;
ALTER TABLE residences       ENABLE ROW LEVEL SECURITY;
ALTER TABLE groupes          ENABLE ROW LEVEL SECURITY;
ALTER TABLE residence_groupe ENABLE ROW LEVEL SECURITY;
ALTER TABLE parcs            ENABLE ROW LEVEL SECURITY;

-- profils : chacun lit son profil ; l'administrateur lit et gère tous les profils.
DROP POLICY IF EXISTS profils_lecture ON profils;
CREATE POLICY profils_lecture ON profils FOR SELECT TO authenticated
  USING (email = email_courant() OR est_administrateur());
DROP POLICY IF EXISTS profils_admin ON profils;
CREATE POLICY profils_admin ON profils FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

-- residences : lecture selon le parc ; modification selon le rôle ; création et suppression admin.
DROP POLICY IF EXISTS residences_lecture ON residences;
CREATE POLICY residences_lecture ON residences FOR SELECT TO authenticated
  USING (voit_residence(id));
DROP POLICY IF EXISTS residences_modification ON residences;
CREATE POLICY residences_modification ON residences FOR UPDATE TO authenticated
  USING (modifie_residence(id)) WITH CHECK (modifie_residence(id));
DROP POLICY IF EXISTS residences_creation ON residences;
CREATE POLICY residences_creation ON residences FOR INSERT TO authenticated
  WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS residences_suppression ON residences;
CREATE POLICY residences_suppression ON residences FOR DELETE TO authenticated
  USING (est_administrateur());

-- groupes : lecture selon le parc ; écriture administrateur.
DROP POLICY IF EXISTS groupes_lecture ON groupes;
CREATE POLICY groupes_lecture ON groupes FOR SELECT TO authenticated
  USING (voit_groupe(id));
DROP POLICY IF EXISTS groupes_admin ON groupes;
CREATE POLICY groupes_admin ON groupes FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

-- appartenance d'une résidence à un groupe : lisible si la résidence l'est ; écriture admin.
DROP POLICY IF EXISTS residence_groupe_lecture ON residence_groupe;
CREATE POLICY residence_groupe_lecture ON residence_groupe FOR SELECT TO authenticated
  USING (voit_residence(residence_id));
DROP POLICY IF EXISTS residence_groupe_admin ON residence_groupe;
CREATE POLICY residence_groupe_admin ON residence_groupe FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

-- parcs : chacun lit son parc ; écriture administrateur.
DROP POLICY IF EXISTS parcs_lecture ON parcs;
CREATE POLICY parcs_lecture ON parcs FOR SELECT TO authenticated
  USING (utilisateur_email = email_courant() OR est_administrateur());
DROP POLICY IF EXISTS parcs_admin ON parcs;
CREATE POLICY parcs_admin ON parcs FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

-- Une personne non connectée n'a accès à rien.
REVOKE ALL ON profils, residences, groupes, residence_groupe, parcs FROM anon;
REVOKE ALL ON SEQUENCE parcs_id_seq FROM anon;

GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON profils, residences, groupes, residence_groupe, parcs
  TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE parcs_id_seq TO authenticated;

-- ===================== migrations/004_donnees_ajustements.sql =====================
-- Migration 004 : données calculées par le moteur et ajustements partagés (lot 13, décision 0007).
-- SQL standard PostgreSQL, rejouable. Aucun calcul comptable dans la base : elle stocke les
-- résultats du moteur Python (publiés par GitHub Actions) et les ajustements saisis dans la page.
--
-- donnees_communes   : paramètres communs du site (KPI, lignes EBITDA et SIG, modèle PCG...).
--                      Aucune donnée propre à une résidence.
-- donnees_residences : une ligne par résidence (compte de résultat figé, montants mensuels par
--                      compte, trésorerie, couverture). Lisible selon le parc, comme residences.
-- comptes_simules    : comptes créés pour porter des provisions (exemple 70610000P).
-- ajustements        : provisions, ajustements de compte et lissages, actifs dès leur création.
--
-- Écriture des données publiées : uniquement par le rôle de service (GitHub Actions, clé secrète
-- gardée dans les secrets GitHub). Aucune règle n'autorise une personne connectée à les modifier.

-- Phase test : tout est fictif. La contrainte empêche d'enregistrer une ligne marquée réelle.
CREATE TABLE IF NOT EXISTS donnees_communes (
    id        text PRIMARY KEY CHECK (id = 'SITE'),
    contenu   jsonb NOT NULL CHECK (jsonb_typeof(contenu) = 'object'),
    empreinte text NOT NULL,
    genere_le timestamptz NOT NULL DEFAULT now(),
    fictif    boolean NOT NULL DEFAULT true CHECK (fictif)
);

CREATE TABLE IF NOT EXISTS donnees_residences (
    residence_id text PRIMARY KEY REFERENCES residences(id) ON UPDATE CASCADE ON DELETE CASCADE,
    contenu      jsonb NOT NULL CHECK (jsonb_typeof(contenu) = 'object'),
    empreinte    text NOT NULL,
    genere_le    timestamptz NOT NULL DEFAULT now(),
    fictif       boolean NOT NULL DEFAULT true CHECK (fictif)
);

CREATE TABLE IF NOT EXISTS comptes_simules (
    numero   text PRIMARY KEY CHECK (numero ~ '^[67][0-9A-Z]{2,12}$'),
    libelle  text NOT NULL CHECK (length(btrim(libelle)) > 0),
    cree_par text DEFAULT email_courant(),
    cree_le  timestamptz NOT NULL DEFAULT now()
);

-- Un ajustement porte soit sur toutes les résidences (y compris celles ajoutées plus tard),
-- soit sur une liste de dossiers Pennylane. Le reste de sa définition (libellé, compte, règle,
-- saisie, lissage) est un objet structuré lu comme des données, jamais interprété (invariant 6).
CREATE TABLE IF NOT EXISTS ajustements (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    portee_tous boolean NOT NULL DEFAULT false,
    dossiers    text[] NOT NULL DEFAULT '{}',
    contenu     jsonb NOT NULL CHECK (jsonb_typeof(contenu) = 'object'),
    actif       boolean NOT NULL DEFAULT true,
    rev         integer NOT NULL DEFAULT 1 CHECK (rev >= 1),
    cree_par    text DEFAULT email_courant(),
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text DEFAULT email_courant(),
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    CHECK (portee_tous <> (cardinality(dossiers) > 0))
);

-- Auteur et date de la dernière modification, renseignés par la base (pas par la page).
CREATE OR REPLACE FUNCTION ajustements_trace() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.modifie_par := email_courant();
  NEW.modifie_le := now();
  NEW.cree_par := OLD.cree_par;
  NEW.cree_le := OLD.cree_le;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS ajustements_trace ON ajustements;
CREATE TRIGGER ajustements_trace BEFORE UPDATE ON ajustements
  FOR EACH ROW EXECUTE FUNCTION ajustements_trace();

-- Un dossier Pennylane est visible (modifiable) si sa résidence l'est (règles du lot 12).
CREATE OR REPLACE FUNCTION voit_dossier(d text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM residences r WHERE r.dossier_pennylane = d AND voit_residence(r.id))
$$;

CREATE OR REPLACE FUNCTION modifie_dossier(d text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM residences r WHERE r.dossier_pennylane = d AND modifie_residence(r.id))
$$;

-- Lecture d'un ajustement : administrateur ; ou ajustement « toutes les résidences » (il change
-- les chiffres de tout le monde) ; ou toutes ses résidences sont dans le parc.
CREATE OR REPLACE FUNCTION voit_ajustement(tous boolean, ds text[]) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT role_courant() IS NOT NULL AND (
       est_administrateur()
    OR tous
    OR (cardinality(ds) > 0 AND NOT EXISTS (SELECT 1 FROM unnest(ds) AS x(d) WHERE NOT voit_dossier(x.d)))
  )
$$;

-- Création, modification, suppression : administrateur ; ou collaborateur sur des résidences
-- toutes dans son parc. Seul l'administrateur gère un ajustement « toutes les résidences ».
CREATE OR REPLACE FUNCTION gere_ajustement(tous boolean, ds text[]) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT est_administrateur() OR (
        role_courant() = 'collaborateur'
    AND NOT tous
    AND cardinality(ds) > 0
    AND NOT EXISTS (SELECT 1 FROM unnest(ds) AS x(d) WHERE NOT modifie_dossier(x.d))
  )
$$;

ALTER TABLE donnees_communes   ENABLE ROW LEVEL SECURITY;
ALTER TABLE donnees_residences ENABLE ROW LEVEL SECURITY;
ALTER TABLE comptes_simules    ENABLE ROW LEVEL SECURITY;
ALTER TABLE ajustements        ENABLE ROW LEVEL SECURITY;

-- Données publiées : lecture seule pour les personnes connectées.
DROP POLICY IF EXISTS donnees_communes_lecture ON donnees_communes;
CREATE POLICY donnees_communes_lecture ON donnees_communes FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS donnees_residences_lecture ON donnees_residences;
CREATE POLICY donnees_residences_lecture ON donnees_residences FOR SELECT TO authenticated
  USING (voit_residence(residence_id));

-- Comptes simulés : lus par tout profil actif ; créés par administrateur ou collaborateur ;
-- supprimés par l'administrateur ou par leur auteur.
DROP POLICY IF EXISTS comptes_simules_lecture ON comptes_simules;
CREATE POLICY comptes_simules_lecture ON comptes_simules FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS comptes_simules_creation ON comptes_simules;
CREATE POLICY comptes_simules_creation ON comptes_simules FOR INSERT TO authenticated
  WITH CHECK (coalesce(role_courant() IN ('administrateur', 'collaborateur'), false)
              AND cree_par = email_courant());
DROP POLICY IF EXISTS comptes_simules_suppression ON comptes_simules;
CREATE POLICY comptes_simules_suppression ON comptes_simules FOR DELETE TO authenticated
  USING (est_administrateur() OR (role_courant() = 'collaborateur' AND cree_par = email_courant()));

-- Ajustements.
DROP POLICY IF EXISTS ajustements_lecture ON ajustements;
CREATE POLICY ajustements_lecture ON ajustements FOR SELECT TO authenticated
  USING (voit_ajustement(portee_tous, dossiers));
DROP POLICY IF EXISTS ajustements_creation ON ajustements;
CREATE POLICY ajustements_creation ON ajustements FOR INSERT TO authenticated
  WITH CHECK (gere_ajustement(portee_tous, dossiers) AND cree_par = email_courant());
DROP POLICY IF EXISTS ajustements_modification ON ajustements;
CREATE POLICY ajustements_modification ON ajustements FOR UPDATE TO authenticated
  USING (gere_ajustement(portee_tous, dossiers)) WITH CHECK (gere_ajustement(portee_tous, dossiers));
DROP POLICY IF EXISTS ajustements_suppression ON ajustements;
CREATE POLICY ajustements_suppression ON ajustements FOR DELETE TO authenticated
  USING (gere_ajustement(portee_tous, dossiers));

-- Privilèges : personne non connectée, rien ; personne connectée, lecture des données publiées.
REVOKE ALL ON donnees_communes, donnees_residences, comptes_simules, ajustements FROM anon;
REVOKE ALL ON SEQUENCE ajustements_id_seq FROM anon;
REVOKE ALL ON donnees_communes, donnees_residences FROM authenticated;
GRANT SELECT ON donnees_communes, donnees_residences TO authenticated;
GRANT SELECT, INSERT, DELETE ON comptes_simules TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ajustements TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE ajustements_id_seq TO authenticated;

-- Rôle de service (Supabase : clé secrète, utilisée par GitHub Actions). Il contourne les règles
-- par ligne ; il lui faut seulement les privilèges sur les tables. Absent sur un autre serveur.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT USAGE ON SCHEMA public TO service_role;
    GRANT SELECT ON residences TO service_role;
    GRANT SELECT, INSERT, UPDATE, DELETE ON donnees_communes, donnees_residences TO service_role;
  END IF;
END
$$;

-- ===================== migrations/005_lissages.sql =====================
-- Migration 005 : lissage de postes, écriture par écriture (lot 14, décision 0008).
-- Une ligne = une écriture comptable lissée : son montant est retiré de son mois et réparti à parts égales
-- sur les mois de du à au (au plus l'exercice suivant). Le calcul est fait par la page (décision 0002) ;
-- la base ne stocke que le choix (quelle écriture, quelle période) et une copie du montant et de la date
-- de l'écriture, pour détecter une écriture modifiée ou supprimée à la publication suivante.
-- SQL standard PostgreSQL, rejouable.

CREATE TABLE IF NOT EXISTS lissages (
    id            bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dossier       text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    ecriture      text NOT NULL CHECK (length(ecriture) BETWEEN 1 AND 80),
    compte        text NOT NULL CHECK (compte ~ '^[67][0-9A-Z]*$'),
    montant       bigint NOT NULL,
    date_ecriture date NOT NULL,
    du            text NOT NULL CHECK (du ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    au            text NOT NULL CHECK (au ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    actif         boolean NOT NULL DEFAULT true,
    rev           integer NOT NULL DEFAULT 1 CHECK (rev >= 1),
    cree_par      text DEFAULT email_courant(),
    cree_le       timestamptz NOT NULL DEFAULT now(),
    modifie_par   text DEFAULT email_courant(),
    modifie_le    timestamptz NOT NULL DEFAULT now(),
    CHECK (du <= au),
    UNIQUE (dossier, ecriture)
);

-- Même trace que les ajustements : auteur conservé, dernier modificateur et date posés par la base.
DROP TRIGGER IF EXISTS lissages_trace ON lissages;
CREATE TRIGGER lissages_trace BEFORE UPDATE ON lissages
  FOR EACH ROW EXECUTE FUNCTION ajustements_trace();

ALTER TABLE lissages ENABLE ROW LEVEL SECURITY;

-- Lecture : résidence du parc. Écriture : administrateur, ou collaborateur sur une résidence de son parc.
DROP POLICY IF EXISTS lissages_lecture ON lissages;
CREATE POLICY lissages_lecture ON lissages FOR SELECT TO authenticated
  USING (voit_dossier(dossier));
DROP POLICY IF EXISTS lissages_creation ON lissages;
CREATE POLICY lissages_creation ON lissages FOR INSERT TO authenticated
  WITH CHECK (gere_ajustement(false, ARRAY[dossier]) AND cree_par = email_courant());
DROP POLICY IF EXISTS lissages_modification ON lissages;
CREATE POLICY lissages_modification ON lissages FOR UPDATE TO authenticated
  USING (gere_ajustement(false, ARRAY[dossier])) WITH CHECK (gere_ajustement(false, ARRAY[dossier]));
DROP POLICY IF EXISTS lissages_suppression ON lissages;
CREATE POLICY lissages_suppression ON lissages FOR DELETE TO authenticated
  USING (gere_ajustement(false, ARRAY[dossier]));

REVOKE ALL ON lissages FROM anon;
REVOKE ALL ON SEQUENCE lissages_id_seq FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON lissages TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE lissages_id_seq TO authenticated;

-- ===================== migrations/006_kpi_et_comptes_bancaires.sql =====================
-- Migration 006 : mesures d'exploitation importées et paramètres des comptes bancaires (lot 15, décision 0009).
-- SQL standard PostgreSQL, rejouable.
--
-- mesures_importees  : valeurs mensuelles par résidence (dossier), importées depuis le modèle Excel de la page
--                      Données externes. Elles remplacent, pour ce mois et cette mesure, la valeur publiée.
--                      Lecture selon le parc ; import par un administrateur seulement (un collaborateur
--                      n'importe pas, décision du lot 12).
-- comptes_bancaires  : libellé, rôle (principal, secondaire, autre) et solde minimum souhaité d'un compte de
--                      disponibilités, pour la vue du trésorier. Lecture selon le parc ; écriture administrateur.

CREATE TABLE IF NOT EXISTS mesures_importees (
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    mois        text NOT NULL CHECK (mois ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mesure      text NOT NULL CHECK (mesure ~ '^[A-Z0-9_]+$'),
    valeur      numeric NOT NULL CHECK (valeur >= 0),
    importe_par text DEFAULT email_courant(),
    importe_le  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (dossier, mois, mesure)
);

CREATE TABLE IF NOT EXISTS comptes_bancaires (
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    compte      text NOT NULL CHECK (compte ~ '^5[0-9A-Z]*$'),
    libelle     text NOT NULL DEFAULT '' CHECK (length(libelle) <= 80),
    role        text NOT NULL DEFAULT 'autre' CHECK (role IN ('principal', 'secondaire', 'autre')),
    solde_min   bigint CHECK (solde_min IS NULL OR solde_min >= 0),
    modifie_par text DEFAULT email_courant(),
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (dossier, compte)
);

-- Auteur et date posés par la base, à l'insertion comme à la modification.
CREATE OR REPLACE FUNCTION trace_import() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_TABLE_NAME = 'mesures_importees' THEN
    NEW.importe_par := email_courant(); NEW.importe_le := now();
  ELSE
    NEW.modifie_par := email_courant(); NEW.modifie_le := now();
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS mesures_importees_trace ON mesures_importees;
CREATE TRIGGER mesures_importees_trace BEFORE INSERT OR UPDATE ON mesures_importees
  FOR EACH ROW EXECUTE FUNCTION trace_import();
DROP TRIGGER IF EXISTS comptes_bancaires_trace ON comptes_bancaires;
CREATE TRIGGER comptes_bancaires_trace BEFORE INSERT OR UPDATE ON comptes_bancaires
  FOR EACH ROW EXECUTE FUNCTION trace_import();

ALTER TABLE mesures_importees ENABLE ROW LEVEL SECURITY;
ALTER TABLE comptes_bancaires ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS mesures_importees_lecture ON mesures_importees;
CREATE POLICY mesures_importees_lecture ON mesures_importees FOR SELECT TO authenticated
  USING (voit_dossier(dossier));
DROP POLICY IF EXISTS mesures_importees_admin ON mesures_importees;
CREATE POLICY mesures_importees_admin ON mesures_importees FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

DROP POLICY IF EXISTS comptes_bancaires_lecture ON comptes_bancaires;
CREATE POLICY comptes_bancaires_lecture ON comptes_bancaires FOR SELECT TO authenticated
  USING (voit_dossier(dossier));
DROP POLICY IF EXISTS comptes_bancaires_admin ON comptes_bancaires;
CREATE POLICY comptes_bancaires_admin ON comptes_bancaires FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

REVOKE ALL ON mesures_importees, comptes_bancaires FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON mesures_importees, comptes_bancaires TO authenticated;

-- ===================== migrations/007_synchronisation_pennylane.sql =====================
-- Migration 007 : paramètres d'import et synchronisations Pennylane lancées depuis la page (lot 18b,
-- décision 0012). SQL standard PostgreSQL, rejouable.
--
-- parametres_import : par résidence (dossier) : période d'import (mois de début et de fin) et masquage des
--                     écritures en brouillard. Lecture selon le parc ; écriture administrateur. La fonction
--                     serveur « lancer-synchro » les enregistre à chaque demande de synchronisation.
-- synchronisations  : journal des demandes (qui, quand, quelles résidences, période, statut, résultat sans
--                     montant). Lecture administrateur. Aucune écriture depuis la page : seules la fonction
--                     serveur et GitHub Actions écrivent, avec la clé secrète (hors règles de lignes).

CREATE TABLE IF NOT EXISTS parametres_import (
    dossier            text PRIMARY KEY CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    mois_debut         text CHECK (mois_debut ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mois_fin           text CHECK (mois_fin ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    masquer_brouillard boolean NOT NULL DEFAULT true,
    modifie_par        text,
    modifie_le         timestamptz NOT NULL DEFAULT now(),
    CHECK (mois_debut IS NULL OR mois_fin IS NULL OR mois_debut <= mois_fin)
);

CREATE TABLE IF NOT EXISTS synchronisations (
    id                 bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    demandee_par       text,
    demandee_le        timestamptz NOT NULL DEFAULT now(),
    perimetre          text NOT NULL DEFAULT '' CHECK (length(perimetre) <= 120),
    dossiers           text[] NOT NULL CHECK (cardinality(dossiers) BETWEEN 1 AND 500),
    mois_debut         text CHECK (mois_debut ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mois_fin           text CHECK (mois_fin ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    masquer_brouillard boolean NOT NULL DEFAULT true,
    statut             text NOT NULL DEFAULT 'demandée'
                       CHECK (statut IN ('demandée', 'en cours', 'terminée', 'échec')),
    debut              timestamptz,
    fin                timestamptz,
    resultat           jsonb NOT NULL DEFAULT '{}'::jsonb,
    message            text CHECK (message IS NULL OR length(message) <= 500),
    execution          text
);

-- Auteur posé par la base quand une personne connectée écrit ; conservé quand la fonction serveur écrit
-- avec la clé secrète (pas d'adresse dans le jeton) et renseigne l'auteur elle-même.
CREATE OR REPLACE FUNCTION trace_parametres_import() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS parametres_import_trace ON parametres_import;
CREATE TRIGGER parametres_import_trace BEFORE INSERT OR UPDATE ON parametres_import
  FOR EACH ROW EXECUTE FUNCTION trace_parametres_import();

ALTER TABLE parametres_import ENABLE ROW LEVEL SECURITY;
ALTER TABLE synchronisations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS parametres_import_lecture ON parametres_import;
CREATE POLICY parametres_import_lecture ON parametres_import FOR SELECT TO authenticated
  USING (voit_dossier(dossier));
DROP POLICY IF EXISTS parametres_import_admin ON parametres_import;
CREATE POLICY parametres_import_admin ON parametres_import FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

DROP POLICY IF EXISTS synchronisations_lecture ON synchronisations;
CREATE POLICY synchronisations_lecture ON synchronisations FOR SELECT TO authenticated
  USING (est_administrateur());

REVOKE ALL ON parametres_import, synchronisations FROM anon;
REVOKE ALL ON synchronisations FROM authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON parametres_import TO authenticated;
GRANT SELECT ON synchronisations TO authenticated;

-- ===================== migrations/008_lettrages_pennylane.sql =====================
-- Migration 008 : mémoire du lettrage Pennylane (lot 18c, vitesse de la synchronisation).
-- SQL standard PostgreSQL, rejouable.
--
-- lettrages_pennylane : pour chaque ligne d'écriture de tiers (comptes 40 et 41) d'un dossier, le groupe de
--                       lettrage relevé dans Pennylane, la date de dernière modification de la ligne (maj) et la
--                       date du relevé. La synchronisation ne redemande un groupe que si la ligne a changé ou si
--                       le relevé a plus de 7 jours. Aucun montant, aucun libellé.
--                       Table technique : aucun accès depuis la page (ni lecture ni écriture) ; seul GitHub
--                       Actions y accède, avec la clé secrète.

CREATE TABLE IF NOT EXISTS lettrages_pennylane (
    dossier   text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    ligne_id  bigint NOT NULL,
    maj       text NOT NULL DEFAULT '',
    groupe    text NOT NULL DEFAULT '' CHECK (groupe = '' OR groupe ~ '^[A-Z0-9_-]+$'),
    lu_le     timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (dossier, ligne_id)
);

-- Date du relevé posée par la base, à l'insertion comme à la mise à jour.
CREATE OR REPLACE FUNCTION trace_lettrage() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.lu_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS lettrages_pennylane_trace ON lettrages_pennylane;
CREATE TRIGGER lettrages_pennylane_trace BEFORE INSERT OR UPDATE ON lettrages_pennylane
  FOR EACH ROW EXECUTE FUNCTION trace_lettrage();

ALTER TABLE lettrages_pennylane ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON lettrages_pennylane FROM anon, authenticated;

-- ===================== migrations/009_ecritures_pennylane.sql =====================
-- Migration 009 : écritures Pennylane conservées entre deux synchronisations (lot 18d, lecture par
-- modifications). SQL standard PostgreSQL, rejouable. Tables pennylane_lignes et pennylane_ecritures
-- remplacées par pennylane_magasin (migration 010).
--
-- pennylane_lignes    : lignes d'écritures d'un dossier, réduites aux champs utiles (date, compte, journal,
--                       écriture, libellé, débit, crédit, lettrage, date de modification).
-- pennylane_ecritures : écritures d'un dossier (pièce, statut, journal, date).
-- pennylane_etat      : par dossier, dates de la dernière lecture et de la dernière relecture complète,
--                       période couverte, taille de page acceptée par Pennylane.
-- Même contenu que le détail des écritures déjà publié pour les renvois au clic (lot 14). Tables techniques :
-- aucun accès depuis la page (ni lecture ni écriture) ; seul GitHub Actions y accède, avec la clé secrète.

CREATE TABLE IF NOT EXISTS pennylane_lignes (
    dossier  text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    id       bigint NOT NULL,
    contenu  jsonb NOT NULL,
    PRIMARY KEY (dossier, id)
);

CREATE TABLE IF NOT EXISTS pennylane_ecritures (
    dossier  text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    id       bigint NOT NULL,
    contenu  jsonb NOT NULL,
    PRIMARY KEY (dossier, id)
);

CREATE TABLE IF NOT EXISTS pennylane_etat (
    dossier            text PRIMARY KEY CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    derniere_lecture   timestamptz NOT NULL,
    derniere_complete  timestamptz NOT NULL,
    borne_debut        date,
    borne_fin          date,
    taille_page        integer CHECK (taille_page IS NULL OR taille_page BETWEEN 1 AND 1000)
);

ALTER TABLE pennylane_lignes ENABLE ROW LEVEL SECURITY;
ALTER TABLE pennylane_ecritures ENABLE ROW LEVEL SECURITY;
ALTER TABLE pennylane_etat ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON pennylane_lignes, pennylane_ecritures, pennylane_etat FROM anon, authenticated;

-- ===================== migrations/010_magasin_compresse.sql =====================
-- Migration 010 : écritures Pennylane conservées compressées (lot 18d, vitesse). SQL standard, rejouable.
--
-- Mesuré le 25 novembre 2026 sur le dossier de test : 35 863 lignes, une ligne de table par écriture,
-- 26 à 57 s pour relire, 32 à 55 s pour écrire. Les écritures sont désormais conservées en quelques morceaux
-- compressés (environ 1 Mo pour 36 000 lignes) : une ou deux requêtes.
-- pennylane_magasin : morceaux numérotés à partir de 0 ; pennylane_etat.morceaux en donne le nombre attendu
-- (des morceaux manquants provoquent une relecture complète). Aucun accès depuis la page.

CREATE TABLE IF NOT EXISTS pennylane_magasin (
    dossier  text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    morceau  integer NOT NULL CHECK (morceau >= 0),
    donnees  text NOT NULL,
    PRIMARY KEY (dossier, morceau)
);
ALTER TABLE pennylane_etat ADD COLUMN IF NOT EXISTS morceaux integer;
ALTER TABLE pennylane_magasin ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON pennylane_magasin FROM anon, authenticated;

-- Tables d'une ligne par écriture (migration 009), remplacées par pennylane_magasin. L'état est effacé :
-- la synchronisation suivante fait une lecture complète et remplit pennylane_magasin.
DROP TABLE IF EXISTS pennylane_lignes, pennylane_ecritures;
DELETE FROM pennylane_etat;

-- ===================== migrations/011_kpi_consolide_et_connexions.sql =====================
-- Migration 011 : import du consolidé KPI et connexions Pennylane par résidence (lot 19, décision 0013).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 010 sans remise à zéro.
--
-- residences.code_mews  : code de la résidence dans Mews (préfixe du nom Mews, ex. « ABA »), qui rattache les
--                         lignes du consolidé KPI à la résidence. Modifiable par un administrateur seulement.
-- mesures_importees     : les montants (mesures CA_...) peuvent être négatifs (avoirs) ; les quantités restent
--                         positives ou nulles.
-- kpi_mois              : statut d'un mois importé (Complet, Estimé, Anomalie, Ancien fichier), source et détail,
--                         repris du consolidé. Lecture selon le parc ; écriture administrateur.
-- depots_kpi            : historique des dépôts du consolidé (fichier, périmètre, nombres, auteur). Lecture et
--                         ajout administrateur ; jamais modifié.
-- cle_jetons            : clé PUBLIQUE de chiffrement des jetons Pennylane (une seule ligne). La clé privée n'existe
--                         que dans le secret GitHub PENNYLANE_CLE_PRIVEE. Lecture et écriture administrateur.
-- connexions_pennylane  : un jeton par dossier, CHIFFRÉ dans le navigateur avec la clé publique. La colonne
--                         jeton_chiffre ne peut jamais être relue par une personne connectée (droits par colonne) :
--                         seul GitHub Actions la lit, avec la clé secrète, et seul lui la déchiffre. L'état du test
--                         (société Pennylane, droits, résultat) n'est écrit que par GitHub Actions.

-- ------------------------------------------------------------------ résidences : code Mews
ALTER TABLE residences ADD COLUMN IF NOT EXISTS code_mews text;
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'residences_code_mews_format') THEN
    ALTER TABLE residences ADD CONSTRAINT residences_code_mews_format
      CHECK (code_mews IS NULL OR code_mews ~ '^[A-Z0-9_-]{1,40}$');
  END IF;
END
$$;
CREATE UNIQUE INDEX IF NOT EXISTS residences_code_mews_unique ON residences (code_mews) WHERE code_mews IS NOT NULL;

-- Un collaborateur peut modifier les résidences de son parc (lot 12), mais le rattachement Mews relève de l'import
-- (administrateurs).
CREATE OR REPLACE FUNCTION garde_code_mews() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon')
     AND NEW.code_mews IS DISTINCT FROM (CASE WHEN TG_OP = 'UPDATE' THEN OLD.code_mews ELSE NULL END)
     AND NOT est_administrateur() THEN
    RAISE EXCEPTION 'code Mews modifiable par un administrateur seulement' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS residences_code_mews ON residences;
CREATE TRIGGER residences_code_mews BEFORE INSERT OR UPDATE ON residences
  FOR EACH ROW EXECUTE FUNCTION garde_code_mews();

-- ------------------------------------------------------------------ mesures importées : montants signés
DO $$
DECLARE c text;
BEGIN
  FOR c IN SELECT conname FROM pg_constraint
           WHERE conrelid = 'mesures_importees'::regclass AND contype = 'c'
             AND pg_get_constraintdef(oid) LIKE '%valeur >= %' AND conname <> 'mesures_importees_valeur_signe'
  LOOP
    EXECUTE format('ALTER TABLE mesures_importees DROP CONSTRAINT %I', c);
  END LOOP;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'mesures_importees_valeur_signe') THEN
    ALTER TABLE mesures_importees ADD CONSTRAINT mesures_importees_valeur_signe
      CHECK (valeur >= 0 OR mesure LIKE 'CA\_%');
  END IF;
END
$$;

-- ------------------------------------------------------------------ statut des mois importés
CREATE TABLE IF NOT EXISTS kpi_mois (
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    mois        text NOT NULL CHECK (mois ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    source      text NOT NULL DEFAULT '' CHECK (length(source) <= 60),
    statut      text NOT NULL DEFAULT '' CHECK (length(statut) <= 40),
    detail      text NOT NULL DEFAULT '' CHECK (length(detail) <= 500),
    fichier     text NOT NULL DEFAULT '' CHECK (length(fichier) <= 200),
    importe_par text DEFAULT email_courant(),
    importe_le  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (dossier, mois)
);

CREATE TABLE IF NOT EXISTS depots_kpi (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    fichier     text NOT NULL CHECK (length(fichier) <= 200),
    perimetre   text NOT NULL DEFAULT '' CHECK (length(perimetre) <= 120),
    residences  integer NOT NULL DEFAULT 0 CHECK (residences >= 0),
    mois        integer NOT NULL DEFAULT 0 CHECK (mois >= 0),
    nouvelles   integer NOT NULL DEFAULT 0 CHECK (nouvelles >= 0),
    modifiees   integer NOT NULL DEFAULT 0 CHECK (modifiees >= 0),
    ecartees    integer NOT NULL DEFAULT 0 CHECK (ecartees >= 0),
    depose_par  text DEFAULT email_courant(),
    depose_le   timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION trace_kpi() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_TABLE_NAME = 'kpi_mois' THEN
    NEW.importe_par := coalesce(email_courant(), NEW.importe_par); NEW.importe_le := now();
  ELSE
    NEW.depose_par := coalesce(email_courant(), NEW.depose_par); NEW.depose_le := now();
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS kpi_mois_trace ON kpi_mois;
CREATE TRIGGER kpi_mois_trace BEFORE INSERT OR UPDATE ON kpi_mois FOR EACH ROW EXECUTE FUNCTION trace_kpi();
DROP TRIGGER IF EXISTS depots_kpi_trace ON depots_kpi;
CREATE TRIGGER depots_kpi_trace BEFORE INSERT ON depots_kpi FOR EACH ROW EXECUTE FUNCTION trace_kpi();

ALTER TABLE kpi_mois ENABLE ROW LEVEL SECURITY;
ALTER TABLE depots_kpi ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS kpi_mois_lecture ON kpi_mois;
CREATE POLICY kpi_mois_lecture ON kpi_mois FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS kpi_mois_admin ON kpi_mois;
CREATE POLICY kpi_mois_admin ON kpi_mois FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));
DROP POLICY IF EXISTS depots_kpi_lecture ON depots_kpi;
CREATE POLICY depots_kpi_lecture ON depots_kpi FOR SELECT TO authenticated USING (est_administrateur());
DROP POLICY IF EXISTS depots_kpi_ajout ON depots_kpi;
CREATE POLICY depots_kpi_ajout ON depots_kpi FOR INSERT TO authenticated WITH CHECK (est_administrateur());

REVOKE ALL ON kpi_mois, depots_kpi FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON kpi_mois TO authenticated;
REVOKE UPDATE, DELETE ON depots_kpi FROM authenticated;
GRANT SELECT, INSERT ON depots_kpi TO authenticated;
GRANT USAGE ON SEQUENCE depots_kpi_id_seq TO authenticated;

-- ------------------------------------------------------------------ clé publique de chiffrement des jetons
CREATE TABLE IF NOT EXISTS cle_jetons (
    id           integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    cle_publique text NOT NULL CHECK (length(cle_publique) BETWEEN 100 AND 2000),
    empreinte    text NOT NULL CHECK (empreinte ~ '^[0-9a-f]{64}$'),
    creee_par    text DEFAULT email_courant(),
    creee_le     timestamptz NOT NULL DEFAULT now()
);
CREATE OR REPLACE FUNCTION trace_cle_jetons() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.creee_par := coalesce(email_courant(), NEW.creee_par); NEW.creee_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS cle_jetons_trace ON cle_jetons;
CREATE TRIGGER cle_jetons_trace BEFORE INSERT OR UPDATE ON cle_jetons FOR EACH ROW EXECUTE FUNCTION trace_cle_jetons();
ALTER TABLE cle_jetons ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS cle_jetons_admin ON cle_jetons;
CREATE POLICY cle_jetons_admin ON cle_jetons FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());
REVOKE ALL ON cle_jetons FROM anon;
GRANT SELECT, INSERT, UPDATE ON cle_jetons TO authenticated;

-- ------------------------------------------------------------------ connexions Pennylane (jetons chiffrés)
CREATE TABLE IF NOT EXISTS connexions_pennylane (
    dossier        text PRIMARY KEY CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    jeton_chiffre  text CHECK (jeton_chiffre IS NULL OR length(jeton_chiffre) BETWEEN 100 AND 4000),
    empreinte_cle  text CHECK (empreinte_cle IS NULL OR empreinte_cle ~ '^[0-9a-f]{64}$'),
    fin_jeton      text CHECK (fin_jeton IS NULL OR fin_jeton ~ '^[A-Za-z0-9_-]{4}$'),
    duree          text NOT NULL DEFAULT '12' CHECK (duree IN ('1', '6', '12', 'illimite')),
    expire_le      date,
    etat           text NOT NULL DEFAULT 'a_tester'
                   CHECK (etat IN ('a_tester', 'connectee', 'refusee', 'a_renouveler', 'erreur')),
    motif          text CHECK (motif IS NULL OR length(motif) <= 300),
    societe_nom    text CHECK (societe_nom IS NULL OR length(societe_nom) <= 200),
    societe_id     text CHECK (societe_id IS NULL OR length(societe_id) <= 40),
    societe_attendue text CHECK (societe_attendue IS NULL OR length(societe_attendue) <= 40),
    droits         text[] NOT NULL DEFAULT '{}',
    teste_le       timestamptz,
    enregistre_par text,
    enregistre_le  timestamptz NOT NULL DEFAULT now()
);
-- Une même société Pennylane ne peut être rattachée qu'à une seule résidence (jeton collé au mauvais endroit).
CREATE UNIQUE INDEX IF NOT EXISTS connexions_pennylane_societe ON connexions_pennylane (societe_attendue)
  WHERE societe_attendue IS NOT NULL;

-- Une personne connectée qui enregistre un jeton : auteur, date et échéance posés par la base, état remis
-- « à tester ». Les colonnes de résultat ne sont écrites que par GitHub Actions (clé secrète, hors de ce cas).
CREATE OR REPLACE FUNCTION trace_connexion_pennylane() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.enregistre_par := email_courant();
    NEW.enregistre_le := now();
    NEW.expire_le := CASE NEW.duree WHEN 'illimite' THEN NULL
                     ELSE ((now() AT TIME ZONE 'Europe/Paris')::date + make_interval(months => NEW.duree::int))::date END;
    NEW.etat := 'a_tester'; NEW.motif := NULL; NEW.teste_le := NULL;
    NEW.societe_nom := NULL; NEW.societe_id := NULL; NEW.droits := '{}';
    IF TG_OP = 'UPDATE' THEN NEW.societe_attendue := OLD.societe_attendue; ELSE NEW.societe_attendue := NULL; END IF;
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS connexions_pennylane_trace ON connexions_pennylane;
CREATE TRIGGER connexions_pennylane_trace BEFORE INSERT OR UPDATE ON connexions_pennylane
  FOR EACH ROW EXECUTE FUNCTION trace_connexion_pennylane();

ALTER TABLE connexions_pennylane ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS connexions_pennylane_admin ON connexions_pennylane;
CREATE POLICY connexions_pennylane_admin ON connexions_pennylane FOR ALL TO authenticated
  USING (est_administrateur() AND voit_dossier(dossier)) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

REVOKE ALL ON connexions_pennylane FROM anon, authenticated;
-- Droits par colonne : jamais de lecture du jeton chiffré, jamais d'écriture des résultats du test.
GRANT SELECT (dossier, empreinte_cle, fin_jeton, duree, expire_le, etat, motif, societe_nom, societe_id,
              societe_attendue, droits, teste_le, enregistre_par, enregistre_le) ON connexions_pennylane TO authenticated;
GRANT INSERT (dossier, jeton_chiffre, empreinte_cle, fin_jeton, duree) ON connexions_pennylane TO authenticated;
GRANT UPDATE (dossier, jeton_chiffre, empreinte_cle, fin_jeton, duree) ON connexions_pennylane TO authenticated;
GRANT DELETE ON connexions_pennylane TO authenticated;

-- ------------------------------------------------------------------ synchronisations : type de demande
ALTER TABLE synchronisations ADD COLUMN IF NOT EXISTS type text NOT NULL DEFAULT 'synchro';
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'synchronisations_type') THEN
    ALTER TABLE synchronisations ADD CONSTRAINT synchronisations_type CHECK (type IN ('synchro', 'test'));
  END IF;
END
$$;

-- ===================== migrations/012_suivi_kpi_parametrable.sql =====================
-- Migration 012 : suivi KPI paramétrable (lot 20, décision 0014). SQL standard PostgreSQL, rejouable.
-- S'ajoute aux migrations 001 à 011 sans remise à zéro.
--
-- kpi_modeles       : modèles de suivi (Tourisme, Seniors, Étudiants…). Lecture : toute personne connectée ;
--                     écriture : administrateur.
-- kpi_catalogue     : données (saisies ou importées chaque mois) et indicateurs (calculés, jamais importés :
--                     facteur x somme(numérateur) / somme(dénominateur)). Le code est stable : il ne change jamais.
--                     La base refuse un indicateur qui utilise une donnée inconnue, un modèle inconnu, la
--                     désactivation d'une donnée utilisée par un indicateur actif, et la suppression d'une donnée
--                     qui a des valeurs importées (on la désactive). Lecture : connectés ; écriture : administrateur.
-- kpi_journal       : chaque création, modification ou suppression du catalogue (avant / après, auteur, date),
--                     écrit par la base seule. Lecture : administrateur.
-- residence_modele  : modèle de suivi de chaque résidence (dossier). Lecture selon le parc ; écriture admin.
-- mesures_importees : une valeur négative n'est acceptée que pour une donnée « signée » du catalogue (montants).

CREATE TABLE IF NOT EXISTS kpi_modeles (
    id      text PRIMARY KEY CHECK (id ~ '^[A-Z0-9_]{2,30}$'),
    libelle text NOT NULL CHECK (length(libelle) BETWEEN 1 AND 60),
    ordre   integer NOT NULL DEFAULT 0,
    actif   boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS kpi_catalogue (
    code              text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_]{2,40}$'),
    type              text NOT NULL CHECK (type IN ('donnee', 'indicateur')),
    libelle           text NOT NULL CHECK (length(libelle) BETWEEN 1 AND 120),
    rubrique          text NOT NULL DEFAULT 'Autres' CHECK (length(rubrique) BETWEEN 1 AND 60),
    ordre             integer NOT NULL DEFAULT 0,
    unite             text NOT NULL DEFAULT 'nombre' CHECK (unite IN ('nombre', 'euro', 'pourcent', 'jours', 'ratio')),
    actif             boolean NOT NULL DEFAULT true,
    modeles           text[] NOT NULL DEFAULT '{}',
    colonne_consolide text CHECK (colonne_consolide IS NULL OR length(colonne_consolide) BETWEEN 1 AND 120),
    signe             text NOT NULL DEFAULT 'positif' CHECK (signe IN ('positif', 'signe')),
    numerateur        text[] NOT NULL DEFAULT '{}',
    denominateur      text[] NOT NULL DEFAULT '{}',
    facteur           numeric NOT NULL DEFAULT 1 CHECK (facteur <> 0),
    sens              text CHECK (sens IS NULL OR sens IN ('haut', 'bas')),
    seuil             numeric,
    description       text NOT NULL DEFAULT '' CHECK (length(description) <= 500),
    version           integer NOT NULL DEFAULT 1,
    modifie_par       text,
    modifie_le        timestamptz NOT NULL DEFAULT now(),
    CHECK (type = 'indicateur' OR (cardinality(numerateur) = 0 AND cardinality(denominateur) = 0)),
    CHECK (type = 'donnee' OR cardinality(numerateur) >= 1)
);

CREATE TABLE IF NOT EXISTS kpi_journal (
    id     bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    code   text NOT NULL,
    action text NOT NULL CHECK (action IN ('création', 'modification', 'suppression')),
    avant  jsonb,
    apres  jsonb,
    par    text,
    le     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS residence_modele (
    dossier     text PRIMARY KEY CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    modele      text NOT NULL REFERENCES kpi_modeles(id) ON UPDATE CASCADE,
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

-- Contrôles du catalogue (la base reste seule juge, quelle que soit la page).
CREATE OR REPLACE FUNCTION controle_kpi_catalogue() RETURNS trigger
LANGUAGE plpgsql AS $$
DECLARE x text; utilise text;
BEGIN
  IF TG_OP = 'DELETE' THEN
    SELECT string_agg(code, ', ') INTO utilise FROM kpi_catalogue
      WHERE type = 'indicateur' AND (OLD.code = ANY(numerateur) OR OLD.code = ANY(denominateur));
    IF utilise IS NOT NULL THEN
      RAISE EXCEPTION 'donnée % utilisée par : % (retirez-la d''abord des formules)', OLD.code, utilise USING ERRCODE = '23503';
    END IF;
    IF EXISTS (SELECT 1 FROM mesures_importees WHERE mesure = OLD.code) THEN
      RAISE EXCEPTION 'donnée % : des valeurs sont déjà importées ; désactivez-la au lieu de la supprimer', OLD.code USING ERRCODE = '23503';
    END IF;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND (NEW.code <> OLD.code OR NEW.type <> OLD.type) THEN
    RAISE EXCEPTION 'le code et le type d''un élément du catalogue ne changent jamais (créez-en un nouveau)' USING ERRCODE = '23514';
  END IF;
  FOREACH x IN ARRAY NEW.modeles LOOP
    IF NOT EXISTS (SELECT 1 FROM kpi_modeles WHERE id = x) THEN
      RAISE EXCEPTION 'modèle de suivi inconnu : %', x USING ERRCODE = '23503';
    END IF;
  END LOOP;
  IF NEW.type = 'indicateur' THEN
    FOREACH x IN ARRAY NEW.numerateur || NEW.denominateur LOOP
      IF NOT EXISTS (SELECT 1 FROM kpi_catalogue WHERE code = x AND type = 'donnee') THEN
        RAISE EXCEPTION 'formule de % : % n''est pas une donnée du catalogue', NEW.code, x USING ERRCODE = '23503';
      END IF;
    END LOOP;
  ELSIF TG_OP = 'UPDATE' AND OLD.actif AND NOT NEW.actif THEN
    SELECT string_agg(code, ', ') INTO utilise FROM kpi_catalogue
      WHERE type = 'indicateur' AND actif AND (NEW.code = ANY(numerateur) OR NEW.code = ANY(denominateur));
    IF utilise IS NOT NULL THEN
      RAISE EXCEPTION 'donnée % utilisée par des indicateurs actifs : %', NEW.code, utilise USING ERRCODE = '23514';
    END IF;
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  IF TG_OP = 'UPDATE' THEN NEW.version := OLD.version + 1; END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS kpi_catalogue_controle ON kpi_catalogue;
CREATE TRIGGER kpi_catalogue_controle BEFORE INSERT OR UPDATE OR DELETE ON kpi_catalogue
  FOR EACH ROW EXECUTE FUNCTION controle_kpi_catalogue();

-- Journal écrit par la base seule (personne ne peut y écrire directement).
CREATE OR REPLACE FUNCTION journal_kpi_catalogue() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO kpi_journal (code, action, avant, apres, par)
  VALUES (coalesce(NEW.code, OLD.code),
          CASE TG_OP WHEN 'INSERT' THEN 'création' WHEN 'UPDATE' THEN 'modification' ELSE 'suppression' END,
          CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
          CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END,
          email_courant());
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS kpi_catalogue_journal ON kpi_catalogue;
CREATE TRIGGER kpi_catalogue_journal AFTER INSERT OR UPDATE OR DELETE ON kpi_catalogue
  FOR EACH ROW EXECUTE FUNCTION journal_kpi_catalogue();

CREATE OR REPLACE FUNCTION trace_residence_modele() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par); NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS residence_modele_trace ON residence_modele;
CREATE TRIGGER residence_modele_trace BEFORE INSERT OR UPDATE ON residence_modele
  FOR EACH ROW EXECUTE FUNCTION trace_residence_modele();

-- Valeurs importées : négatives seulement pour une donnée signée (remplace la règle « CA_... » du lot 19).
CREATE OR REPLACE FUNCTION controle_signe_mesure() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.valeur < 0 AND NOT EXISTS (SELECT 1 FROM kpi_catalogue WHERE code = NEW.mesure AND signe = 'signe')
     AND NEW.mesure NOT LIKE 'CA\_%' THEN
    RAISE EXCEPTION 'valeur négative refusée pour % (donnée non signée)', NEW.mesure USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END
$$;
ALTER TABLE mesures_importees DROP CONSTRAINT IF EXISTS mesures_importees_valeur_signe;
DROP TRIGGER IF EXISTS mesures_importees_signe ON mesures_importees;
CREATE TRIGGER mesures_importees_signe BEFORE INSERT OR UPDATE ON mesures_importees
  FOR EACH ROW EXECUTE FUNCTION controle_signe_mesure();

ALTER TABLE kpi_modeles ENABLE ROW LEVEL SECURITY;
ALTER TABLE kpi_catalogue ENABLE ROW LEVEL SECURITY;
ALTER TABLE kpi_journal ENABLE ROW LEVEL SECURITY;
ALTER TABLE residence_modele ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS kpi_modeles_lecture ON kpi_modeles;
CREATE POLICY kpi_modeles_lecture ON kpi_modeles FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS kpi_modeles_admin ON kpi_modeles;
CREATE POLICY kpi_modeles_admin ON kpi_modeles FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS kpi_catalogue_lecture ON kpi_catalogue;
CREATE POLICY kpi_catalogue_lecture ON kpi_catalogue FOR SELECT TO authenticated USING (true);
DROP POLICY IF EXISTS kpi_catalogue_admin ON kpi_catalogue;
CREATE POLICY kpi_catalogue_admin ON kpi_catalogue FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS kpi_journal_lecture ON kpi_journal;
CREATE POLICY kpi_journal_lecture ON kpi_journal FOR SELECT TO authenticated USING (est_administrateur());
DROP POLICY IF EXISTS residence_modele_lecture ON residence_modele;
CREATE POLICY residence_modele_lecture ON residence_modele FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS residence_modele_admin ON residence_modele;
CREATE POLICY residence_modele_admin ON residence_modele FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

REVOKE ALL ON kpi_modeles, kpi_catalogue, kpi_journal, residence_modele FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON kpi_modeles, kpi_catalogue, residence_modele TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON kpi_journal FROM authenticated;
GRANT SELECT ON kpi_journal TO authenticated;

-- Catalogue de départ (repris du consolidé KPI, lot 19) : ajouté une seule fois, jamais écrasé.
-- >>> amorce générée par interface/catalogue_kpi.py (ne pas modifier à la main)
INSERT INTO kpi_modeles (id, libelle, ordre) VALUES
  ('TOURISME', 'Tourisme (RT)', 1),
  ('SENIORS', 'Seniors', 2),
  ('ETUDIANTS', 'Étudiants', 3)
ON CONFLICT (id) DO NOTHING;
INSERT INTO kpi_catalogue (code, type, libelle, rubrique, ordre, unite, actif, modeles, colonne_consolide, signe, numerateur, denominateur, facteur, sens, seuil) VALUES
  ('LN_VENDUES', 'donnee', 'Nuitées totales', 'Hébergement', 100, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Nuitées totales', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LN_DISPONIBLES', 'donnee', 'Capacité totale (lots × jours)', 'Hébergement', 110, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Capacité totale', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LOTS_HOT', 'donnee', 'Lots hôteliers', 'Hébergement', 120, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Lots hôtelier', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LN_VENDUES_HOT', 'donnee', 'Chambres vendues hôtelières', 'Hébergement', 130, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Chambres vendues hôtelières', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LN_DISPO_HOT', 'donnee', 'Capacité hôtelière (lots × jours)', 'Hébergement', 140, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Capacité hôtelière (lots × jours)', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('NB_SEJOURS', 'donnee', 'Nombre de réservations', 'Hébergement', 150, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Nb de réservations', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('NUITEES_CLIENTS', 'donnee', 'Clients présents', 'Hébergement', 160, 'nombre', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'Clients présents', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LOTS_SEN', 'donnee', 'Lots seniors', 'Seniors', 170, 'nombre', true, ARRAY['SENIORS']::text[], 'Lots seniors', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LOTS_SEN_OCC', 'donnee', 'Lots seniors occupés', 'Seniors', 180, 'nombre', true, ARRAY['SENIORS']::text[], 'Lots seniors occupés', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('NUITEES_SEN', 'donnee', 'Nuitées seniors', 'Seniors', 190, 'nombre', true, ARRAY['SENIORS']::text[], 'Nuitées seniors', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('LN_DISPO_SEN', 'donnee', 'Capacité seniors', 'Seniors', 200, 'nombre', true, ARRAY['SENIORS']::text[], 'Capacité seniors', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_HEB_SEN', 'donnee', 'CA hébergement seniors HT', 'Seniors', 210, 'euro', true, ARRAY['SENIORS']::text[], 'CA hébergement seniors HT', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_SAP', 'donnee', 'CA SAP HT', 'Seniors', 220, 'euro', true, ARRAY['SENIORS']::text[], 'CA SAP', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_RESTO_SEN', 'donnee', 'CA restauration seniors HT', 'Seniors', 230, 'euro', true, ARRAY['SENIORS']::text[], 'CA Restauration seniors', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('COUVERTS_PDJ', 'donnee', 'Petits-déjeuners servis', 'Restauration', 240, 'nombre', true, ARRAY['TOURISME', 'SENIORS']::text[], 'Nb PDJ', 'positif', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_PDJ', 'donnee', 'CA petit-déjeuner HT', 'Restauration', 250, 'euro', true, ARRAY['TOURISME', 'SENIORS']::text[], 'CA HT PDJ', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_RESTO', 'donnee', 'CA restaurant HT', 'Restauration', 260, 'euro', true, ARRAY['TOURISME', 'SENIORS']::text[], 'CA HT RESTO', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_TOTAL', 'donnee', 'CA total résidence HT', 'Chiffre d''affaires', 270, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'CA total résidence HT', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_HOTELIER', 'donnee', 'CA total hôtelier HT', 'Chiffre d''affaires', 280, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'CA total hôtelier HT', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_HEB_HOT', 'donnee', 'CA hébergement hôtelier HT', 'Chiffre d''affaires', 290, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'CA hébergement hôtelier HT', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('CA_MEWS_SPA', 'donnee', 'CA spa HT', 'Chiffre d''affaires', 300, 'euro', true, ARRAY['TOURISME']::text[], 'CA HT SPA', 'signe', '{}'::text[], '{}'::text[], 1, NULL, NULL),
  ('TO_RES', 'indicateur', 'Taux d''occupation de la résidence', 'Hébergement', 10, 'pourcent', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'TO résidence', 'positif', ARRAY['LN_VENDUES']::text[], ARRAY['LN_DISPONIBLES']::text[], 1, 'haut', NULL),
  ('TO_HOT', 'indicateur', 'Taux d''occupation hôtelier', 'Hébergement', 20, 'pourcent', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'TO hôtelier', 'positif', ARRAY['LN_VENDUES_HOT']::text[], ARRAY['LN_DISPO_HOT']::text[], 1, 'haut', NULL),
  ('PM', 'indicateur', 'Prix moyen chambre', 'Hébergement', 30, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'PM', 'positif', ARRAY['CA_MEWS_HEB_HOT']::text[], ARRAY['LN_VENDUES_HOT']::text[], 1, 'haut', NULL),
  ('REVPAR', 'indicateur', 'RevPar', 'Hébergement', 40, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'RevPar', 'positif', ARRAY['CA_MEWS_HEB_HOT']::text[], ARRAY['LN_DISPO_HOT']::text[], 1, 'haut', NULL),
  ('REVPAC', 'indicateur', 'RevPac', 'Hébergement', 50, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'RevPac', 'positif', ARRAY['CA_MEWS_HOTELIER']::text[], ARRAY['NUITEES_CLIENTS']::text[], 1, 'haut', NULL),
  ('DMS', 'indicateur', 'Durée moyenne de séjour', 'Hébergement', 60, 'jours', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], 'DMS', 'positif', ARRAY['LN_VENDUES_HOT']::text[], ARRAY['NB_SEJOURS']::text[], 1, 'haut', NULL),
  ('TO_SEN', 'indicateur', 'Taux d''occupation seniors', 'Seniors', 70, 'pourcent', true, ARRAY['SENIORS']::text[], 'TO seniors', 'positif', ARRAY['NUITEES_SEN']::text[], ARRAY['LN_DISPO_SEN']::text[], 1, 'haut', NULL),
  ('CAPTAGE_PDJ', 'indicateur', 'Taux de captage petit-déjeuner', 'Restauration', 80, 'pourcent', true, ARRAY['TOURISME', 'SENIORS']::text[], 'Captage PDJ', 'positif', ARRAY['COUVERTS_PDJ']::text[], ARRAY['NUITEES_CLIENTS']::text[], 1, 'haut', NULL),
  ('CA_TOTAL', 'indicateur', 'CA total de la résidence', 'Chiffre d''affaires', 90, 'euro', true, ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[], NULL, 'positif', ARRAY['CA_MEWS_TOTAL']::text[], '{}'::text[], 1, 'haut', NULL)
ON CONFLICT (code) DO NOTHING;
-- <<< fin de l'amorce

-- ===================== migrations/013_modele_mixte.sql =====================
-- Migration 013 : modèle de suivi « Mixte » pour les résidences qui exercent plusieurs activités (lot 21,
-- décision 0015). SQL standard PostgreSQL, rejouable, sans remise à zéro.
--
-- Une résidence mixte suit tout ce que suivent les autres modèles d'activité : le modèle MIXTE est ajouté à
-- chaque donnée et à chaque indicateur suivi par Tourisme, Seniors ou Étudiants. On peut ensuite le retirer
-- d'un élément dans Paramètres KPI. La base journalise ces modifications (kpi_journal, auteur « système »).

INSERT INTO kpi_modeles (id, libelle, ordre) VALUES ('MIXTE', 'Mixte (plusieurs activités)', 4)
ON CONFLICT (id) DO NOTHING;

-- Données d'abord : la base refuse un indicateur suivi par un modèle qui ne suit pas ses données (contrôle de la
-- page ; la base vérifie l'existence des données).
UPDATE kpi_catalogue SET modeles = array_append(modeles, 'MIXTE')
WHERE type = 'donnee' AND NOT ('MIXTE' = ANY(modeles)) AND modeles && ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[];
UPDATE kpi_catalogue SET modeles = array_append(modeles, 'MIXTE')
WHERE type = 'indicateur' AND NOT ('MIXTE' = ANY(modeles)) AND modeles && ARRAY['TOURISME', 'SENIORS', 'ETUDIANTS']::text[];

-- ===================== migrations/014_retrait_jetons_chiffres.sql =====================
-- Migration 014 - retrait des jetons Pennylane chiffrés dans le logiciel (décision 0017).
-- Les jetons Pennylane (lecture seule) ne sont plus saisis dans la page : ils sont rangés dans les secrets
-- GitHub du dépôt. Cette migration retire ce que le lot 19 (migration 011) avait ajouté pour eux.
-- Rejouable sans effet : tout est « IF EXISTS ». Aucune donnée comptable ni KPI n'est touchée.

-- Connexions Pennylane (jetons chiffrés) et clé publique de chiffrement.
DROP TABLE IF EXISTS connexions_pennylane;
DROP TABLE IF EXISTS cle_jetons;
DROP FUNCTION IF EXISTS trace_connexion_pennylane();
DROP FUNCTION IF EXISTS trace_cle_jetons();

-- Demandes de synchronisation : plus de demande de « test des jetons ».
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_schema = 'public' AND table_name = 'synchronisations' AND column_name = 'type') THEN
    DELETE FROM synchronisations WHERE type = 'test';
    ALTER TABLE synchronisations DROP CONSTRAINT IF EXISTS synchronisations_type;
    ALTER TABLE synchronisations DROP COLUMN type;
  END IF;
END
$$;

-- ===================== migrations/015_comptabilite_et_tresorerie_previsionnelle.sql =====================
-- Migration 015 : comptabilité du siège (CA et FEES à refacturer) et trésorerie prévisionnelle (lot 24, décision 0018).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 014 sans remise à zéro.
--
-- fees_rubriques         : colonnes de la refacturation (droit de marque, management fees...). Base « CA » (comptée
--                          dans le total refacturé) ou base « RUBRIQUE » (répartition d'une rubrique de base CA :
--                          compta, communication... ; détaille le total sans s'y ajouter). Code stable.
--                          Lecture : toute personne active ; écriture : administrateur.
-- fees_regles            : versions datées (mois d'effet) des taux ou montants bruts, pour le groupe (dossier « * »)
--                          ou une résidence. Mode « groupe » : la résidence revient à la règle du groupe.
--                          Lecture : règles du groupe pour toute personne active, règles d'une résidence selon le parc ;
--                          écriture : administrateur.
-- ca_regles              : comptes retenus pour le CA (préfixes inclus et exclus), pour le groupe (« * ») ou une
--                          résidence. Sans règle : tous les comptes 7. Lecture et écriture comme fees_regles.
-- fees_clotures          : instantané figé d'un mois refacturé (CA, règles et montants). Jamais modifié : on rouvre
--                          (suppression) puis on clôture de nouveau. Lecture selon le parc ; administrateur seulement.
-- compta_journal         : chaque création, modification ou suppression des quatre tables ci-dessus (avant, après,
--                          auteur, date), écrit par la base seule. Lecture : administrateur.
-- comptes_bancaires      : + solde_max (plafond) pour proposer la remontée de l'excédent vers le compte principal.
-- tresorerie_previsions  : encaissements et décaissements prévus saisis par le trésorier (ponctuels ou mensuels),
--                          sur un compte bancaire d'une résidence. Administrateur seulement.
-- virements_suivis       : virements de compte à compte d'une même résidence marqués « faits » par le trésorier.
--                          Administrateur seulement. Aucun virement entre résidences (décision 0018).

CREATE TABLE IF NOT EXISTS fees_rubriques (
    code          text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_]{2,40}$'),
    libelle       text NOT NULL CHECK (length(libelle) BETWEEN 1 AND 60),
    base          text NOT NULL CHECK (base IN ('CA', 'RUBRIQUE')),
    base_rubrique text REFERENCES fees_rubriques(code) ON UPDATE CASCADE,
    ordre         integer NOT NULL DEFAULT 0,
    actif         boolean NOT NULL DEFAULT true,
    modifie_par   text,
    modifie_le    timestamptz NOT NULL DEFAULT now(),
    CHECK ((base = 'CA') = (base_rubrique IS NULL)),
    CHECK (base_rubrique IS NULL OR base_rubrique <> code)
);

CREATE TABLE IF NOT EXISTS fees_regles (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    rubrique    text NOT NULL REFERENCES fees_rubriques(code) ON UPDATE CASCADE,
    dossier     text NOT NULL CHECK (dossier = '*' OR dossier ~ '^[A-Z0-9_-]+$'),
    mois_effet  text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    mode        text NOT NULL CHECK (mode IN ('taux', 'montant', 'groupe')),
    valeur      numeric,
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (rubrique, dossier, mois_effet),
    CHECK ((mode = 'groupe') = (valeur IS NULL)),
    CHECK (mode <> 'groupe' OR dossier <> '*'),
    CHECK (mode <> 'taux' OR (valeur BETWEEN -1000 AND 1000 AND valeur = round(valeur, 4))),
    CHECK (mode <> 'montant' OR (abs(valeur) < 100000000 AND valeur = round(valeur, 2)))
);

CREATE TABLE IF NOT EXISTS ca_regles (
    dossier     text PRIMARY KEY CHECK (dossier = '*' OR dossier ~ '^[A-Z0-9_-]+$'),
    inclus      text[] NOT NULL CHECK (cardinality(inclus) BETWEEN 1 AND 50
                                       AND array_to_string(inclus, ',') ~ '^[0-9]{1,10}(,[0-9]{1,10})*$'),
    exclus      text[] NOT NULL DEFAULT '{}' CHECK (cardinality(exclus) <= 50
                                       AND array_to_string(exclus, ',') ~ '^([0-9]{1,10}(,[0-9]{1,10})*)?$'),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS fees_clotures (
    dossier  text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    mois     text NOT NULL CHECK (mois ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    contenu  jsonb NOT NULL CHECK (jsonb_typeof(contenu) = 'object' AND contenu ? 'lignes' AND contenu ? 'total'),
    clos_par text,
    clos_le  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (dossier, mois)
);

CREATE TABLE IF NOT EXISTS compta_journal (
    id     bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    objet  text NOT NULL CHECK (objet IN ('rubrique', 'regle', 'regle_ca', 'cloture')),
    cle    text NOT NULL,
    action text NOT NULL CHECK (action IN ('création', 'modification', 'suppression')),
    avant  jsonb,
    apres  jsonb,
    par    text,
    le     timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE comptes_bancaires ADD COLUMN IF NOT EXISTS solde_max bigint;
ALTER TABLE comptes_bancaires DROP CONSTRAINT IF EXISTS comptes_bancaires_plafond;
ALTER TABLE comptes_bancaires ADD CONSTRAINT comptes_bancaires_plafond
  CHECK (solde_max IS NULL OR (solde_max >= 0 AND (solde_min IS NULL OR solde_max >= solde_min)));

CREATE TABLE IF NOT EXISTS tresorerie_previsions (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    compte      text NOT NULL CHECK (compte ~ '^5[0-9A-Z]*$'),
    libelle     text NOT NULL CHECK (length(libelle) BETWEEN 1 AND 80),
    sens        text NOT NULL CHECK (sens IN ('enc', 'dec')),
    montant     bigint NOT NULL CHECK (montant > 0),
    date_prevue date NOT NULL,
    recurrence  text NOT NULL DEFAULT 'aucune' CHECK (recurrence IN ('aucune', 'mensuelle')),
    jusqu_au    date,
    actif       boolean NOT NULL DEFAULT true,
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    CHECK (jusqu_au IS NULL OR (recurrence = 'mensuelle' AND jusqu_au >= date_prevue))
);

CREATE TABLE IF NOT EXISTS virements_suivis (
    id            bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier       text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    compte_de     text NOT NULL CHECK (compte_de ~ '^5[0-9A-Z]*$'),
    compte_vers   text NOT NULL CHECK (compte_vers ~ '^5[0-9A-Z]*$'),
    montant       bigint NOT NULL CHECK (montant > 0),
    date_virement date NOT NULL,
    note          text NOT NULL DEFAULT '' CHECK (length(note) <= 200),
    fait_par      text,
    fait_le       timestamptz NOT NULL DEFAULT now(),
    CHECK (compte_de <> compte_vers)
);

-- Contrôles des rubriques : une répartition porte sur une rubrique de base CA (un seul niveau) ; une rubrique
-- de base CA qui a des répartitions ne peut pas devenir elle-même une répartition.
CREATE OR REPLACE FUNCTION controle_fees_rubrique() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.base = 'RUBRIQUE' THEN
    IF NOT EXISTS (SELECT 1 FROM fees_rubriques r WHERE r.code = NEW.base_rubrique AND r.base = 'CA') THEN
      RAISE EXCEPTION 'Rubrique % : sa base doit être une rubrique calculée sur le CA.', NEW.code USING ERRCODE = 'check_violation';
    END IF;
    IF EXISTS (SELECT 1 FROM fees_rubriques r WHERE r.base_rubrique = NEW.code) THEN
      RAISE EXCEPTION 'Rubrique % : elle est la base d''autres rubriques, elle doit rester calculée sur le CA.', NEW.code USING ERRCODE = 'check_violation';
    END IF;
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS fees_rubriques_controle ON fees_rubriques;
CREATE TRIGGER fees_rubriques_controle BEFORE INSERT OR UPDATE ON fees_rubriques
  FOR EACH ROW EXECUTE FUNCTION controle_fees_rubrique();

CREATE OR REPLACE FUNCTION trace_compta() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS fees_regles_trace ON fees_regles;
CREATE TRIGGER fees_regles_trace BEFORE INSERT OR UPDATE ON fees_regles FOR EACH ROW EXECUTE FUNCTION trace_compta();
DROP TRIGGER IF EXISTS ca_regles_trace ON ca_regles;
CREATE TRIGGER ca_regles_trace BEFORE INSERT OR UPDATE ON ca_regles FOR EACH ROW EXECUTE FUNCTION trace_compta();
DROP TRIGGER IF EXISTS tresorerie_previsions_trace ON tresorerie_previsions;
CREATE TRIGGER tresorerie_previsions_trace BEFORE INSERT OR UPDATE ON tresorerie_previsions FOR EACH ROW EXECUTE FUNCTION trace_compta();

-- Une clôture est figée : auteur et date posés par la base, aucune modification (rouvrir = supprimer).
CREATE OR REPLACE FUNCTION garde_cloture() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    RAISE EXCEPTION 'Une clôture ne se modifie pas : rouvrez le mois puis clôturez-le de nouveau.' USING ERRCODE = 'check_violation';
  END IF;
  NEW.clos_par := coalesce(email_courant(), NEW.clos_par);
  NEW.clos_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS fees_clotures_garde ON fees_clotures;
CREATE TRIGGER fees_clotures_garde BEFORE INSERT OR UPDATE ON fees_clotures FOR EACH ROW EXECUTE FUNCTION garde_cloture();

CREATE OR REPLACE FUNCTION trace_virement() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.fait_par := coalesce(email_courant(), NEW.fait_par);
  NEW.fait_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS virements_suivis_trace ON virements_suivis;
CREATE TRIGGER virements_suivis_trace BEFORE INSERT OR UPDATE ON virements_suivis FOR EACH ROW EXECUTE FUNCTION trace_virement();

-- Journal écrit par la base seule (personne ne peut y écrire directement).
CREATE OR REPLACE FUNCTION journal_compta() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  o jsonb := CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
  objet text := CASE TG_TABLE_NAME WHEN 'fees_rubriques' THEN 'rubrique' WHEN 'fees_regles' THEN 'regle'
                                   WHEN 'ca_regles' THEN 'regle_ca' ELSE 'cloture' END;
  cle text := CASE TG_TABLE_NAME WHEN 'fees_rubriques' THEN o ->> 'code'
                                 WHEN 'fees_regles' THEN concat_ws('|', o ->> 'rubrique', o ->> 'dossier', o ->> 'mois_effet')
                                 WHEN 'ca_regles' THEN o ->> 'dossier'
                                 ELSE concat_ws('|', o ->> 'dossier', o ->> 'mois') END;
BEGIN
  INSERT INTO compta_journal (objet, cle, action, avant, apres, par)
  VALUES (objet, cle,
          CASE TG_OP WHEN 'INSERT' THEN 'création' WHEN 'UPDATE' THEN 'modification' ELSE 'suppression' END,
          CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END,
          CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END,
          email_courant());
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS fees_rubriques_journal ON fees_rubriques;
CREATE TRIGGER fees_rubriques_journal AFTER INSERT OR UPDATE OR DELETE ON fees_rubriques FOR EACH ROW EXECUTE FUNCTION journal_compta();
DROP TRIGGER IF EXISTS fees_regles_journal ON fees_regles;
CREATE TRIGGER fees_regles_journal AFTER INSERT OR UPDATE OR DELETE ON fees_regles FOR EACH ROW EXECUTE FUNCTION journal_compta();
DROP TRIGGER IF EXISTS ca_regles_journal ON ca_regles;
CREATE TRIGGER ca_regles_journal AFTER INSERT OR UPDATE OR DELETE ON ca_regles FOR EACH ROW EXECUTE FUNCTION journal_compta();
DROP TRIGGER IF EXISTS fees_clotures_journal ON fees_clotures;
CREATE TRIGGER fees_clotures_journal AFTER INSERT OR DELETE ON fees_clotures FOR EACH ROW EXECUTE FUNCTION journal_compta();

ALTER TABLE fees_rubriques ENABLE ROW LEVEL SECURITY;
ALTER TABLE fees_regles ENABLE ROW LEVEL SECURITY;
ALTER TABLE ca_regles ENABLE ROW LEVEL SECURITY;
ALTER TABLE fees_clotures ENABLE ROW LEVEL SECURITY;
ALTER TABLE compta_journal ENABLE ROW LEVEL SECURITY;
ALTER TABLE tresorerie_previsions ENABLE ROW LEVEL SECURITY;
ALTER TABLE virements_suivis ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS fees_rubriques_lecture ON fees_rubriques;
CREATE POLICY fees_rubriques_lecture ON fees_rubriques FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS fees_rubriques_admin ON fees_rubriques;
CREATE POLICY fees_rubriques_admin ON fees_rubriques FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS fees_regles_lecture ON fees_regles;
CREATE POLICY fees_regles_lecture ON fees_regles FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL AND (dossier = '*' OR voit_dossier(dossier)));
DROP POLICY IF EXISTS fees_regles_admin ON fees_regles;
CREATE POLICY fees_regles_admin ON fees_regles FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND (dossier = '*' OR voit_dossier(dossier)));

DROP POLICY IF EXISTS ca_regles_lecture ON ca_regles;
CREATE POLICY ca_regles_lecture ON ca_regles FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL AND (dossier = '*' OR voit_dossier(dossier)));
DROP POLICY IF EXISTS ca_regles_admin ON ca_regles;
CREATE POLICY ca_regles_admin ON ca_regles FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND (dossier = '*' OR voit_dossier(dossier)));

DROP POLICY IF EXISTS fees_clotures_lecture ON fees_clotures;
CREATE POLICY fees_clotures_lecture ON fees_clotures FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS fees_clotures_admin ON fees_clotures;
CREATE POLICY fees_clotures_admin ON fees_clotures FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

DROP POLICY IF EXISTS compta_journal_lecture ON compta_journal;
CREATE POLICY compta_journal_lecture ON compta_journal FOR SELECT TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS tresorerie_previsions_admin ON tresorerie_previsions;
CREATE POLICY tresorerie_previsions_admin ON tresorerie_previsions FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));
DROP POLICY IF EXISTS virements_suivis_admin ON virements_suivis;
CREATE POLICY virements_suivis_admin ON virements_suivis FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur() AND voit_dossier(dossier));

REVOKE ALL ON fees_rubriques, fees_regles, ca_regles, fees_clotures, compta_journal, tresorerie_previsions, virements_suivis FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON fees_rubriques, fees_regles, ca_regles, fees_clotures, tresorerie_previsions, virements_suivis TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON compta_journal FROM authenticated;
GRANT SELECT ON compta_journal TO authenticated;

-- Rubriques et règles de départ (tableau de refacturation du siège) : ajoutées une seule fois, jamais écrasées.
-- >>> amorce générée par zenitude/comptabilite/fees.py (ne pas modifier à la main)
INSERT INTO fees_rubriques (code, libelle, base, base_rubrique, ordre) VALUES
  ('DROIT_MARQUE', 'Droit de marque', 'CA', NULL, 10),
  ('MGT_FEES', 'Management fees', 'CA', NULL, 20),
  ('COMPTA', 'Compta', 'RUBRIQUE', 'MGT_FEES', 30),
  ('COMMUNICATION', 'Communication', 'RUBRIQUE', 'MGT_FEES', 40),
  ('COMMERCIAL', 'Commercial', 'RUBRIQUE', 'MGT_FEES', 50),
  ('GERANCE', 'Gérance', 'RUBRIQUE', 'MGT_FEES', 60),
  ('SUIVI_EXPLOITATION', 'Suivi exploitation', 'RUBRIQUE', 'MGT_FEES', 70)
ON CONFLICT (code) DO NOTHING;
INSERT INTO fees_regles (rubrique, dossier, mois_effet, mode, valeur) VALUES
  ('MGT_FEES', '*', '2025-01', 'taux', 8),
  ('COMPTA', '*', '2025-01', 'taux', 40),
  ('COMMUNICATION', '*', '2025-01', 'taux', 20),
  ('COMMERCIAL', '*', '2025-01', 'taux', 20),
  ('GERANCE', '*', '2025-01', 'taux', 15),
  ('SUIVI_EXPLOITATION', '*', '2025-01', 'taux', 5)
ON CONFLICT (rubrique, dossier, mois_effet) DO NOTHING;
-- <<< fin de l'amorce

-- ===================== migrations/016_socle_claude.sql =====================
-- Migration 016 : socle de données pour Claude et missions (lot 25, décision 0019).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 015 sans remise à zéro.
--
-- Le paquet de données lui-même n'est jamais stocké : la page le construit à partir des chiffres publiés que la
-- personne a le droit de voir, et le télécharge. La base garde seulement des textes et un journal sans montant :
--
-- missions_claude   : cahiers des charges réutilisables (méthode, hypothèses, livrables), sans chiffre réel, en
--                     nombre illimité, rangés par catégorie, identifiés par un code stable. Chaque modification du
--                     titre, du code, des consignes ou des livrables incrémente la version.
--                     Lecture : toute personne active ; écriture : administrateur. Auteur et date posés par la base.
-- missions_versions : versions précédentes de chaque mission, écrites par la base seule (jamais modifiées).
--                     Lecture : toute personne active.
-- paquets_claude    : journal des paquets préparés : référence (PQ-000001, citée dans chaque document produit),
--                     empreinte SHA-256 des données, périmètre, période, niveau, mission et version utilisées, puis
--                     le document produit (lien ou nom) noté après coup. Aucun montant.
--                     Ajout : toute personne active, pour des résidences de son parc ; seuls le document produit et sa
--                     note se modifient ensuite (auteur du paquet ou administrateur) ; jamais supprimé.
--                     Lecture : ses propres paquets ; administrateur : tous.

CREATE TABLE IF NOT EXISTS missions_claude (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    code        text NOT NULL UNIQUE CHECK (code ~ '^[A-Z0-9_-]{2,40}$'),
    categorie   text NOT NULL DEFAULT '' CHECK (length(categorie) <= 60),
    titre       text NOT NULL CHECK (length(btrim(titre)) BETWEEN 1 AND 120),
    description text NOT NULL DEFAULT '' CHECK (length(description) <= 300),
    consignes   text NOT NULL CHECK (length(btrim(consignes)) BETWEEN 1 AND 60000),
    livrables   text NOT NULL DEFAULT '' CHECK (length(livrables) <= 10000),
    actif       boolean NOT NULL DEFAULT true,
    version     integer NOT NULL DEFAULT 1 CHECK (version >= 1),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS missions_versions (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    mission_id  bigint NOT NULL REFERENCES missions_claude(id) ON DELETE CASCADE,
    version     integer NOT NULL,
    code        text NOT NULL,
    titre       text NOT NULL,
    consignes   text NOT NULL,
    livrables   text NOT NULL DEFAULT '',
    modifie_par text,
    modifie_le  timestamptz NOT NULL,
    UNIQUE (mission_id, version)
);

CREATE TABLE IF NOT EXISTS paquets_claude (
    id              bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    reference       text UNIQUE,
    perimetre       text NOT NULL CHECK (length(perimetre) BETWEEN 1 AND 200),
    dossiers        text[] NOT NULL CHECK (cardinality(dossiers) BETWEEN 1 AND 1000
                                          AND array_to_string(dossiers, ',') ~ '^[A-Z0-9_-]+(,[A-Z0-9_-]+)*$'),
    du              text NOT NULL CHECK (du ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    au              text NOT NULL CHECK (au ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    niveau          text NOT NULL CHECK (niveau IN ('complet', 'synthese')),
    empreinte       text NOT NULL CHECK (empreinte ~ '^[0-9a-f]{64}$'),
    mission_id      bigint REFERENCES missions_claude(id) ON DELETE SET NULL,
    mission_code    text CHECK (mission_code IS NULL OR mission_code ~ '^[A-Z0-9_-]{2,40}$'),
    mission_version integer CHECK (mission_version IS NULL OR mission_version >= 1),
    nb_fichiers     integer NOT NULL DEFAULT 0 CHECK (nb_fichiers BETWEEN 0 AND 100),
    resultat        text NOT NULL DEFAULT '' CHECK (length(resultat) <= 300),
    resultat_note   text NOT NULL DEFAULT '' CHECK (length(resultat_note) <= 1000),
    resultat_par    text,
    resultat_le     timestamptz,
    cree_par        text,
    cree_le         timestamptz NOT NULL DEFAULT now(),
    CHECK (du <= au),
    CHECK ((mission_code IS NULL) = (mission_version IS NULL))
);

-- Missions : auteur et date posés par la base ; une modification du contenu archive la version précédente.
CREATE OR REPLACE FUNCTION trace_mission_claude() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.id <> OLD.id THEN
      RAISE EXCEPTION 'L''identifiant d''une mission ne change pas.' USING ERRCODE = 'check_violation';
    END IF;
    IF (NEW.titre, NEW.code, NEW.consignes, NEW.livrables) IS DISTINCT FROM (OLD.titre, OLD.code, OLD.consignes, OLD.livrables) THEN
      INSERT INTO missions_versions (mission_id, version, code, titre, consignes, livrables, modifie_par, modifie_le)
      VALUES (OLD.id, OLD.version, OLD.code, OLD.titre, OLD.consignes, OLD.livrables, OLD.modifie_par, OLD.modifie_le);
      NEW.version := OLD.version + 1;
    ELSE
      NEW.version := OLD.version;
    END IF;
  ELSE
    NEW.version := 1;
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS missions_claude_trace ON missions_claude;
CREATE TRIGGER missions_claude_trace BEFORE INSERT OR UPDATE ON missions_claude
  FOR EACH ROW EXECUTE FUNCTION trace_mission_claude();

-- Paquets : référence, auteur et date posés par la base ; ensuite seuls le document produit et sa note changent.
CREATE OR REPLACE FUNCTION trace_paquet_claude() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.reference := 'PQ-' || lpad(NEW.id::text, 6, '0');
    NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
    NEW.cree_le := now();
    NEW.resultat := '';
    NEW.resultat_note := '';
    NEW.resultat_par := NULL;
    NEW.resultat_le := NULL;
    RETURN NEW;
  END IF;
  IF (NEW.id, NEW.reference, NEW.perimetre, NEW.dossiers, NEW.du, NEW.au, NEW.niveau, NEW.empreinte, NEW.mission_code,
      NEW.mission_version, NEW.nb_fichiers, NEW.cree_par, NEW.cree_le)
     IS DISTINCT FROM (OLD.id, OLD.reference, OLD.perimetre, OLD.dossiers, OLD.du, OLD.au, OLD.niveau, OLD.empreinte, OLD.mission_code,
      OLD.mission_version, OLD.nb_fichiers, OLD.cree_par, OLD.cree_le) THEN
    RAISE EXCEPTION 'Seuls le document produit et sa note se modifient dans le journal des paquets.' USING ERRCODE = 'check_violation';
  END IF;
  NEW.resultat_par := email_courant();
  NEW.resultat_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS paquets_claude_trace ON paquets_claude;
CREATE TRIGGER paquets_claude_trace BEFORE INSERT OR UPDATE ON paquets_claude
  FOR EACH ROW EXECUTE FUNCTION trace_paquet_claude();

ALTER TABLE missions_claude ENABLE ROW LEVEL SECURITY;
ALTER TABLE missions_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE paquets_claude ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS missions_claude_lecture ON missions_claude;
CREATE POLICY missions_claude_lecture ON missions_claude FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS missions_claude_admin ON missions_claude;
CREATE POLICY missions_claude_admin ON missions_claude FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS missions_versions_lecture ON missions_versions;
CREATE POLICY missions_versions_lecture ON missions_versions FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);

DROP POLICY IF EXISTS paquets_claude_lecture ON paquets_claude;
CREATE POLICY paquets_claude_lecture ON paquets_claude FOR SELECT TO authenticated
  USING (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()));
DROP POLICY IF EXISTS paquets_claude_ajout ON paquets_claude;
CREATE POLICY paquets_claude_ajout ON paquets_claude FOR INSERT TO authenticated
  WITH CHECK (role_courant() IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM unnest(dossiers) AS x(d) WHERE NOT voit_dossier(x.d)));
DROP POLICY IF EXISTS paquets_claude_resultat ON paquets_claude;
CREATE POLICY paquets_claude_resultat ON paquets_claude FOR UPDATE TO authenticated
  USING (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()))
  WITH CHECK (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()));

GRANT SELECT, INSERT, UPDATE, DELETE ON missions_claude TO authenticated;
GRANT SELECT ON missions_versions TO authenticated;
GRANT SELECT, INSERT, UPDATE ON paquets_claude TO authenticated;

-- ===================== migrations/017_dsn.sql =====================
-- Migration 017 : données sociales issues de la DSN (lot 26, décision 0020).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 016 sans remise à zéro.
--
-- Le fichier DSN (nominatif) est lu dans le navigateur et n'est jamais envoyé à la base. Elle ne reçoit que des
-- totaux anonymes par établissement et par mois (effectifs, ETP, mouvements, masse salariale, heures) et, pour
-- les arrêts de travail, une clé anonyme et des dates. Aucun nom, NIR, matricule ni salaire individuel.
--
-- dsn_etablissements : rattachement d'un SIRET (établissement déclarant) à une résidence (dossier Pennylane).
--                      Changer le rattachement déplace tous les mois importés de ce SIRET.
-- dsn_mois           : totaux d'une DSN mensuelle (un SIRET, un mois). Un nouvel import du même mois remplace
--                      le précédent (DSN « annule et remplace » ou correction) ; le journal garde la trace.
-- dsn_journal        : imports, remplacements, suppressions et rattachements, écrit par la base seule (sans
--                      montant), jamais modifié.
-- Droits : lecture et écriture réservées aux administrateurs (données de paie).

CREATE TABLE IF NOT EXISTS dsn_etablissements (
    siret       text PRIMARY KEY CHECK (siret ~ '^[0-9]{14}$'),
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS dsn_mois (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    siret       text NOT NULL REFERENCES dsn_etablissements(siret) ON UPDATE CASCADE,
    dossier     text NOT NULL,
    mois        text NOT NULL CHECK (mois ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    type_decl   text NOT NULL CHECK (type_decl IN ('01', '02', '03', '05')),
    contenu     jsonb NOT NULL CHECK (jsonb_typeof(contenu) = 'object' AND contenu ? 'effectif_fin' AND contenu ? 'brut'
                                      AND NOT (contenu ?| ARRAY['nir', 'nom', 'prenoms', 'nom_famille', 'matricule', 'individus'])
                                      AND octet_length(contenu::text) <= 200000),
    fichier     text NOT NULL DEFAULT '' CHECK (length(fichier) <= 200),
    empreinte   text NOT NULL CHECK (empreinte ~ '^[0-9a-f]{64}$'),
    importe_par text,
    importe_le  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (siret, mois)
);
CREATE INDEX IF NOT EXISTS dsn_mois_dossier ON dsn_mois (dossier, mois);

CREATE TABLE IF NOT EXISTS dsn_journal (
    id        bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    action    text NOT NULL,
    siret     text NOT NULL,
    mois      text,
    dossier   text,
    detail    text NOT NULL DEFAULT '',
    par       text,
    le        timestamptz NOT NULL DEFAULT now()
);

-- Rattachement : la résidence doit exister ; auteur et date posés par la base ; les mois suivent le SIRET.
CREATE OR REPLACE FUNCTION trace_dsn_etablissement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM residences WHERE dossier_pennylane = NEW.dossier) THEN
    RAISE EXCEPTION 'Résidence inconnue pour le dossier %.', NEW.dossier USING ERRCODE = 'check_violation';
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.siret <> OLD.siret THEN
    RAISE EXCEPTION 'Le SIRET d''un établissement ne change pas.' USING ERRCODE = 'check_violation';
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  IF TG_OP = 'INSERT' OR NEW.dossier IS DISTINCT FROM OLD.dossier THEN
    INSERT INTO dsn_journal (action, siret, dossier, detail, par)
    VALUES ('rattachement', NEW.siret, NEW.dossier, CASE WHEN TG_OP = 'UPDATE' THEN 'avant : ' || OLD.dossier ELSE '' END, NEW.modifie_par);
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS dsn_etablissements_trace ON dsn_etablissements;
CREATE TRIGGER dsn_etablissements_trace BEFORE INSERT OR UPDATE ON dsn_etablissements
  FOR EACH ROW EXECUTE FUNCTION trace_dsn_etablissement();

CREATE OR REPLACE FUNCTION suivre_dsn_etablissement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE dsn_mois SET dossier = NEW.dossier WHERE siret = NEW.siret AND dossier <> NEW.dossier;
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS dsn_etablissements_suivi ON dsn_etablissements;
CREATE TRIGGER dsn_etablissements_suivi AFTER UPDATE OF dossier ON dsn_etablissements
  FOR EACH ROW EXECUTE FUNCTION suivre_dsn_etablissement();

-- Mois : la résidence est celle du rattachement du SIRET (jamais choisie à part) ; auteur et date posés par la base.
CREATE OR REPLACE FUNCTION trace_dsn_mois() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  d text;
BEGIN
  SELECT dossier INTO d FROM dsn_etablissements WHERE siret = NEW.siret;
  IF d IS NULL THEN
    RAISE EXCEPTION 'Établissement % non rattaché à une résidence.', NEW.siret USING ERRCODE = 'check_violation';
  END IF;
  NEW.dossier := d;
  IF TG_OP = 'UPDATE' AND (NEW.siret, NEW.mois) IS DISTINCT FROM (OLD.siret, OLD.mois) THEN
    RAISE EXCEPTION 'Le SIRET et le mois d''une DSN importée ne changent pas.' USING ERRCODE = 'check_violation';
  END IF;
  IF TG_OP = 'UPDATE' AND NEW.empreinte = OLD.empreinte AND NEW.contenu = OLD.contenu AND NEW.type_decl = OLD.type_decl THEN
    NEW.importe_par := OLD.importe_par;  -- simple déplacement de rattachement
    NEW.importe_le := OLD.importe_le;
    RETURN NEW;
  END IF;
  NEW.importe_par := coalesce(email_courant(), NEW.importe_par);
  NEW.importe_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS dsn_mois_trace ON dsn_mois;
CREATE TRIGGER dsn_mois_trace BEFORE INSERT OR UPDATE ON dsn_mois
  FOR EACH ROW EXECUTE FUNCTION trace_dsn_mois();

-- Journal après coup : un import qui remplace un mois existant (ON CONFLICT) n'est noté qu'une fois.
CREATE OR REPLACE FUNCTION journal_dsn_mois() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    INSERT INTO dsn_journal (action, siret, mois, dossier, detail, par)
    VALUES ('suppression', OLD.siret, OLD.mois, OLD.dossier, OLD.fichier, email_courant());
  ELSIF TG_OP = 'INSERT' OR (NEW.empreinte, NEW.contenu, NEW.type_decl) IS DISTINCT FROM (OLD.empreinte, OLD.contenu, OLD.type_decl) THEN
    INSERT INTO dsn_journal (action, siret, mois, dossier, detail, par)
    VALUES (CASE WHEN TG_OP = 'INSERT' THEN 'import' ELSE 'remplacement' END, NEW.siret, NEW.mois, NEW.dossier,
            NEW.fichier || ' (type ' || NEW.type_decl || ', empreinte ' || left(NEW.empreinte, 12) || ')', NEW.importe_par);
  END IF;
  RETURN NULL;
END
$$;
DROP TRIGGER IF EXISTS dsn_mois_journal ON dsn_mois;
CREATE TRIGGER dsn_mois_journal AFTER INSERT OR UPDATE OR DELETE ON dsn_mois
  FOR EACH ROW EXECUTE FUNCTION journal_dsn_mois();

ALTER TABLE dsn_etablissements ENABLE ROW LEVEL SECURITY;
ALTER TABLE dsn_mois ENABLE ROW LEVEL SECURITY;
ALTER TABLE dsn_journal ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS dsn_etablissements_admin ON dsn_etablissements;
CREATE POLICY dsn_etablissements_admin ON dsn_etablissements FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS dsn_mois_admin ON dsn_mois;
CREATE POLICY dsn_mois_admin ON dsn_mois FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS dsn_journal_lecture ON dsn_journal;
CREATE POLICY dsn_journal_lecture ON dsn_journal FOR SELECT TO authenticated USING (est_administrateur());

GRANT SELECT, INSERT, UPDATE, DELETE ON dsn_etablissements, dsn_mois TO authenticated;
GRANT SELECT ON dsn_journal TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE dsn_mois_id_seq TO authenticated;

-- ===================== migrations/018_dsn_detail_salaries.sql =====================
-- Migration 018 : détail pseudonymisé par salarié et référentiel des postes (lot 27, décision 0021).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 017 sans remise à zéro.
--
-- dsn_mois.contenu peut désormais porter une ligne par salarié (contenu.salaries) : identifiant pseudonyme
-- (empreinte tronquée), emploi, niveau, statut, contrat, sexe, âge, ancienneté en mois, ETP, brut, heures, primes,
-- net. Jamais de nom, prénom, NIR, matricule ni date de naissance : la base refuse une ligne qui en contient.
-- Taille maximale d'un mois relevée (grands établissements).
--
-- dsn_postes : rattachement d'un libellé d'emploi de la paie à un poste standard et à une famille.
-- Droits : administrateurs (lecture et écriture), comme toutes les données de paie.

ALTER TABLE dsn_mois DROP CONSTRAINT IF EXISTS dsn_mois_contenu_check;
ALTER TABLE dsn_mois DROP CONSTRAINT IF EXISTS dsn_mois_contenu_controle;
ALTER TABLE dsn_mois ADD CONSTRAINT dsn_mois_contenu_controle CHECK (
  jsonb_typeof(contenu) = 'object' AND contenu ? 'effectif_fin' AND contenu ? 'brut'
  AND NOT (contenu ?| ARRAY['nir', 'nom', 'prenoms', 'nom_famille', 'matricule', 'individus'])
  AND NOT jsonb_path_exists(contenu, '$.salaries[*] ? (exists(@.nir) || exists(@.nom) || exists(@.prenoms) || exists(@.matricule) || exists(@.naissance))')
  AND octet_length(contenu::text) <= 3000000);

CREATE TABLE IF NOT EXISTS dsn_postes (
    emploi      text PRIMARY KEY CHECK (length(emploi) <= 200),
    poste       text NOT NULL CHECK (length(btrim(poste)) BETWEEN 1 AND 120),
    famille     text NOT NULL CHECK (famille IN ('Direction', 'Réception', 'Hébergement et ménage', 'Restauration', 'Maintenance',
                                                 'Soins et animation', 'Commercial', 'Administratif', 'Autre')),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION trace_dsn_poste() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  IF TG_OP = 'INSERT' OR (NEW.poste, NEW.famille) IS DISTINCT FROM (OLD.poste, OLD.famille) THEN
    INSERT INTO dsn_journal (action, siret, detail, par)
    VALUES ('référentiel', '-', NEW.emploi || ' → ' || NEW.poste || ' (' || NEW.famille || ')', NEW.modifie_par);
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS dsn_postes_trace ON dsn_postes;
CREATE TRIGGER dsn_postes_trace BEFORE INSERT OR UPDATE ON dsn_postes FOR EACH ROW EXECUTE FUNCTION trace_dsn_poste();

ALTER TABLE dsn_postes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS dsn_postes_admin ON dsn_postes;
CREATE POLICY dsn_postes_admin ON dsn_postes FOR ALL TO authenticated USING (est_administrateur()) WITH CHECK (est_administrateur());
GRANT SELECT, INSERT, UPDATE, DELETE ON dsn_postes TO authenticated;

-- ===================== migrations/019_analyse_ecarts.sql =====================
-- Migration 019 : analyse des écarts (lots 28 à 30, décision 0022).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 018 sans remise à zéro.
--
-- Les écarts eux-mêmes ne sont jamais stockés : la page les recalcule à partir des chiffres publiés (même calcul
-- que zenitude/analyse/ecarts.py). La base garde seulement ce que les personnes en disent :
--
-- ecarts_suivi      : un écart repéré (clé stable : code, résidence, objet, période, référence), son statut
--                     (à analyser, expliqué, à corriger, corrigé), le commentaire et le montant de l'écart au
--                     moment du commentaire (pour signaler un montant qui a changé depuis). Auteur et date posés
--                     par la base. Lecture : résidence du parc ; écriture : administrateur ou collaborateur sur
--                     une résidence de son parc ; lecture seule : rien. Jamais supprimé par un collaborateur.
-- ecarts_journal    : chaque changement de statut ou de commentaire, écrit par la base (aucune écriture directe).
-- analyse_parametres: seuils de l'analyse et référence proposée par défaut (une seule ligne, id 1). Lecture : toute
--                     personne active ; modification : administrateurs.
-- paquets_claude    : niveau « ecarts » accepté (paquet d'écarts préparé pour Claude, même traçabilité PQ).

CREATE TABLE IF NOT EXISTS ecarts_suivi (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    cle          text NOT NULL UNIQUE CHECK (length(cle) BETWEEN 5 AND 300 AND cle ~ '^[A-Z][0-9]\|'),
    dossier      text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    code         text NOT NULL CHECK (code ~ '^[A-Z][0-9]$'),
    du           text NOT NULL CHECK (du ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    au           text NOT NULL CHECK (au ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    reference    text NOT NULL CHECK (reference IN ('n1', 'prec', 'moy12')),
    statut       text NOT NULL DEFAULT 'a_analyser' CHECK (statut IN ('a_analyser', 'explique', 'a_corriger', 'corrige')),
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    montant      bigint,
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now(),
    CHECK (du <= au),
    CHECK (split_part(cle, '|', 1) = code AND split_part(cle, '|', 2) = dossier)
);
CREATE INDEX IF NOT EXISTS ecarts_suivi_dossier ON ecarts_suivi (dossier);

CREATE TABLE IF NOT EXISTS ecarts_journal (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    suivi_id    bigint NOT NULL,
    cle         text NOT NULL,
    dossier     text NOT NULL,
    action      text NOT NULL,
    statut      text,
    commentaire text,
    montant     bigint,
    par         text,
    le          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ecarts_journal_dossier ON ecarts_journal (dossier);

CREATE TABLE IF NOT EXISTS analyse_parametres (
    id          integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    seuils      jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(seuils) = 'object' AND octet_length(seuils::text) <= 4000),
    reference   text NOT NULL DEFAULT 'n1' CHECK (reference IN ('n1', 'prec', 'moy12')),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);
INSERT INTO analyse_parametres (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

-- Auteur, dates et journal posés par la base ; la clé, la résidence, le code et la période ne changent jamais.
CREATE OR REPLACE FUNCTION trace_ecart_suivi() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
    NEW.cree_le := now();
  ELSIF (NEW.cle, NEW.dossier, NEW.code, NEW.du, NEW.au, NEW.reference, NEW.cree_par, NEW.cree_le)
        IS DISTINCT FROM (OLD.cle, OLD.dossier, OLD.code, OLD.du, OLD.au, OLD.reference, OLD.cree_par, OLD.cree_le) THEN
    RAISE EXCEPTION 'Seuls le statut, le commentaire et le montant d’un écart se modifient.' USING ERRCODE = 'check_violation';
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS ecarts_suivi_trace ON ecarts_suivi;
CREATE TRIGGER ecarts_suivi_trace BEFORE INSERT OR UPDATE ON ecarts_suivi FOR EACH ROW EXECUTE FUNCTION trace_ecart_suivi();

CREATE OR REPLACE FUNCTION journal_ecart_suivi() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    INSERT INTO ecarts_journal (suivi_id, cle, dossier, action, statut, commentaire, montant, par)
    VALUES (OLD.id, OLD.cle, OLD.dossier, 'suppression', OLD.statut, OLD.commentaire, OLD.montant, email_courant());
    RETURN OLD;
  END IF;
  IF TG_OP = 'INSERT' OR (NEW.statut, NEW.commentaire) IS DISTINCT FROM (OLD.statut, OLD.commentaire) THEN
    INSERT INTO ecarts_journal (suivi_id, cle, dossier, action, statut, commentaire, montant, par)
    VALUES (NEW.id, NEW.cle, NEW.dossier, lower(TG_OP), NEW.statut, NEW.commentaire, NEW.montant, NEW.modifie_par);
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS ecarts_suivi_journal ON ecarts_suivi;
CREATE TRIGGER ecarts_suivi_journal AFTER INSERT OR UPDATE OR DELETE ON ecarts_suivi FOR EACH ROW EXECUTE FUNCTION journal_ecart_suivi();

CREATE OR REPLACE FUNCTION trace_analyse_parametres() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE k text;
BEGIN
  FOR k IN SELECT jsonb_object_keys(NEW.seuils) LOOP
    IF k NOT IN ('pct', 'montant', 'sigma', 'ecriture', 'coherence', 'rapprochement', 'etalement', 'historique') THEN
      RAISE EXCEPTION 'Seuil inconnu : %', k USING ERRCODE = 'check_violation';
    END IF;
    IF jsonb_typeof(NEW.seuils -> k) <> 'number' OR (NEW.seuils ->> k)::numeric < 0 THEN
      RAISE EXCEPTION 'Seuil % : un nombre positif.', k USING ERRCODE = 'check_violation';
    END IF;
  END LOOP;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS analyse_parametres_trace ON analyse_parametres;
CREATE TRIGGER analyse_parametres_trace BEFORE INSERT OR UPDATE ON analyse_parametres FOR EACH ROW EXECUTE FUNCTION trace_analyse_parametres();

ALTER TABLE ecarts_suivi ENABLE ROW LEVEL SECURITY;
ALTER TABLE ecarts_journal ENABLE ROW LEVEL SECURITY;
ALTER TABLE analyse_parametres ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS ecarts_suivi_lecture ON ecarts_suivi;
CREATE POLICY ecarts_suivi_lecture ON ecarts_suivi FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS ecarts_suivi_ajout ON ecarts_suivi;
CREATE POLICY ecarts_suivi_ajout ON ecarts_suivi FOR INSERT TO authenticated
  WITH CHECK (role_courant() IN ('administrateur', 'collaborateur') AND modifie_dossier(dossier));
DROP POLICY IF EXISTS ecarts_suivi_modif ON ecarts_suivi;
CREATE POLICY ecarts_suivi_modif ON ecarts_suivi FOR UPDATE TO authenticated
  USING (role_courant() IN ('administrateur', 'collaborateur') AND modifie_dossier(dossier))
  WITH CHECK (role_courant() IN ('administrateur', 'collaborateur') AND modifie_dossier(dossier));
DROP POLICY IF EXISTS ecarts_suivi_suppr ON ecarts_suivi;
CREATE POLICY ecarts_suivi_suppr ON ecarts_suivi FOR DELETE TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS ecarts_journal_lecture ON ecarts_journal;
CREATE POLICY ecarts_journal_lecture ON ecarts_journal FOR SELECT TO authenticated USING (voit_dossier(dossier));

DROP POLICY IF EXISTS analyse_parametres_lecture ON analyse_parametres;
CREATE POLICY analyse_parametres_lecture ON analyse_parametres FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS analyse_parametres_admin ON analyse_parametres;
CREATE POLICY analyse_parametres_admin ON analyse_parametres FOR UPDATE TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

GRANT SELECT, INSERT, UPDATE, DELETE ON ecarts_suivi TO authenticated;
GRANT SELECT ON ecarts_journal TO authenticated;
GRANT SELECT, UPDATE ON analyse_parametres TO authenticated;

-- Paquet d'écarts pour Claude : même journal que les paquets du socle (référence PQ, empreinte).
ALTER TABLE paquets_claude DROP CONSTRAINT IF EXISTS paquets_claude_niveau_check;
ALTER TABLE paquets_claude ADD CONSTRAINT paquets_claude_niveau_check CHECK (niveau IN ('complet', 'synthese', 'ecarts'));

-- ===================== migrations/020_societes.sql =====================
-- Migration 020 : sociétés, identifiants, classements et groupes modifiables (lot 31, décision 0023).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 019 sans remise à zéro.
--
-- La page « Résidence » devient « Société ». Une société reste une ligne de residences (un dossier Pennylane).
--
-- residences            : fiche modifiable dans la page (nom d'usage, raison sociale, SIREN, activité, région,
--                         marque, ouverture) et archivage. Une colonne vide garde la valeur de la configuration
--                         publiée. Archivage, dossier Pennylane, code et statut fictif : administrateurs seulement.
--                         Les autres champs : administrateur ou collaborateur sur une société de son parc (lot 12).
-- residence_identifiants: les noms et codes de la société dans les autres outils (Pennylane « YTR », Mews « TRT »...).
--                         Un même code d'un même outil ne désigne qu'une seule société.
-- classements           : regroupements propres à Zenitude (RM, gamme, propriétaire...). Exclusif : une société
--                         n'est que dans un seul groupe du classement.
-- groupes               : rangés dans un classement (sans classement : groupes libres). Un groupe attribué dans le
--                         parc d'un utilisateur ne se supprime pas (le retirer d'abord dans Administration).
-- societes_journal      : chaque création, modification, archivage ou suppression, écrit par la base.

ALTER TABLE residences ADD COLUMN IF NOT EXISTS nom text CHECK (nom IS NULL OR length(btrim(nom)) BETWEEN 1 AND 120);
ALTER TABLE residences ADD COLUMN IF NOT EXISTS raison_sociale text CHECK (raison_sociale IS NULL OR length(raison_sociale) <= 200);
ALTER TABLE residences ADD COLUMN IF NOT EXISTS siren text CHECK (siren IS NULL OR siren ~ '^[0-9]{9}$');
ALTER TABLE residences ADD COLUMN IF NOT EXISTS activite text CHECK (activite IS NULL OR length(btrim(activite)) BETWEEN 1 AND 60);
ALTER TABLE residences ADD COLUMN IF NOT EXISTS region text CHECK (region IS NULL OR length(btrim(region)) BETWEEN 1 AND 60);
ALTER TABLE residences ADD COLUMN IF NOT EXISTS marque text CHECK (marque IS NULL OR length(marque) <= 60);
ALTER TABLE residences ADD COLUMN IF NOT EXISTS ouverture date;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS archivee boolean NOT NULL DEFAULT false;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS archivee_le timestamptz;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS archivee_par text;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS cree_par text;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS cree_le timestamptz NOT NULL DEFAULT now();
ALTER TABLE residences ADD COLUMN IF NOT EXISTS modifie_par text;
ALTER TABLE residences ADD COLUMN IF NOT EXISTS modifie_le timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS residence_identifiants (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    residence_id text NOT NULL REFERENCES residences(id) ON UPDATE CASCADE ON DELETE CASCADE,
    libelle      text NOT NULL CHECK (libelle = btrim(libelle) AND length(libelle) BETWEEN 1 AND 60),
    code         text NOT NULL CHECK (code = btrim(code) AND length(code) BETWEEN 1 AND 120),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS residence_identifiants_unique ON residence_identifiants (lower(libelle), lower(code));
CREATE INDEX IF NOT EXISTS residence_identifiants_residence ON residence_identifiants (residence_id);

CREATE TABLE IF NOT EXISTS classements (
    id          text PRIMARY KEY CHECK (id ~ '^[A-Z0-9_-]+$'),
    libelle     text NOT NULL UNIQUE CHECK (libelle = btrim(libelle) AND length(libelle) BETWEEN 1 AND 80),
    exclusif    boolean NOT NULL DEFAULT true,
    ordre       integer NOT NULL DEFAULT 100,
    cree_par    text,
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE groupes ADD COLUMN IF NOT EXISTS classement_id text REFERENCES classements(id) ON UPDATE CASCADE ON DELETE SET NULL;
ALTER TABLE groupes ADD COLUMN IF NOT EXISTS cree_par text;
ALTER TABLE groupes ADD COLUMN IF NOT EXISTS cree_le timestamptz NOT NULL DEFAULT now();
ALTER TABLE groupes ADD COLUMN IF NOT EXISTS modifie_par text;
ALTER TABLE groupes ADD COLUMN IF NOT EXISTS modifie_le timestamptz NOT NULL DEFAULT now();
CREATE INDEX IF NOT EXISTS groupes_classement_idx ON groupes (classement_id);

CREATE TABLE IF NOT EXISTS societes_journal (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    objet        text NOT NULL CHECK (objet IN ('societe', 'identifiant', 'classement', 'groupe', 'appartenance')),
    action       text NOT NULL,
    residence_id text,
    groupe_id    text,
    detail       jsonb NOT NULL DEFAULT '{}'::jsonb,
    par          text,
    le           timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS societes_journal_residence ON societes_journal (residence_id);

-- ------------------------------------------------------------------ traces posées par la base
CREATE OR REPLACE FUNCTION trace_societe() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') AND NOT est_administrateur() AND (
       TG_OP = 'INSERT'
       OR (NEW.id, NEW.dossier_pennylane, NEW.fictif, NEW.archivee)
          IS DISTINCT FROM (OLD.id, OLD.dossier_pennylane, OLD.fictif, OLD.archivee)) THEN
    RAISE EXCEPTION 'Création, archivage, code et dossier Pennylane d’une société : administrateurs seulement.' USING ERRCODE = '42501';
  END IF;
  IF TG_OP = 'INSERT' THEN
    NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
    NEW.cree_le := now();
  ELSE
    NEW.cree_par := OLD.cree_par;
    NEW.cree_le := OLD.cree_le;
  END IF;
  IF NEW.archivee AND (TG_OP = 'INSERT' OR NOT OLD.archivee) THEN
    NEW.archivee_le := now(); NEW.archivee_par := email_courant();
  ELSIF NOT NEW.archivee THEN
    NEW.archivee_le := NULL; NEW.archivee_par := NULL;
  ELSE
    NEW.archivee_le := OLD.archivee_le; NEW.archivee_par := OLD.archivee_par;
  END IF;
  NEW.nom := nullif(btrim(NEW.nom), '');
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS residences_trace_societe ON residences;
CREATE TRIGGER residences_trace_societe BEFORE INSERT OR UPDATE ON residences FOR EACH ROW EXECUTE FUNCTION trace_societe();

CREATE OR REPLACE FUNCTION trace_auteur() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
    NEW.cree_le := now();
  ELSE
    NEW.cree_par := OLD.cree_par;
    NEW.cree_le := OLD.cree_le;
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS residence_identifiants_trace ON residence_identifiants;
CREATE TRIGGER residence_identifiants_trace BEFORE INSERT OR UPDATE ON residence_identifiants FOR EACH ROW EXECUTE FUNCTION trace_auteur();
DROP TRIGGER IF EXISTS classements_trace ON classements;
CREATE TRIGGER classements_trace BEFORE INSERT OR UPDATE ON classements FOR EACH ROW EXECUTE FUNCTION trace_auteur();
DROP TRIGGER IF EXISTS groupes_trace ON groupes;
CREATE TRIGGER groupes_trace BEFORE INSERT OR UPDATE ON groupes FOR EACH ROW EXECUTE FUNCTION trace_auteur();

-- Un groupe présent dans le parc d'un utilisateur ne se supprime pas (sinon l'utilisateur perd ses accès sans le voir).
CREATE OR REPLACE FUNCTION garde_groupe_parc() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n integer;
BEGIN
  SELECT count(*) INTO n FROM parcs WHERE groupe_id = OLD.id;
  IF n > 0 THEN
    RAISE EXCEPTION 'Groupe % attribué dans le parc de % utilisateur(s) : retirez-le d’abord dans Administration.', OLD.id, n USING ERRCODE = 'check_violation';
  END IF;
  RETURN OLD;
END
$$;
DROP TRIGGER IF EXISTS groupes_garde_parc ON groupes;
CREATE TRIGGER groupes_garde_parc BEFORE DELETE ON groupes FOR EACH ROW EXECUTE FUNCTION garde_groupe_parc();

-- Classement exclusif : une société dans un seul groupe du classement.
CREATE OR REPLACE FUNCTION controle_classement_exclusif() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE c text; autre text;
BEGIN
  SELECT g.classement_id INTO c FROM groupes g JOIN classements k ON k.id = g.classement_id
   WHERE g.id = NEW.groupe_id AND k.exclusif;
  IF c IS NULL THEN RETURN NEW; END IF;
  SELECT rg.groupe_id INTO autre FROM residence_groupe rg JOIN groupes g ON g.id = rg.groupe_id
   WHERE rg.residence_id = NEW.residence_id AND g.classement_id = c AND rg.groupe_id <> NEW.groupe_id LIMIT 1;
  IF autre IS NOT NULL THEN
    RAISE EXCEPTION 'La société % est déjà dans le groupe % de ce classement (un seul groupe par société).', NEW.residence_id, autre USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS residence_groupe_exclusif ON residence_groupe;
CREATE TRIGGER residence_groupe_exclusif BEFORE INSERT OR UPDATE ON residence_groupe FOR EACH ROW EXECUTE FUNCTION controle_classement_exclusif();

CREATE OR REPLACE FUNCTION controle_groupe_classement() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.classement_id IS NOT NULL AND (TG_OP = 'INSERT' OR NEW.classement_id IS DISTINCT FROM OLD.classement_id)
     AND EXISTS (SELECT 1 FROM classements WHERE id = NEW.classement_id AND exclusif)
     AND EXISTS (SELECT 1 FROM residence_groupe a JOIN residence_groupe b ON b.residence_id = a.residence_id
                   JOIN groupes g ON g.id = b.groupe_id
                  WHERE a.groupe_id = NEW.id AND g.classement_id = NEW.classement_id AND g.id <> NEW.id) THEN
    RAISE EXCEPTION 'Des sociétés de ce groupe sont déjà dans un autre groupe du classement.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS groupes_classement ON groupes;
CREATE TRIGGER groupes_classement BEFORE INSERT OR UPDATE ON groupes FOR EACH ROW EXECUTE FUNCTION controle_groupe_classement();

-- ------------------------------------------------------------------ journal écrit par la base
CREATE OR REPLACE FUNCTION journal_societes() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  avant jsonb := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) ELSE '{}'::jsonb END;
  apres jsonb := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) ELSE '{}'::jsonb END;
  ligne jsonb := CASE WHEN TG_OP = 'DELETE' THEN avant ELSE apres END;
  diff jsonb := '{}'::jsonb; k text; obj text; act text := lower(TG_OP);
BEGIN
  FOR k IN SELECT jsonb_object_keys(avant || apres) LOOP
    IF k NOT IN ('cree_par', 'cree_le', 'modifie_par', 'modifie_le', 'archivee_le', 'archivee_par')
       AND (avant -> k) IS DISTINCT FROM (apres -> k) THEN
      diff := diff || jsonb_build_object(k, jsonb_build_array(avant -> k, apres -> k));
    END IF;
  END LOOP;
  IF TG_OP = 'UPDATE' AND diff = '{}'::jsonb THEN RETURN NEW; END IF;
  obj := CASE TG_TABLE_NAME WHEN 'residences' THEN 'societe' WHEN 'residence_identifiants' THEN 'identifiant'
         WHEN 'classements' THEN 'classement' WHEN 'groupes' THEN 'groupe' ELSE 'appartenance' END;
  IF obj = 'societe' AND TG_OP = 'UPDATE' AND diff ? 'archivee' THEN
    act := CASE WHEN (apres ->> 'archivee')::boolean THEN 'archivage' ELSE 'restauration' END;
  END IF;
  INSERT INTO societes_journal (objet, action, residence_id, groupe_id, detail, par)
  VALUES (obj, act,
          CASE obj WHEN 'societe' THEN ligne ->> 'id' WHEN 'identifiant' THEN ligne ->> 'residence_id'
                   WHEN 'appartenance' THEN ligne ->> 'residence_id' END,
          CASE obj WHEN 'groupe' THEN ligne ->> 'id' WHEN 'appartenance' THEN ligne ->> 'groupe_id' END,
          CASE WHEN TG_OP = 'UPDATE' THEN diff ELSE ligne - 'cree_par' - 'cree_le' - 'modifie_par' - 'modifie_le' END,
          email_courant());
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END
$$;
DROP TRIGGER IF EXISTS residences_journal ON residences;
CREATE TRIGGER residences_journal AFTER INSERT OR UPDATE OR DELETE ON residences FOR EACH ROW EXECUTE FUNCTION journal_societes();
DROP TRIGGER IF EXISTS residence_identifiants_journal ON residence_identifiants;
CREATE TRIGGER residence_identifiants_journal AFTER INSERT OR UPDATE OR DELETE ON residence_identifiants FOR EACH ROW EXECUTE FUNCTION journal_societes();
DROP TRIGGER IF EXISTS classements_journal ON classements;
CREATE TRIGGER classements_journal AFTER INSERT OR UPDATE OR DELETE ON classements FOR EACH ROW EXECUTE FUNCTION journal_societes();
DROP TRIGGER IF EXISTS groupes_journal ON groupes;
CREATE TRIGGER groupes_journal AFTER INSERT OR UPDATE OR DELETE ON groupes FOR EACH ROW EXECUTE FUNCTION journal_societes();
DROP TRIGGER IF EXISTS residence_groupe_journal ON residence_groupe;
CREATE TRIGGER residence_groupe_journal AFTER INSERT OR UPDATE OR DELETE ON residence_groupe FOR EACH ROW EXECUTE FUNCTION journal_societes();

-- ------------------------------------------------------------------ droits
ALTER TABLE residence_identifiants ENABLE ROW LEVEL SECURITY;
ALTER TABLE classements ENABLE ROW LEVEL SECURITY;
ALTER TABLE societes_journal ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS residence_identifiants_lecture ON residence_identifiants;
CREATE POLICY residence_identifiants_lecture ON residence_identifiants FOR SELECT TO authenticated
  USING (voit_residence(residence_id));
DROP POLICY IF EXISTS residence_identifiants_ecriture ON residence_identifiants;
CREATE POLICY residence_identifiants_ecriture ON residence_identifiants FOR ALL TO authenticated
  USING (modifie_residence(residence_id)) WITH CHECK (modifie_residence(residence_id));

DROP POLICY IF EXISTS classements_lecture ON classements;
CREATE POLICY classements_lecture ON classements FOR SELECT TO authenticated
  USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS classements_admin ON classements;
CREATE POLICY classements_admin ON classements FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS societes_journal_lecture ON societes_journal;
CREATE POLICY societes_journal_lecture ON societes_journal FOR SELECT TO authenticated
  USING (est_administrateur() OR (residence_id IS NOT NULL AND voit_residence(residence_id))
         OR (residence_id IS NULL AND groupe_id IS NOT NULL AND voit_groupe(groupe_id)));

REVOKE ALL ON residence_identifiants, classements, societes_journal FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON residence_identifiants, classements TO authenticated;
GRANT SELECT ON societes_journal TO authenticated;
GRANT USAGE, SELECT ON SEQUENCE residence_identifiants_id_seq TO authenticated;

-- ===================== migrations/021_editeur_de_prompt.sql =====================
-- Migration 021 : éditeur de prompt structuré et bibliothèque commune (lot 32, décision 0024).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 020 sans remise à zéro.
--
-- Les prompts restent des missions (missions_claude, lot 25) : même code stable, même versionnement, même lien avec
-- le journal des paquets. Une mission peut maintenant être :
--   format « libre »     : consignes et livrables en texte libre (lot 25) ;
--   format « structure » : champs du prompt (contexte, rôle, règles, périmètre, période, données, hypothèses,
--                          méthode, contrôles, finalité, livrable, forme, destinataires, informations manquantes,
--                          exemple) dans « structure » ; « consignes » garde le prompt assemblé par la page
--                          (référence Python : zenitude/socle/prompt.py), utilisé tel quel dans MISSION.md.
--
-- Bibliothèque commune : toute personne active lit et crée des prompts ; l'auteur ou un administrateur les modifie
-- et les archive ; seul un administrateur supprime. Auteur, date et version posés par la base.
--
-- prompts_utilisations : journal des prompts utilisés (référence PR-000001 citée dans le texte copié), avec le
--                        périmètre, la période et les champs complétés à l'utilisation. Aucun montant.
--                        Ajout : toute personne active, pour des résidences de son parc ; jamais modifié ni supprimé.
--                        Lecture : ses propres utilisations ; administrateur : toutes.

ALTER TABLE missions_claude ADD COLUMN IF NOT EXISTS format text NOT NULL DEFAULT 'libre';
ALTER TABLE missions_claude ADD COLUMN IF NOT EXISTS structure jsonb;
ALTER TABLE missions_claude ADD COLUMN IF NOT EXISTS cree_par text;
ALTER TABLE missions_claude ADD COLUMN IF NOT EXISTS cree_le timestamptz NOT NULL DEFAULT now();
UPDATE missions_claude SET cree_par = modifie_par WHERE cree_par IS NULL;
ALTER TABLE missions_claude DROP CONSTRAINT IF EXISTS missions_claude_format;
ALTER TABLE missions_claude ADD CONSTRAINT missions_claude_format CHECK (
  (format = 'libre' AND structure IS NULL) OR
  (format = 'structure' AND structure IS NOT NULL AND coalesce(jsonb_typeof(structure) = 'object'
   AND jsonb_typeof(structure -> 'sections') = 'object' AND length(structure::text) <= 150000, false)));

ALTER TABLE missions_versions ADD COLUMN IF NOT EXISTS format text NOT NULL DEFAULT 'libre';
ALTER TABLE missions_versions ADD COLUMN IF NOT EXISTS structure jsonb;

-- Missions : auteur posé à la création et figé ; une modification du contenu (champs structurés compris) archive la
-- version précédente.
CREATE OR REPLACE FUNCTION trace_mission_claude() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.id <> OLD.id THEN
      RAISE EXCEPTION 'L''identifiant d''une mission ne change pas.' USING ERRCODE = 'check_violation';
    END IF;
    IF (NEW.titre, NEW.code, NEW.consignes, NEW.livrables, NEW.format, NEW.structure)
       IS DISTINCT FROM (OLD.titre, OLD.code, OLD.consignes, OLD.livrables, OLD.format, OLD.structure) THEN
      INSERT INTO missions_versions (mission_id, version, code, titre, consignes, livrables, format, structure, modifie_par, modifie_le)
      VALUES (OLD.id, OLD.version, OLD.code, OLD.titre, OLD.consignes, OLD.livrables, OLD.format, OLD.structure, OLD.modifie_par, OLD.modifie_le);
      NEW.version := OLD.version + 1;
    ELSE
      NEW.version := OLD.version;
    END IF;
    NEW.cree_par := OLD.cree_par;
    NEW.cree_le := OLD.cree_le;
  ELSE
    NEW.version := 1;
    NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
    NEW.cree_le := now();
  END IF;
  NEW.modifie_par := coalesce(email_courant(), NEW.modifie_par);
  NEW.modifie_le := now();
  RETURN NEW;
END
$$;

-- Droits de la bibliothèque commune (remplacent la règle « administrateur seulement » du lot 25).
DROP POLICY IF EXISTS missions_claude_admin ON missions_claude;
DROP POLICY IF EXISTS missions_claude_ajout ON missions_claude;
CREATE POLICY missions_claude_ajout ON missions_claude FOR INSERT TO authenticated
  WITH CHECK (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS missions_claude_modification ON missions_claude;
CREATE POLICY missions_claude_modification ON missions_claude FOR UPDATE TO authenticated
  USING (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()))
  WITH CHECK (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()));
DROP POLICY IF EXISTS missions_claude_suppression ON missions_claude;
CREATE POLICY missions_claude_suppression ON missions_claude FOR DELETE TO authenticated
  USING (est_administrateur());

CREATE TABLE IF NOT EXISTS prompts_utilisations (
    id              bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    reference       text UNIQUE,
    mission_id      bigint REFERENCES missions_claude(id) ON DELETE SET NULL,
    mission_code    text NOT NULL CHECK (mission_code ~ '^[A-Z0-9_-]{2,40}$'),
    mission_version integer NOT NULL CHECK (mission_version >= 1),
    perimetre       text NOT NULL CHECK (length(perimetre) BETWEEN 1 AND 200),
    dossiers        text[] NOT NULL CHECK (cardinality(dossiers) BETWEEN 1 AND 1000
                                          AND array_to_string(dossiers, ',') ~ '^[A-Z0-9_-]+(,[A-Z0-9_-]+)*$'),
    du              text NOT NULL CHECK (du ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    au              text NOT NULL CHECK (au ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    valeurs         jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(valeurs) = 'object' AND length(valeurs::text) <= 60000),
    paquet          text CHECK (paquet IS NULL OR length(paquet) <= 40),
    cree_par        text,
    cree_le         timestamptz NOT NULL DEFAULT now(),
    CHECK (du <= au)
);
CREATE INDEX IF NOT EXISTS prompts_utilisations_mission ON prompts_utilisations (mission_id);

CREATE OR REPLACE FUNCTION trace_prompt_utilisation() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP <> 'INSERT' THEN
    -- Seule exception : la suppression du prompt détache la ligne (mission_id à NULL, clé étrangère).
    IF NEW.mission_id IS NULL AND OLD.mission_id IS NOT NULL
       AND (to_jsonb(NEW) - 'mission_id') = (to_jsonb(OLD) - 'mission_id') THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Le journal des prompts utilisés ne se modifie pas.' USING ERRCODE = 'check_violation';
  END IF;
  NEW.reference := 'PR-' || lpad(NEW.id::text, 6, '0');
  NEW.cree_par := coalesce(email_courant(), NEW.cree_par);
  NEW.cree_le := now();
  RETURN NEW;
END
$$;
DROP TRIGGER IF EXISTS prompts_utilisations_trace ON prompts_utilisations;
CREATE TRIGGER prompts_utilisations_trace BEFORE INSERT OR UPDATE ON prompts_utilisations
  FOR EACH ROW EXECUTE FUNCTION trace_prompt_utilisation();

ALTER TABLE prompts_utilisations ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS prompts_utilisations_lecture ON prompts_utilisations;
CREATE POLICY prompts_utilisations_lecture ON prompts_utilisations FOR SELECT TO authenticated
  USING (est_administrateur() OR (role_courant() IS NOT NULL AND cree_par = email_courant()));
DROP POLICY IF EXISTS prompts_utilisations_ajout ON prompts_utilisations;
CREATE POLICY prompts_utilisations_ajout ON prompts_utilisations FOR INSERT TO authenticated
  WITH CHECK (role_courant() IS NOT NULL
              AND NOT EXISTS (SELECT 1 FROM unnest(dossiers) AS x(d) WHERE NOT voit_dossier(x.d)));

GRANT SELECT, INSERT, UPDATE, DELETE ON missions_claude TO authenticated;
GRANT SELECT, INSERT ON prompts_utilisations TO authenticated;

-- ===================== migrations/022_loyers.sql =====================
-- Migration 022 : suivi des loyers (lot 39, décision 0031, règles docs/loyers.md).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 021 sans remise à zéro.
--
-- Les montants attendus, comptabilisés et payés ne sont jamais stockés : la page les recalcule à partir des
-- écritures publiées et des loyers de référence (même calcul que zenitude/loyers/calcul.py). La base garde :
--
-- loyers_parametres     : comptes de loyer et de banque, seuils, délai de retard, TVA proposée (une ligne, id 1).
--                         Lecture : toute personne active ; modification : administrateurs.
-- loyers_residences     : réglages propres à une résidence (comptes de loyer, tiers bailleurs, début du suivi).
-- loyers_hypotheses     : hypothèses de loyer d'une résidence (bail initial, tribunal, négocié, budget, autre) et
--                         leur calendrier de paiement (périodicité, terme, décalage, mois de départ, TVA).
-- loyers_paliers        : montant annuel HT d'une hypothèse à partir d'un mois (versions datées).
-- loyers_officiel       : à partir de tel mois, telle hypothèse est le loyer officiel de la résidence.
-- loyers_negociations   : négociations (proposition, montant, date d'effet) ; validation par la fonction
--                         loyers_valider_negociation, qui crée le palier et, au choix, le rend officiel.
-- loyers_suivi          : statut et commentaire des alertes d'écart (clé stable L1 à L4) ; « ignorée » masque.
-- loyers_habilitations  : personnes habilitées aux négociations (président, direction), gérées par les
--                         administrateurs. Elles créent, valident ou refusent les négociations et choisissent
--                         le loyer officiel des résidences de leur parc, quel que soit leur rôle.
-- loyers_journal        : toute création, modification ou suppression, écrite par la base.
--
-- Droits : lecture selon le parc (voit_dossier). Saisie des hypothèses, paliers et commentaires d'alertes :
-- administrateur, collaborateur sur son parc, ou personne habilitée sur son parc. Loyer officiel et décision
-- sur une négociation : administrateur ou personne habilitée. Suppression d'une hypothèse : administrateur.

CREATE TABLE IF NOT EXISTS loyers_parametres (
    id              integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    comptes_charges text[] NOT NULL DEFAULT '{6132}',
    comptes_exclus  text[] NOT NULL DEFAULT '{}',
    comptes_banque  text[] NOT NULL DEFAULT '{512}',
    seuil_pct       numeric(6,2) NOT NULL DEFAULT 1 CHECK (seuil_pct BETWEEN 0 AND 100),
    seuil_montant   bigint NOT NULL DEFAULT 5000 CHECK (seuil_montant >= 0),
    delai_retard    integer NOT NULL DEFAULT 1 CHECK (delai_retard BETWEEN 0 AND 12),
    tva_defaut      numeric(5,2) NOT NULL DEFAULT 0 CHECK (tva_defaut BETWEEN 0 AND 30),
    modifie_par     text,
    modifie_le      timestamptz NOT NULL DEFAULT now(),
    CHECK (cardinality(comptes_charges) BETWEEN 1 AND 20 AND cardinality(comptes_banque) BETWEEN 1 AND 20 AND cardinality(comptes_exclus) <= 20),
    CHECK (array_to_string(comptes_charges, ',') ~ '^[0-9]{1,10}(,[0-9]{1,10})*$'),
    CHECK (array_to_string(comptes_banque, ',') ~ '^[0-9]{1,10}(,[0-9]{1,10})*$'),
    CHECK (cardinality(comptes_exclus) = 0 OR array_to_string(comptes_exclus, ',') ~ '^[0-9]{1,10}(,[0-9]{1,10})*$')
);
INSERT INTO loyers_parametres (id) VALUES (1) ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS loyers_residences (
    dossier         text PRIMARY KEY CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    comptes_charges text[] CHECK (comptes_charges IS NULL OR (cardinality(comptes_charges) BETWEEN 1 AND 20
                                  AND array_to_string(comptes_charges, ',') ~ '^[0-9]{1,10}(,[0-9]{1,10})*$')),
    tiers_bailleurs text[] NOT NULL DEFAULT '{}' CHECK (cardinality(tiers_bailleurs) <= 500),
    debut_suivi     text CHECK (debut_suivi IS NULL OR debut_suivi ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    commentaire     text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    modifie_par     text,
    modifie_le      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS loyers_hypotheses (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier      text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    libelle      text NOT NULL CHECK (length(btrim(libelle)) BETWEEN 1 AND 120),
    type         text NOT NULL CHECK (type IN ('initial', 'tribunal', 'negocie', 'budget', 'autre')),
    periodicite  text NOT NULL DEFAULT 'M' CHECK (periodicite IN ('M', 'T', 'S', 'A')),
    terme        text NOT NULL DEFAULT 'echoir' CHECK (terme IN ('echoir', 'echu')),
    decalage     integer NOT NULL DEFAULT 0 CHECK (decalage BETWEEN -3 AND 12),
    mois_depart  text NOT NULL CHECK (mois_depart ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    taux_tva     numeric(5,2) NOT NULL DEFAULT 0 CHECK (taux_tva BETWEEN 0 AND 30),
    commentaire  text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    archivee     boolean NOT NULL DEFAULT false,
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    modifie_par  text,
    modifie_le   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS loyers_hypotheses_dossier ON loyers_hypotheses (dossier);

CREATE TABLE IF NOT EXISTS loyers_paliers (
    id             bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    hypothese_id   bigint NOT NULL REFERENCES loyers_hypotheses (id) ON DELETE CASCADE,
    dossier        text NOT NULL DEFAULT '',
    mois_effet     text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    montant_annuel bigint NOT NULL CHECK (montant_annuel BETWEEN 0 AND 100000000000),
    motif          text NOT NULL DEFAULT '' CHECK (length(motif) <= 500),
    negociation_id bigint,
    cree_par       text,
    cree_le        timestamptz NOT NULL DEFAULT now(),
    modifie_par    text,
    modifie_le     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (hypothese_id, mois_effet)
);
CREATE INDEX IF NOT EXISTS loyers_paliers_dossier ON loyers_paliers (dossier);

CREATE TABLE IF NOT EXISTS loyers_officiel (
    id           bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier      text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    hypothese_id bigint NOT NULL REFERENCES loyers_hypotheses (id) ON DELETE CASCADE,
    mois_effet   text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    motif        text NOT NULL DEFAULT '' CHECK (length(motif) <= 500),
    cree_par     text,
    cree_le      timestamptz NOT NULL DEFAULT now(),
    UNIQUE (dossier, mois_effet)
);

CREATE TABLE IF NOT EXISTS loyers_negociations (
    id                   bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier              text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    objet                text NOT NULL CHECK (length(btrim(objet)) BETWEEN 1 AND 200),
    hypothese_id         bigint REFERENCES loyers_hypotheses (id) ON DELETE SET NULL,
    montant_annuel       bigint NOT NULL CHECK (montant_annuel BETWEEN 0 AND 100000000000),
    mois_effet           text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    rendre_officielle    boolean NOT NULL DEFAULT true,
    statut               text NOT NULL DEFAULT 'en_cours' CHECK (statut IN ('en_cours', 'validee', 'refusee', 'abandonnee')),
    commentaire          text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    decision_commentaire text NOT NULL DEFAULT '' CHECK (length(decision_commentaire) <= 2000),
    palier_id            bigint,
    cree_par             text,
    cree_le              timestamptz NOT NULL DEFAULT now(),
    modifie_par          text,
    modifie_le           timestamptz NOT NULL DEFAULT now(),
    decide_par           text,
    decide_le            timestamptz
);
CREATE INDEX IF NOT EXISTS loyers_negociations_dossier ON loyers_negociations (dossier);

CREATE TABLE IF NOT EXISTS loyers_suivi (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    cle         text NOT NULL UNIQUE CHECK (length(cle) BETWEEN 5 AND 200 AND cle ~ '^L[1-4]\|[A-Z0-9_-]+\|'),
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    code        text NOT NULL CHECK (code IN ('L1', 'L2', 'L3', 'L4')),
    statut      text NOT NULL DEFAULT 'a_traiter' CHECK (statut IN ('a_traiter', 'explique', 'a_corriger', 'ignore')),
    commentaire text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 2000),
    montant     bigint,
    cree_par    text,
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    CHECK (split_part(cle, '|', 1) = code AND split_part(cle, '|', 2) = dossier)
);
CREATE INDEX IF NOT EXISTS loyers_suivi_dossier ON loyers_suivi (dossier);

CREATE TABLE IF NOT EXISTS loyers_habilitations (
    email    text PRIMARY KEY REFERENCES profils (email) ON DELETE CASCADE,
    cree_par text,
    cree_le  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS loyers_journal (
    id      bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    objet   text NOT NULL,
    cle     text,
    dossier text,
    action  text NOT NULL,
    avant   jsonb,
    apres   jsonb,
    par     text,
    le      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS loyers_journal_dossier ON loyers_journal (dossier);

-- ---------------------------------------------------------------------------------------------- droits
CREATE OR REPLACE FUNCTION negocie_loyers() RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT role_courant() IS NOT NULL AND (est_administrateur()
    OR EXISTS (SELECT 1 FROM loyers_habilitations h WHERE h.email = email_courant()))
$$;

CREATE OR REPLACE FUNCTION saisit_loyers(d text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (coalesce(role_courant() IN ('administrateur', 'collaborateur'), false) AND modifie_dossier(d))
      OR (negocie_loyers() AND voit_dossier(d))
$$;

-- ---------------------------------------------------------------------------------------------- traces
-- Auteur et dates posés par la base (jamais par la page).
CREATE OR REPLACE FUNCTION trace_loyers() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE qui text := email_courant();
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', coalesce(qui, to_jsonb(NEW) ->> 'cree_par'), 'cree_le', now()));
  ELSE
    NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', to_jsonb(OLD) -> 'cree_par', 'cree_le', to_jsonb(OLD) -> 'cree_le'));
  END IF;
  NEW := jsonb_populate_record(NEW, jsonb_build_object('modifie_par', coalesce(qui, to_jsonb(NEW) ->> 'modifie_par'), 'modifie_le', now()));
  RETURN NEW;
END
$$;

-- Un palier porte la résidence de son hypothèse (pour les droits) ; il ne change jamais d'hypothèse.
CREATE OR REPLACE FUNCTION controle_loyers_palier() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF TG_OP = 'UPDATE' AND NEW.hypothese_id <> OLD.hypothese_id THEN
    RAISE EXCEPTION 'Un palier ne change pas d’hypothèse.' USING ERRCODE = 'check_violation';
  END IF;
  SELECT dossier INTO NEW.dossier FROM loyers_hypotheses WHERE id = NEW.hypothese_id;
  RETURN NEW;
END
$$;

-- Une hypothèse ne change pas de résidence ; le loyer officiel désigne une hypothèse de la même résidence.
CREATE OR REPLACE FUNCTION controle_loyers_hypothese() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.dossier <> OLD.dossier THEN
    RAISE EXCEPTION 'Une hypothèse ne change pas de résidence.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;
CREATE OR REPLACE FUNCTION controle_loyers_officiel() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM loyers_hypotheses WHERE id = NEW.hypothese_id AND dossier = NEW.dossier) THEN
    RAISE EXCEPTION 'Le loyer officiel doit être une hypothèse de la même résidence.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

-- Négociations : une validation passe par loyers_valider_negociation ; une décision est définitive ;
-- seule une personne habilitée refuse ; l'auteur peut abandonner sa proposition.
CREATE OR REPLACE FUNCTION controle_loyers_negociation() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE par_fonction boolean := coalesce(current_setting('zen.loyers_validation', true), '') = '1';
BEGIN
  IF par_fonction THEN RETURN NEW; END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.statut <> 'en_cours' OR NEW.palier_id IS NOT NULL THEN
      RAISE EXCEPTION 'Une négociation se crée en cours.' USING ERRCODE = 'check_violation';
    END IF;
    NEW.decide_par := NULL; NEW.decide_le := NULL;
    RETURN NEW;
  END IF;
  IF OLD.statut <> 'en_cours' THEN
    RAISE EXCEPTION 'Négociation déjà décidée : elle ne se modifie plus.' USING ERRCODE = 'check_violation';
  END IF;
  IF NEW.dossier <> OLD.dossier OR NEW.palier_id IS DISTINCT FROM OLD.palier_id THEN
    RAISE EXCEPTION 'La résidence et le palier d’une négociation ne se modifient pas.' USING ERRCODE = 'check_violation';
  END IF;
  IF NEW.statut = 'validee' THEN
    RAISE EXCEPTION 'Une négociation se valide avec la fonction loyers_valider_negociation.' USING ERRCODE = 'check_violation';
  END IF;
  IF NEW.statut = 'refusee' AND NOT negocie_loyers() THEN
    RAISE EXCEPTION 'Seule une personne habilitée refuse une négociation.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF NEW.statut <> 'en_cours' THEN NEW.decide_par := email_courant(); NEW.decide_le := now(); END IF;
  RETURN NEW;
END
$$;

-- Suivi d'alerte : la clé, la résidence et le code ne changent jamais.
CREATE OR REPLACE FUNCTION controle_loyers_suivi() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF (NEW.cle, NEW.dossier, NEW.code) IS DISTINCT FROM (OLD.cle, OLD.dossier, OLD.code) THEN
    RAISE EXCEPTION 'Seuls le statut, le commentaire et le montant d’une alerte se modifient.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION journal_loyers() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE o jsonb := CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END;
        n jsonb := CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END;
        x jsonb := coalesce(n, o);
BEGIN
  IF TG_OP = 'UPDATE' AND (o - 'modifie_le' - 'modifie_par') = (n - 'modifie_le' - 'modifie_par') THEN RETURN NULL; END IF;
  INSERT INTO loyers_journal (objet, cle, dossier, action, avant, apres, par)
  VALUES (TG_TABLE_NAME, coalesce(x ->> 'id', x ->> 'dossier', x ->> 'email'), nullif(x ->> 'dossier', ''),
          lower(TG_OP), o, n, email_courant());
  RETURN NULL;
END
$$;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['loyers_parametres', 'loyers_residences', 'loyers_hypotheses', 'loyers_paliers', 'loyers_negociations', 'loyers_suivi'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_trace', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION trace_loyers()', t || '_trace', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['loyers_officiel', 'loyers_habilitations'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_trace', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION trace_loyers()', t || '_trace', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['loyers_parametres', 'loyers_residences', 'loyers_hypotheses', 'loyers_paliers', 'loyers_officiel',
                           'loyers_negociations', 'loyers_suivi', 'loyers_habilitations'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_journal', t);
    EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION journal_loyers()', t || '_journal', t);
  END LOOP;
END
$$;
DROP TRIGGER IF EXISTS loyers_paliers_controle ON loyers_paliers;
CREATE TRIGGER loyers_paliers_controle BEFORE INSERT OR UPDATE ON loyers_paliers FOR EACH ROW EXECUTE FUNCTION controle_loyers_palier();
DROP TRIGGER IF EXISTS loyers_hypotheses_controle ON loyers_hypotheses;
CREATE TRIGGER loyers_hypotheses_controle BEFORE UPDATE ON loyers_hypotheses FOR EACH ROW EXECUTE FUNCTION controle_loyers_hypothese();
DROP TRIGGER IF EXISTS loyers_officiel_controle ON loyers_officiel;
CREATE TRIGGER loyers_officiel_controle BEFORE INSERT OR UPDATE ON loyers_officiel FOR EACH ROW EXECUTE FUNCTION controle_loyers_officiel();
DROP TRIGGER IF EXISTS loyers_negociations_controle ON loyers_negociations;
CREATE TRIGGER loyers_negociations_controle BEFORE INSERT OR UPDATE ON loyers_negociations FOR EACH ROW EXECUTE FUNCTION controle_loyers_negociation();
DROP TRIGGER IF EXISTS loyers_suivi_controle ON loyers_suivi;
CREATE TRIGGER loyers_suivi_controle BEFORE UPDATE ON loyers_suivi FOR EACH ROW EXECUTE FUNCTION controle_loyers_suivi();

-- ---------------------------------------------------------------------------------------------- validation
-- Valide une négociation en cours : crée (ou remplace) le palier du mois d'effet dans l'hypothèse choisie, ou
-- dans une nouvelle hypothèse « Loyer négocié » (calendrier repris de l'hypothèse officielle à cette date), et,
-- si demandé, la rend officielle à partir du mois d'effet. Tout ou rien. Renvoie l'identifiant du palier.
CREATE OR REPLACE FUNCTION loyers_valider_negociation(p_id bigint, p_hypothese bigint DEFAULT NULL,
                                                      p_officielle boolean DEFAULT NULL, p_commentaire text DEFAULT '')
RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE n loyers_negociations; h_id bigint; ref loyers_hypotheses; pal bigint; off boolean;
BEGIN
  SELECT * INTO n FROM loyers_negociations WHERE id = p_id FOR UPDATE;
  IF NOT FOUND OR NOT voit_dossier(n.dossier) THEN
    RAISE EXCEPTION 'Négociation introuvable.' USING ERRCODE = 'no_data_found';
  END IF;
  IF NOT negocie_loyers() THEN
    RAISE EXCEPTION 'Seule une personne habilitée valide une négociation.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF n.statut <> 'en_cours' THEN
    RAISE EXCEPTION 'Négociation déjà décidée.' USING ERRCODE = 'check_violation';
  END IF;
  h_id := coalesce(p_hypothese, n.hypothese_id);
  off := coalesce(p_officielle, n.rendre_officielle);
  IF h_id IS NULL THEN
    SELECT h.* INTO ref FROM loyers_officiel o JOIN loyers_hypotheses h ON h.id = o.hypothese_id
     WHERE o.dossier = n.dossier AND o.mois_effet <= n.mois_effet ORDER BY o.mois_effet DESC, o.id DESC LIMIT 1;
    INSERT INTO loyers_hypotheses (dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire)
    VALUES (n.dossier, 'Loyer négocié', 'negocie', coalesce(ref.periodicite, 'M'), coalesce(ref.terme, 'echoir'),
            coalesce(ref.decalage, 0), coalesce(ref.mois_depart, n.mois_effet),
            coalesce(ref.taux_tva, (SELECT tva_defaut FROM loyers_parametres WHERE id = 1), 0),
            'Créée par la négociation ' || n.id)
    RETURNING id INTO h_id;
  ELSIF NOT EXISTS (SELECT 1 FROM loyers_hypotheses WHERE id = h_id AND dossier = n.dossier) THEN
    RAISE EXCEPTION 'L’hypothèse choisie n’est pas une hypothèse de cette résidence.' USING ERRCODE = 'check_violation';
  END IF;
  INSERT INTO loyers_paliers (hypothese_id, mois_effet, montant_annuel, motif, negociation_id)
  VALUES (h_id, n.mois_effet, n.montant_annuel, left('Négociation : ' || n.objet, 500), n.id)
  ON CONFLICT (hypothese_id, mois_effet) DO UPDATE SET montant_annuel = EXCLUDED.montant_annuel, motif = EXCLUDED.motif,
    negociation_id = EXCLUDED.negociation_id
  RETURNING id INTO pal;
  IF off THEN
    INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif)
    VALUES (n.dossier, h_id, n.mois_effet, left('Négociation validée : ' || n.objet, 500))
    ON CONFLICT (dossier, mois_effet) DO UPDATE SET hypothese_id = EXCLUDED.hypothese_id, motif = EXCLUDED.motif;
  END IF;
  PERFORM set_config('zen.loyers_validation', '1', true);
  UPDATE loyers_negociations SET statut = 'validee', hypothese_id = h_id, rendre_officielle = off, palier_id = pal,
         decision_commentaire = left(coalesce(p_commentaire, ''), 2000), decide_par = email_courant(), decide_le = now()
   WHERE id = n.id;
  PERFORM set_config('zen.loyers_validation', '', true);
  RETURN pal;
END
$$;

-- ---------------------------------------------------------------------------------------------- règles par ligne
ALTER TABLE loyers_parametres    ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_residences    ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_hypotheses    ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_paliers       ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_officiel      ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_negociations  ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_suivi         ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_habilitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE loyers_journal       ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS loyers_parametres_lecture ON loyers_parametres;
CREATE POLICY loyers_parametres_lecture ON loyers_parametres FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS loyers_parametres_admin ON loyers_parametres;
CREATE POLICY loyers_parametres_admin ON loyers_parametres FOR UPDATE TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS loyers_residences_lecture ON loyers_residences;
CREATE POLICY loyers_residences_lecture ON loyers_residences FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_residences_admin ON loyers_residences;
CREATE POLICY loyers_residences_admin ON loyers_residences FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS loyers_hypotheses_lecture ON loyers_hypotheses;
CREATE POLICY loyers_hypotheses_lecture ON loyers_hypotheses FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_hypotheses_ajout ON loyers_hypotheses;
CREATE POLICY loyers_hypotheses_ajout ON loyers_hypotheses FOR INSERT TO authenticated WITH CHECK (saisit_loyers(dossier));
DROP POLICY IF EXISTS loyers_hypotheses_modif ON loyers_hypotheses;
CREATE POLICY loyers_hypotheses_modif ON loyers_hypotheses FOR UPDATE TO authenticated
  USING (saisit_loyers(dossier)) WITH CHECK (saisit_loyers(dossier));
DROP POLICY IF EXISTS loyers_hypotheses_suppr ON loyers_hypotheses;
CREATE POLICY loyers_hypotheses_suppr ON loyers_hypotheses FOR DELETE TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS loyers_paliers_lecture ON loyers_paliers;
CREATE POLICY loyers_paliers_lecture ON loyers_paliers FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_paliers_ecriture ON loyers_paliers;
CREATE POLICY loyers_paliers_ecriture ON loyers_paliers FOR ALL TO authenticated
  USING (saisit_loyers(dossier)) WITH CHECK (saisit_loyers(dossier));

DROP POLICY IF EXISTS loyers_officiel_lecture ON loyers_officiel;
CREATE POLICY loyers_officiel_lecture ON loyers_officiel FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_officiel_ecriture ON loyers_officiel;
CREATE POLICY loyers_officiel_ecriture ON loyers_officiel FOR ALL TO authenticated
  USING (negocie_loyers() AND voit_dossier(dossier)) WITH CHECK (negocie_loyers() AND voit_dossier(dossier));

DROP POLICY IF EXISTS loyers_negociations_lecture ON loyers_negociations;
CREATE POLICY loyers_negociations_lecture ON loyers_negociations FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_negociations_ajout ON loyers_negociations;
CREATE POLICY loyers_negociations_ajout ON loyers_negociations FOR INSERT TO authenticated WITH CHECK (saisit_loyers(dossier));
DROP POLICY IF EXISTS loyers_negociations_modif ON loyers_negociations;
CREATE POLICY loyers_negociations_modif ON loyers_negociations FOR UPDATE TO authenticated
  USING ((negocie_loyers() AND voit_dossier(dossier)) OR (cree_par = email_courant() AND saisit_loyers(dossier)))
  WITH CHECK ((negocie_loyers() AND voit_dossier(dossier)) OR (cree_par = email_courant() AND saisit_loyers(dossier)));
DROP POLICY IF EXISTS loyers_negociations_suppr ON loyers_negociations;
CREATE POLICY loyers_negociations_suppr ON loyers_negociations FOR DELETE TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS loyers_suivi_lecture ON loyers_suivi;
CREATE POLICY loyers_suivi_lecture ON loyers_suivi FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS loyers_suivi_ajout ON loyers_suivi;
CREATE POLICY loyers_suivi_ajout ON loyers_suivi FOR INSERT TO authenticated WITH CHECK (saisit_loyers(dossier));
DROP POLICY IF EXISTS loyers_suivi_modif ON loyers_suivi;
CREATE POLICY loyers_suivi_modif ON loyers_suivi FOR UPDATE TO authenticated
  USING (saisit_loyers(dossier)) WITH CHECK (saisit_loyers(dossier));
DROP POLICY IF EXISTS loyers_suivi_suppr ON loyers_suivi;
CREATE POLICY loyers_suivi_suppr ON loyers_suivi FOR DELETE TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS loyers_habilitations_lecture ON loyers_habilitations;
CREATE POLICY loyers_habilitations_lecture ON loyers_habilitations FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS loyers_habilitations_admin ON loyers_habilitations;
CREATE POLICY loyers_habilitations_admin ON loyers_habilitations FOR ALL TO authenticated
  USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS loyers_journal_lecture ON loyers_journal;
CREATE POLICY loyers_journal_lecture ON loyers_journal FOR SELECT TO authenticated
  USING (CASE WHEN dossier IS NULL THEN role_courant() IS NOT NULL ELSE voit_dossier(dossier) END);

REVOKE ALL ON loyers_parametres, loyers_residences, loyers_hypotheses, loyers_paliers, loyers_officiel,
              loyers_negociations, loyers_suivi, loyers_habilitations, loyers_journal FROM anon;
REVOKE ALL ON FUNCTION loyers_valider_negociation(bigint, bigint, boolean, text) FROM PUBLIC, anon;
GRANT SELECT, UPDATE ON loyers_parametres TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON loyers_residences, loyers_hypotheses, loyers_paliers, loyers_officiel,
      loyers_negociations, loyers_suivi, loyers_habilitations TO authenticated;
GRANT SELECT ON loyers_journal TO authenticated;
GRANT EXECUTE ON FUNCTION loyers_valider_negociation(bigint, bigint, boolean, text) TO authenticated;

-- ===================== migrations/023_import_loyers.sql =====================
-- Migration 023 : import Excel des loyers (lot 40, décision 0032). Rejouable ; s'ajoute à la migration 022.
--
-- loyers_importer(p jsonb) applique en une seule transaction ce que la page a contrôlé dans le fichier :
--   p.hypotheses : [{cle, id (hypothèse existante ou null), modifier (bool), dossier, libelle, type, periodicite, terme,
--                    decalage, mois_depart, taux_tva}]
--   p.paliers    : [{cle_hyp, mois_effet, montant_annuel (centimes), motif}]   (ajout, ou remplacement du même mois)
--   p.officiels  : [{cle_hyp, dossier, mois_effet, motif}]                       (ajout, ou remplacement du même mois)
-- Elle s'exécute avec les droits de la personne connectée (SECURITY INVOKER) : les règles par ligne de la migration 022
-- s'appliquent (saisie sur son parc ; loyer officiel réservé aux personnes habilitées). Une seule ligne refusée annule
-- tout l'import. Rien n'est supprimé. Le journal est écrit par les déclencheurs de la migration 022.

CREATE OR REPLACE FUNCTION loyers_importer(p jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE h jsonb; q jsonb; o jsonb; ids jsonb := '{}'::jsonb; nid bigint; n_h int := 0; n_p int := 0; n_o int := 0;
BEGIN
  IF role_courant() IS NULL THEN
    RAISE EXCEPTION 'Accès refusé.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF jsonb_typeof(p) <> 'object' OR octet_length(p::text) > 5000000 THEN
    RAISE EXCEPTION 'Import : contenu invalide ou trop volumineux.' USING ERRCODE = 'check_violation';
  END IF;
  FOR h IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'hypotheses', '[]'::jsonb)) LOOP
    IF nullif(h ->> 'id', '') IS NOT NULL THEN
      nid := (h ->> 'id')::bigint;
      IF coalesce((h ->> 'modifier')::boolean, false) THEN
        UPDATE loyers_hypotheses SET libelle = h ->> 'libelle', type = h ->> 'type', periodicite = h ->> 'periodicite',
               terme = h ->> 'terme', decalage = (h ->> 'decalage')::int, mois_depart = h ->> 'mois_depart',
               taux_tva = (h ->> 'taux_tva')::numeric
         WHERE id = nid AND dossier = h ->> 'dossier';
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Hypothèse « % » : modification refusée (droits ou hypothèse supprimée).', h ->> 'libelle' USING ERRCODE = 'insufficient_privilege';
        END IF;
        n_h := n_h + 1;
      ELSIF NOT EXISTS (SELECT 1 FROM loyers_hypotheses WHERE id = nid AND dossier = h ->> 'dossier') THEN
        RAISE EXCEPTION 'Hypothèse « % » introuvable.', h ->> 'libelle' USING ERRCODE = 'no_data_found';
      END IF;
    ELSE
      INSERT INTO loyers_hypotheses (dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire)
      VALUES (h ->> 'dossier', h ->> 'libelle', h ->> 'type', h ->> 'periodicite', h ->> 'terme', (h ->> 'decalage')::int,
              h ->> 'mois_depart', (h ->> 'taux_tva')::numeric, 'Import Excel')
      RETURNING id INTO nid;
      n_h := n_h + 1;
    END IF;
    ids := ids || jsonb_build_object(h ->> 'cle', nid);
  END LOOP;
  FOR q IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'paliers', '[]'::jsonb)) LOOP
    IF NOT ids ? (q ->> 'cle_hyp') THEN
      RAISE EXCEPTION 'Montant daté sans hypothèse (%).', q ->> 'cle_hyp' USING ERRCODE = 'check_violation';
    END IF;
    INSERT INTO loyers_paliers (hypothese_id, mois_effet, montant_annuel, motif)
    VALUES ((ids ->> (q ->> 'cle_hyp'))::bigint, q ->> 'mois_effet', (q ->> 'montant_annuel')::bigint, coalesce(q ->> 'motif', ''))
    ON CONFLICT (hypothese_id, mois_effet) DO UPDATE SET montant_annuel = EXCLUDED.montant_annuel, motif = EXCLUDED.motif;
    n_p := n_p + 1;
  END LOOP;
  FOR o IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'officiels', '[]'::jsonb)) LOOP
    IF NOT ids ? (o ->> 'cle_hyp') THEN
      RAISE EXCEPTION 'Loyer officiel sans hypothèse (%).', o ->> 'cle_hyp' USING ERRCODE = 'check_violation';
    END IF;
    IF NOT negocie_loyers() THEN
      RAISE EXCEPTION 'Seule une personne habilitée change le loyer officiel.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif)
    VALUES (o ->> 'dossier', (ids ->> (o ->> 'cle_hyp'))::bigint, o ->> 'mois_effet', coalesce(nullif(o ->> 'motif', ''), 'Import Excel'))
    ON CONFLICT (dossier, mois_effet) DO UPDATE SET hypothese_id = EXCLUDED.hypothese_id, motif = EXCLUDED.motif;
    n_o := n_o + 1;
  END LOOP;
  RETURN jsonb_build_object('hypotheses', n_h, 'paliers', n_p, 'officiels', n_o);
END
$$;

REVOKE ALL ON FUNCTION loyers_importer(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION loyers_importer(jsonb) TO authenticated;

-- ===================== migrations/024_budget.sql =====================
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

-- ===================== migrations/025_lots.sql =====================
-- Migration 025 : lots des résidences (lot 43, décision 0035, règles docs/lots.md).
-- SQL standard PostgreSQL, rejouable. S'ajoute aux migrations 001 à 024 sans remise à zéro.
--
-- lots_typologies : liste des typologies (studio, T1…), créée et modifiée par les administrateurs. Un code
--                   ne change jamais ; une typologie se désactive (jamais supprimée si elle a servi).
-- lots_motifs     : motifs de fermeture ou de sortie de gestion (travaux, fin de bail…), statuts autorisés,
--                   gérés par les administrateurs, désactivables.
-- lots_situations : à partir d'un mois (mois d'effet), parc complet de lots d'une résidence : lignes
--                   [typologie, statut (gestion, ferme, hors_gestion), motif, nombre]. Une situation par
--                   résidence et par mois d'effet ; elle vaut jusqu'à la situation suivante.
-- lots_journal    : toute création, modification ou suppression, écrite par la base.
--
-- Droits : lecture selon le parc (voit_dossier) ; listes lisibles par toute personne active.
-- Saisie des situations : administrateur ou collaborateur sur son parc (modifie_dossier). Suppression :
-- administrateur. Listes : administrateurs.

CREATE TABLE IF NOT EXISTS lots_typologies (
    code        text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_-]{1,20}$'),
    libelle     text NOT NULL CHECK (length(btrim(libelle)) BETWEEN 1 AND 60),
    ordre       integer NOT NULL DEFAULT 100 CHECK (ordre BETWEEN 0 AND 10000),
    actif       boolean NOT NULL DEFAULT true,
    cree_par    text,
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS lots_motifs (
    code        text PRIMARY KEY CHECK (code ~ '^[A-Z0-9_-]{1,20}$'),
    libelle     text NOT NULL CHECK (length(btrim(libelle)) BETWEEN 1 AND 60),
    statuts     text[] NOT NULL DEFAULT '{ferme,hors_gestion}'
                CHECK (cardinality(statuts) BETWEEN 1 AND 2 AND statuts <@ ARRAY['ferme', 'hors_gestion']::text[]),
    ordre       integer NOT NULL DEFAULT 100 CHECK (ordre BETWEEN 0 AND 10000),
    actif       boolean NOT NULL DEFAULT true,
    cree_par    text,
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now()
);

INSERT INTO lots_typologies (code, libelle, ordre) VALUES
  ('CHAMBRE', 'Chambre', 1), ('STUDIO', 'Studio', 2), ('T1', 'T1', 3), ('T2', 'T2', 4), ('T3', 'T3', 5), ('T4P', 'T4 et plus', 6)
ON CONFLICT (code) DO NOTHING;
INSERT INTO lots_motifs (code, libelle, statuts, ordre) VALUES
  ('TRAVAUX', 'Travaux', '{ferme,hors_gestion}', 1), ('FIN_BAIL', 'Fin de bail', '{ferme,hors_gestion}', 2)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS lots_situations (
    id          bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    dossier     text NOT NULL CHECK (dossier ~ '^[A-Z0-9_-]+$'),
    mois_effet  text NOT NULL CHECK (mois_effet ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'),
    lignes      jsonb NOT NULL DEFAULT '[]'::jsonb CHECK (jsonb_typeof(lignes) = 'array' AND jsonb_array_length(lignes) <= 200),
    commentaire text NOT NULL DEFAULT '' CHECK (length(commentaire) <= 1000),
    cree_par    text,
    cree_le     timestamptz NOT NULL DEFAULT now(),
    modifie_par text,
    modifie_le  timestamptz NOT NULL DEFAULT now(),
    UNIQUE (dossier, mois_effet)
);
CREATE INDEX IF NOT EXISTS lots_situations_dossier ON lots_situations (dossier);

CREATE TABLE IF NOT EXISTS lots_journal (
    id      bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    objet   text NOT NULL,
    cle     text,
    dossier text,
    action  text NOT NULL,
    avant   jsonb,
    apres   jsonb,
    par     text,
    le      timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS lots_journal_dossier ON lots_journal (dossier);

-- ---------------------------------------------------------------------------------------------- contrôles
-- Mêmes règles que zenitude/lots/calcul.py (controler) : typologie active, statut connu, motif autorisé pour
-- le statut (jamais pour « en gestion »), nombre entier de 1 à 100 000, pas deux lignes identiques.
CREATE OR REPLACE FUNCTION controle_lots_situation() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE l jsonb; t text; s text; m text; n jsonb; vus text[] := '{}'; cle text; i int := 0;
BEGIN
  FOR l IN SELECT * FROM jsonb_array_elements(NEW.lignes) LOOP
    i := i + 1;
    IF jsonb_typeof(l) <> 'object' THEN RAISE EXCEPTION 'Ligne % : format invalide.', i USING ERRCODE = 'check_violation'; END IF;
    t := l ->> 'typologie'; s := l ->> 'statut'; m := nullif(l ->> 'motif', ''); n := l -> 'nombre';
    IF NOT EXISTS (SELECT 1 FROM lots_typologies x WHERE x.code = t AND x.actif) THEN
      RAISE EXCEPTION 'Ligne % : typologie inconnue ou inactive (%).', i, t USING ERRCODE = 'check_violation'; END IF;
    IF s IS NULL OR s NOT IN ('gestion', 'ferme', 'hors_gestion') THEN
      RAISE EXCEPTION 'Ligne % : statut inconnu (%).', i, s USING ERRCODE = 'check_violation'; END IF;
    IF m IS NOT NULL AND (s = 'gestion' OR NOT EXISTS (SELECT 1 FROM lots_motifs x WHERE x.code = m AND x.actif AND s = ANY (x.statuts))) THEN
      RAISE EXCEPTION 'Ligne % : motif inconnu ou non prévu pour ce statut (%).', i, m USING ERRCODE = 'check_violation'; END IF;
    IF n IS NULL OR jsonb_typeof(n) <> 'number' OR (n::text)::numeric <> trunc((n::text)::numeric)
       OR (n::text)::numeric < 1 OR (n::text)::numeric > 100000 THEN
      RAISE EXCEPTION 'Ligne % : nombre de lots entier entre 1 et 100000.', i USING ERRCODE = 'check_violation'; END IF;
    cle := t || '|' || s || '|' || coalesce(m, '');
    IF cle = ANY (vus) THEN RAISE EXCEPTION 'Ligne % : ligne en double.', i USING ERRCODE = 'check_violation'; END IF;
    vus := vus || cle;
  END LOOP;
  IF TG_OP = 'UPDATE' AND NEW.dossier <> OLD.dossier THEN
    RAISE EXCEPTION 'Une situation ne change pas de résidence.' USING ERRCODE = 'check_violation';
  END IF;
  RETURN NEW;
END
$$;

-- Un code de liste ne change jamais (les situations y renvoient).
CREATE OR REPLACE FUNCTION controle_lots_liste() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.code <> OLD.code THEN RAISE EXCEPTION 'Le code ne se modifie pas : désactivez-le et créez-en un autre.' USING ERRCODE = 'check_violation'; END IF;
  RETURN NEW;
END
$$;

-- ---------------------------------------------------------------------------------------------- traces
CREATE OR REPLACE FUNCTION trace_lots() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE qui text := email_courant();
BEGIN
  IF TG_OP = 'INSERT' THEN
    NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', coalesce(qui, to_jsonb(NEW) ->> 'cree_par'), 'cree_le', now()));
  ELSE
    NEW := jsonb_populate_record(NEW, jsonb_build_object('cree_par', to_jsonb(OLD) -> 'cree_par', 'cree_le', to_jsonb(OLD) -> 'cree_le'));
  END IF;
  NEW := jsonb_populate_record(NEW, jsonb_build_object('modifie_par', coalesce(qui, to_jsonb(NEW) ->> 'modifie_par'), 'modifie_le', now()));
  RETURN NEW;
END
$$;

CREATE OR REPLACE FUNCTION journal_lots() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE o jsonb := CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END;
        n jsonb := CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE to_jsonb(NEW) END;
        x jsonb := coalesce(n, o);
BEGIN
  IF TG_OP = 'UPDATE' AND (o - 'modifie_le' - 'modifie_par') = (n - 'modifie_le' - 'modifie_par') THEN RETURN NULL; END IF;
  INSERT INTO lots_journal (objet, cle, dossier, action, avant, apres, par)
  VALUES (TG_TABLE_NAME, coalesce(x ->> 'id', x ->> 'code'), nullif(x ->> 'dossier', ''), lower(TG_OP), o, n, email_courant());
  RETURN NULL;
END
$$;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['lots_typologies', 'lots_motifs', 'lots_situations'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_trace', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE INSERT OR UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION trace_lots()', t || '_trace', t);
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_journal', t);
    EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON %I FOR EACH ROW EXECUTE FUNCTION journal_lots()', t || '_journal', t);
  END LOOP;
  FOREACH t IN ARRAY ARRAY['lots_typologies', 'lots_motifs'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS %I ON %I', t || '_code', t);
    EXECUTE format('CREATE TRIGGER %I BEFORE UPDATE ON %I FOR EACH ROW EXECUTE FUNCTION controle_lots_liste()', t || '_code', t);
  END LOOP;
END
$$;
DROP TRIGGER IF EXISTS lots_situations_controle ON lots_situations;
CREATE TRIGGER lots_situations_controle BEFORE INSERT OR UPDATE ON lots_situations FOR EACH ROW EXECUTE FUNCTION controle_lots_situation();

-- ---------------------------------------------------------------------------------------------- droits
ALTER TABLE lots_typologies ENABLE ROW LEVEL SECURITY;
ALTER TABLE lots_motifs     ENABLE ROW LEVEL SECURITY;
ALTER TABLE lots_situations ENABLE ROW LEVEL SECURITY;
ALTER TABLE lots_journal    ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS lots_typologies_lecture ON lots_typologies;
CREATE POLICY lots_typologies_lecture ON lots_typologies FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS lots_typologies_ajout ON lots_typologies;
CREATE POLICY lots_typologies_ajout ON lots_typologies FOR INSERT TO authenticated WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS lots_typologies_modif ON lots_typologies;
CREATE POLICY lots_typologies_modif ON lots_typologies FOR UPDATE TO authenticated USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS lots_motifs_lecture ON lots_motifs;
CREATE POLICY lots_motifs_lecture ON lots_motifs FOR SELECT TO authenticated USING (role_courant() IS NOT NULL);
DROP POLICY IF EXISTS lots_motifs_ajout ON lots_motifs;
CREATE POLICY lots_motifs_ajout ON lots_motifs FOR INSERT TO authenticated WITH CHECK (est_administrateur());
DROP POLICY IF EXISTS lots_motifs_modif ON lots_motifs;
CREATE POLICY lots_motifs_modif ON lots_motifs FOR UPDATE TO authenticated USING (est_administrateur()) WITH CHECK (est_administrateur());

DROP POLICY IF EXISTS lots_situations_lecture ON lots_situations;
CREATE POLICY lots_situations_lecture ON lots_situations FOR SELECT TO authenticated USING (voit_dossier(dossier));
DROP POLICY IF EXISTS lots_situations_ajout ON lots_situations;
CREATE POLICY lots_situations_ajout ON lots_situations FOR INSERT TO authenticated
  WITH CHECK (coalesce(role_courant() IN ('administrateur', 'collaborateur'), false) AND modifie_dossier(dossier));
DROP POLICY IF EXISTS lots_situations_modif ON lots_situations;
CREATE POLICY lots_situations_modif ON lots_situations FOR UPDATE TO authenticated
  USING (coalesce(role_courant() IN ('administrateur', 'collaborateur'), false) AND modifie_dossier(dossier))
  WITH CHECK (coalesce(role_courant() IN ('administrateur', 'collaborateur'), false) AND modifie_dossier(dossier));
DROP POLICY IF EXISTS lots_situations_suppr ON lots_situations;
CREATE POLICY lots_situations_suppr ON lots_situations FOR DELETE TO authenticated USING (est_administrateur());

DROP POLICY IF EXISTS lots_journal_lecture ON lots_journal;
CREATE POLICY lots_journal_lecture ON lots_journal FOR SELECT TO authenticated
  USING (CASE WHEN dossier IS NULL THEN role_courant() IS NOT NULL ELSE voit_dossier(dossier) END);

REVOKE ALL ON lots_typologies, lots_motifs, lots_situations, lots_journal FROM anon;
GRANT SELECT, INSERT, UPDATE ON lots_typologies, lots_motifs TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON lots_situations TO authenticated;
GRANT SELECT ON lots_journal TO authenticated;

-- ===================== migrations/026_historique_fec.sql =====================
-- Migration 026 : historique repris par FEC (lot 44, décision 0036). SQL standard PostgreSQL, rejouable.
-- S'ajoute aux migrations 001 à 025 sans remise à zéro.
--
-- Une société arrivée dans Pennylane en 2025 a souvent des exercices antérieurs dans un autre logiciel. Ils sont
-- repris par leur fichier des écritures comptables (FEC), le format normalisé que tout logiciel exporte.
--
-- historique_fec          : un dépôt = un exercice d'une société (dates confirmées par l'administrateur), le nom du
--                           fichier, son empreinte SHA-256 et un résumé sans montant (lignes, écritures, contrôles).
--                           Lecture selon le parc ; dépôt et retrait : administrateurs, par les fonctions ci-dessous.
--                           Un dépôt n'est jamais modifié : un nouveau fichier pour le même exercice retire l'ancien
--                           (statut « retiré », qui et quand), l'historique des dépôts reste lisible.
-- historique_fec_morceaux : le fichier d'origine, compressé (gzip) puis découpé en morceaux de texte. Aucun accès
--                           depuis la page en lecture : seul GitHub Actions le lit (clé secrète) pour le calcul.
-- Phase test (invariant 8) : dépôt refusé sur une société marquée réelle (residences.fictif = false).

CREATE TABLE IF NOT EXISTS historique_fec (
    id             bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    residence_id   text NOT NULL REFERENCES residences(id) ON UPDATE CASCADE ON DELETE CASCADE,
    exercice_debut date NOT NULL,
    exercice_fin   date NOT NULL,
    nom_fichier    text NOT NULL CHECK (length(nom_fichier) BETWEEN 1 AND 200),
    empreinte      text NOT NULL CHECK (empreinte ~ '^[0-9a-f]{64}$'),
    taille         bigint NOT NULL CHECK (taille > 0),
    morceaux       integer NOT NULL CHECK (morceaux BETWEEN 1 AND 200),
    resume         jsonb NOT NULL DEFAULT '{}'::jsonb,
    statut         text NOT NULL DEFAULT 'actif' CHECK (statut IN ('actif', 'retiré')),
    depose_par     text,
    depose_le      timestamptz NOT NULL DEFAULT now(),
    retire_par     text,
    retire_le      timestamptz,
    CHECK (exercice_debut <= exercice_fin),
    CHECK (exercice_fin < exercice_debut + interval '24 months')
);
CREATE INDEX IF NOT EXISTS historique_fec_residence ON historique_fec (residence_id, exercice_debut);

CREATE TABLE IF NOT EXISTS historique_fec_morceaux (
    fec_id  bigint NOT NULL REFERENCES historique_fec(id) ON DELETE CASCADE,
    morceau integer NOT NULL CHECK (morceau >= 0),
    donnees text NOT NULL,
    PRIMARY KEY (fec_id, morceau)
);

ALTER TABLE historique_fec ENABLE ROW LEVEL SECURITY;
ALTER TABLE historique_fec_morceaux ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON historique_fec, historique_fec_morceaux FROM anon, authenticated;
GRANT SELECT ON historique_fec TO authenticated;

DROP POLICY IF EXISTS historique_fec_lecture ON historique_fec;
CREATE POLICY historique_fec_lecture ON historique_fec FOR SELECT TO authenticated
  USING (voit_residence(residence_id));

-- Dépôt : tout ou rien. Les exercices déjà déposés qui chevauchent le nouveau sont retirés si p_remplacer, sinon
-- le dépôt est refusé.
CREATE OR REPLACE FUNCTION fec_deposer(p_residence text, p_debut date, p_fin date, p_nom text, p_empreinte text,
                                       p_taille bigint, p_resume jsonb, p_morceaux text[], p_remplacer boolean DEFAULT false)
RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id bigint; i integer; v_fictif boolean;
BEGIN
  IF NOT est_administrateur() THEN
    RAISE EXCEPTION 'Seul un administrateur reprend un historique comptable.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  SELECT fictif INTO v_fictif FROM residences WHERE id = p_residence;
  IF NOT FOUND THEN RAISE EXCEPTION 'Société inconnue : %.', p_residence USING ERRCODE = 'foreign_key_violation'; END IF;
  IF NOT v_fictif THEN
    RAISE EXCEPTION 'Phase test : aucun historique réel. La société % est marquée réelle.', p_residence USING ERRCODE = 'check_violation';
  END IF;
  IF p_morceaux IS NULL OR cardinality(p_morceaux) = 0 THEN
    RAISE EXCEPTION 'Fichier vide.' USING ERRCODE = 'check_violation';
  END IF;
  IF EXISTS (SELECT 1 FROM historique_fec WHERE residence_id = p_residence AND statut = 'actif'
             AND exercice_debut <= p_fin AND p_debut <= exercice_fin) THEN
    IF NOT coalesce(p_remplacer, false) THEN
      RAISE EXCEPTION 'Un historique est déjà déposé sur cette période. Cochez « Remplacer » pour le retirer.' USING ERRCODE = 'unique_violation';
    END IF;
    UPDATE historique_fec SET statut = 'retiré', retire_par = email_courant(), retire_le = now()
     WHERE residence_id = p_residence AND statut = 'actif' AND exercice_debut <= p_fin AND p_debut <= exercice_fin;
  END IF;
  INSERT INTO historique_fec (residence_id, exercice_debut, exercice_fin, nom_fichier, empreinte, taille, morceaux, resume, depose_par)
  VALUES (p_residence, p_debut, p_fin, p_nom, p_empreinte, p_taille, cardinality(p_morceaux), coalesce(p_resume, '{}'), email_courant())
  RETURNING id INTO v_id;
  FOR i IN 1 .. cardinality(p_morceaux) LOOP
    INSERT INTO historique_fec_morceaux (fec_id, morceau, donnees) VALUES (v_id, i - 1, p_morceaux[i]);
  END LOOP;
  RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION fec_retirer(p_id bigint)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT est_administrateur() THEN
    RAISE EXCEPTION 'Seul un administrateur retire un historique comptable.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  UPDATE historique_fec SET statut = 'retiré', retire_par = email_courant(), retire_le = now()
   WHERE id = p_id AND statut = 'actif';
  IF NOT FOUND THEN RAISE EXCEPTION 'Historique introuvable ou déjà retiré.' USING ERRCODE = 'no_data_found'; END IF;
END $$;

REVOKE ALL ON FUNCTION fec_deposer(text, date, date, text, text, bigint, jsonb, text[], boolean) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION fec_retirer(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION fec_deposer(text, date, date, text, text, bigint, jsonb, text[], boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION fec_retirer(bigint) TO authenticated;

-- ===================== migrations/027_lignes_ca_seniors.sql =====================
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

-- ===================== migrations/028_comptes_et_droits.sql =====================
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

-- ===================== scripts/donnees_test.sql =====================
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

-- ===================== scripts/lot18_residence_test.sql =====================
-- Lot 18 (décision 0011) : résidence du dossier Pennylane de test (PENNY-TEST).
-- Sur une base déjà installée : coller ce fichier dans Supabase, SQL Editor (ne supprime rien, peut être
-- relancé sans créer de doublon). Il est aussi inclus à la fin de scripts/installation_supabase.sql.
-- Gardé à part de donnees_test.sql : les huit résidences de démonstration restent la référence des tests.
-- Marquée fictive (aucune donnée confidentielle) ; hors de tout groupe : visible des seuls administrateurs.
INSERT INTO residences (id, libelle, dossier_pennylane, fictif) VALUES
  ('RES-TEST', 'Dossier Pennylane de test', 'PENNY-TEST', true)
ON CONFLICT (id) DO NOTHING;
