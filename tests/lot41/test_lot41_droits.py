"""Lot 41 - droits, workflow et interdits de la migration 024 (module Budget).
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, CDG, RM, DS, RH, DR, DIR, LECT = ("admin@exemple.invalid", "cdg@exemple.invalid", "rm@exemple.invalid", "ds@exemple.invalid",
                                         "rh@exemple.invalid", "dr@exemple.invalid", "dir@exemple.invalid", "lecture@exemple.invalid")
SITE = {"lignes_ebitda": [
    {"code": "CT_SEJ", "libelle": "Court séjour", "regle": {"prefixes": ["7061", "706"]}},
    {"code": "SAL_HB", "libelle": "Salaires bruts hébergement", "regle": {"prefixes": ["641", "6411"]}},
    {"code": "CS_HB", "libelle": "Charges sociales hébergement", "regle": {"prefixes": ["64", "645"]}},
    {"code": "ENTRET", "libelle": "Entretien", "regle": {"prefixes": ["6152", "615"]}},
    {"code": "LOY_COPRO", "libelle": "Loyers copropriétaires", "regle": {"prefixes": ["6132"]}},
    {"code": "CA", "libelle": "Chiffre d'affaires", "regle": {"termes": [[1, "CT_SEJ"]]}}],
    "plan_comptes": {"706": {"ligne_ebitda": "Court séjour"}, "6152": {"ligne_ebitda": "Entretien"}}}


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.budget_versions') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 024 non appliquée sur la base de test.")
        cur.execute("INSERT INTO donnees_communes (id, contenu, empreinte) VALUES ('SITE', %s, 'x') ON CONFLICT (id) DO UPDATE SET contenu = EXCLUDED.contenu",
                    (json.dumps(SITE),))
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (CDG, "C", "collaborateur"), (RM, "R", "lecture"), (DS, "D", "lecture"),
                         (RH, "H", "lecture"), (DR, "G", "lecture"), (DIR, "P", "lecture"), (LECT, "L", "lecture")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-B01", "B1", "DB-1"), ("RES-B02", "B2", "DB-2")])
        for e in (CDG, RM, DS, RH, DR, DIR, LECT):
            cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-B01')", (e,))
        cur.execute("INSERT INTO budget_roles (email, role) VALUES (%s,'cdg'),(%s,'rm'),(%s,'ds'),(%s,'rh'),(%s,'dr'),(%s,'direction')",
                    (CDG, RM, DS, RH, DR, DIR))
        yield conn
    finally:
        conn.rollback()
        conn.close()


def connecte(conn, email):
    cur = conn.cursor()
    cur.execute("RESET ROLE")
    cur.execute("SET ROLE authenticated" if email else "SET ROLE anon")
    cur.execute("SELECT set_config('request.jwt.claims', %s, true)", (json.dumps({"email": email}) if email else "",))
    return cur


def refuse(conn, cur, sql, params=None, erreur=errors.InsufficientPrivilege):
    with pytest.raises(erreur):
        with conn.transaction():
            cur.execute(sql, params)


LIGNES = json.dumps([{"compte": "706", "mode": "reconduction", "montants": [100000] * 12, "reference": 1200000},
                     {"compte": "6152", "mode": "reconduction", "montants": [5000] * 12, "reference": 60000}])
ACT = json.dumps([{"segment": "HEB", "compte": "706", "unites": [1000] * 12, "to_bp": [8000] * 12, "pm": [5000] * 12}])
RHL = json.dumps([{"poste": "Réception", "etp_centi": 200, "salaire": 200000, "origine": "compta"}])


def ouvrir(conn, dossier="DB-1"):
    c = connecte(conn, CDG)
    c.execute("INSERT INTO budget_campagnes (libelle, debut, echeances) VALUES ('Budget 2027', '2026-10', '{\"contributions\": \"2026-12-15\"}') RETURNING id")
    camp = c.fetchone()[0]
    c.execute("SELECT budget_ouvrir(%s, %s, '2026-10', 12, '{}', %s, %s, %s)", (camp, dossier, LIGNES, ACT, RHL))
    return camp, c.fetchone()[0]


def test_ouverture_par_le_cdg_seulement(jeu):
    c = connecte(jeu, RM)
    refuse(jeu, c, "INSERT INTO budget_campagnes (libelle, debut) VALUES ('X', '2026-10')")
    camp, v = ouvrir(jeu)
    c = connecte(jeu, CDG)
    c.execute("SELECT dossier, numero, statut, etape, mois_fin FROM budget_versions WHERE id = %s", (v,))
    assert c.fetchone() == ("DB-1", 1, "travail", "ouverture", "2027-09")
    c.execute("SELECT compte, ligne_cr, bloc FROM budget_lignes WHERE version_id = %s ORDER BY compte", (v,))
    assert c.fetchall() == [("6152", "ENTRET", "CF"), ("706", "CT_SEJ", "CA")]  # classement posé par la base
    c.execute("SELECT count(*) FROM budget_contributions WHERE version_id = %s", (v,))
    assert c.fetchone()[0] == 4
    refuse(jeu, c, "SELECT budget_ouvrir(%s, 'DB-2', '2026-10', 12)", (camp,))  # hors parc
    refuse(jeu, c, "SELECT budget_ouvrir(%s, 'DB-1', '2026-10', 12)", (camp,), errors.UniqueViolation)
    refuse(jeu, c, "INSERT INTO budget_versions (campagne_id, dossier, mois_debut, mois_fin, nb_mois) VALUES (%s, 'DB-1', '2026-10', '2027-09', 12)", (camp,))
    lec = connecte(jeu, LECT)
    lec.execute("SELECT count(*) FROM budget_lignes")
    assert lec.fetchone()[0] == 2
    anon = connecte(jeu, None)
    refuse(jeu, anon, "SELECT count(*) FROM budget_lignes")


def test_saisie_par_bloc_et_par_etape(jeu):
    camp, v = ouvrir(jeu)
    rm = connecte(jeu, RM)
    rm.execute("UPDATE budget_lignes SET montants = array_fill(110000::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '706'", (v,))
    assert rm.rowcount == 0  # étape d'ouverture : pas encore de saisie
    connecte(jeu, CDG).execute("SELECT budget_etape(%s, 'lancer')", (v,))
    rm = connecte(jeu, RM)
    rm.execute("UPDATE budget_lignes SET montants = array_fill(101000::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '706'", (v,))
    assert rm.rowcount == 1
    rm.execute("UPDATE budget_lignes SET montants = array_fill(1::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '6152'", (v,))
    assert rm.rowcount == 0  # bloc CF : pas le sien
    # commentaire obligatoire au-delà du seuil (10 % ou 5 000 €)
    refuse(jeu, rm, "UPDATE budget_lignes SET mode = 'saisie', montants = array_fill(200000::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '706'", (v,), errors.CheckViolation)
    rm.execute("UPDATE budget_lignes SET mode = 'saisie', montants = array_fill(200000::bigint, ARRAY[12]), commentaire = 'Nouveau contrat' WHERE version_id = %s AND compte = '706'", (v,))
    assert rm.rowcount == 1
    refuse(jeu, rm, "INSERT INTO budget_lignes (version_id, compte, montants) VALUES (%s, '6999', array_fill(0::bigint, ARRAY[12]))", (v,))  # compte non classé
    ds = connecte(jeu, DS)
    ds.execute("UPDATE budget_lignes SET montants = array_fill(6000::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '6152'", (v,))
    assert ds.rowcount == 1
    rh = connecte(jeu, RH)
    rh.execute("UPDATE budget_rh SET etp_centi = 250 WHERE version_id = %s", (v,))
    assert rh.rowcount == 1
    rm = connecte(jeu, RM)  # une seule session : on reprend l'identité avant chaque action
    rm.execute("SELECT budget_etape(%s, 'deposer', 'rm')", (v,))
    rm.execute("UPDATE budget_lignes SET montants = array_fill(1::bigint, ARRAY[12]), commentaire = 'x' WHERE version_id = %s AND compte = '706'", (v,))
    assert rm.rowcount == 0  # contribution déposée : plus de saisie
    refuse(jeu, rm, "SELECT budget_etape(%s, 'deposer', 'ds')", (v,))  # pas son service
    # le CDG corrige la ligne du DS : notification
    c = connecte(jeu, CDG)
    c.execute("UPDATE budget_lignes SET montants = array_fill(5500::bigint, ARRAY[12]) WHERE version_id = %s AND compte = '6152'", (v,))
    ds = connecte(jeu, DS)
    ds.execute("SELECT objet FROM budget_notifications")
    assert "Ligne corrigée par le contrôle de gestion" in [r[0] for r in ds.fetchall()]
    c = connecte(jeu, CDG)
    c.execute("SELECT count(*) FROM budget_journal WHERE version_id = %s AND objet = 'budget_lignes' AND action = 'update'", (v,))
    assert c.fetchone()[0] >= 3


def test_workflow_complet_et_interdits(jeu):
    camp, v = ouvrir(jeu)
    c = connecte(jeu, CDG)
    c.execute("SELECT budget_etape(%s, 'lancer')", (v,))
    refuse(jeu, c, "SELECT budget_etape(%s, 'forcer', 'rh', '')", (v,), errors.CheckViolation)  # motif obligatoire
    for s in ("rm", "ds"):
        connecte(jeu, {"rm": RM, "ds": DS}[s]).execute("SELECT budget_etape(%s, 'deposer', %s)", (v, s))
    c = connecte(jeu, CDG)
    c.execute("SELECT budget_etape(%s, 'forcer', 'rh', 'RH en retard')", (v,))
    c.execute("SELECT etape FROM budget_versions WHERE id = %s", (v,))
    assert c.fetchone()[0] == "revue_dr"
    d = connecte(jeu, DR)
    d.execute("SELECT budget_etape(%s, 'fin_revue', NULL, 'RAS')", (v,))
    c = connecte(jeu, CDG)
    refuse(jeu, c, "SELECT budget_etape(%s, 'valider')", (v,))  # validation finale : direction
    c.execute("SELECT budget_etape(%s, 'proposer')", (v,))
    c.execute("UPDATE budget_lignes SET montants = array_fill(1::bigint, ARRAY[12]) WHERE version_id = %s", (v,))
    assert c.rowcount == 0  # version proposée : figée, même pour le CDG
    p = connecte(jeu, DIR)
    refuse(jeu, p, "SELECT budget_etape(%s, 'renvoyer', NULL, '')", (v,), errors.CheckViolation)
    p.execute("SELECT budget_etape(%s, 'valider')", (v,))
    c = connecte(jeu, CDG)
    c.execute("SELECT budget_etape(%s, 'cloturer')", (v,))
    c.execute("SELECT statut, etape FROM budget_versions WHERE id = %s", (v,))
    assert c.fetchone() == ("validee", "close")
    refuse(jeu, c, "SELECT budget_etape(%s, 'rouvrir', NULL, '')", (v,), errors.CheckViolation)  # motif obligatoire
    rm = connecte(jeu, RM)
    refuse(jeu, rm, "SELECT budget_etape(%s, 'rouvrir', NULL, 'Révision')", (v,))
    c = connecte(jeu, CDG)
    c.execute("SELECT budget_etape(%s, 'rouvrir', NULL, 'Nouveau bail')", (v,))
    v2 = c.fetchone()[0]
    c.execute("SELECT numero, statut, etape, revision_de FROM budget_versions WHERE id = %s", (v2,))
    assert c.fetchone() == (2, "travail", "arbitrage", v)
    c.execute("SELECT count(*) FROM budget_lignes WHERE version_id = %s", (v2,))
    assert c.fetchone()[0] == 2
    c.execute("SELECT budget_etape(%s, 'proposer')", (v2,))
    connecte(jeu, DIR).execute("SELECT budget_etape(%s, 'valider')", (v2,))
    c = connecte(jeu, CDG)
    c.execute("SELECT id, statut FROM budget_versions WHERE dossier = 'DB-1' ORDER BY numero")
    assert c.fetchall() == [(v, "revisee"), (v2, "validee")]  # jamais deux versions validées
    # aucune suppression
    a = connecte(jeu, ADMIN)
    refuse(jeu, a, "DELETE FROM budget_versions WHERE id = %s", (v,))
    refuse(jeu, a, "DELETE FROM budget_journal")
    a.execute("INSERT INTO budget_arbitrages (campagne_id, dossier, objet, demande) VALUES (%s, 'DB-1', 'Prix moyen', 'Revoir') RETURNING id", (camp,))
    arb = a.fetchone()[0]
    refuse(jeu, a, "DELETE FROM budget_arbitrages WHERE id = %s", (arb,))


def test_bloc_obligatoire_et_hypotheses(jeu):
    c = connecte(jeu, CDG)
    c.execute("INSERT INTO budget_campagnes (libelle, debut) VALUES ('B', '2026-10') RETURNING id")
    camp = c.fetchone()[0]
    c.execute("SELECT budget_ouvrir(%s, 'DB-1', '2026-10', 12, '{}', %s, '[]', '[]')", (camp, LIGNES))
    v = c.fetchone()[0]
    c.execute("SELECT budget_etape(%s, 'lancer')", (v,))
    c.execute("SELECT budget_etape(%s, 'arbitrer', NULL, 'Test')", (v,))
    with pytest.raises(errors.CheckViolation, match="ACTIVITE, PERSONNEL"):
        with jeu.transaction():
            c.execute("SELECT budget_etape(%s, 'proposer')", (v,))
    # hypothèses : le CDG fixe, les autres proposent sur leur société
    c.execute("INSERT INTO budget_hypotheses (campagne_id, niveau, code, valeur, mois_effet, statut) VALUES (%s, 'groupe', 'INFL_CHARGES', 2.5, '2026-10', 'validee') RETURNING decide_par", (camp,))
    assert c.fetchone()[0] == CDG
    ds = connecte(jeu, DS)
    refuse(jeu, ds, "INSERT INTO budget_hypotheses (campagne_id, niveau, code, valeur, mois_effet) VALUES (%s, 'groupe', 'INFL_CHARGES', 9, '2026-10')", (camp,))
    ds.execute("INSERT INTO budget_hypotheses (campagne_id, niveau, cible, code, valeur, mois_effet, statut) VALUES (%s, 'societe', 'DB-1', 'INFL_ENERGIE', 8, '2026-10', 'validee') RETURNING statut", (camp,))
    assert ds.fetchone()[0] == "proposee"
    refuse(jeu, ds, "INSERT INTO budget_hypotheses (campagne_id, niveau, cible, code, valeur, mois_effet) VALUES (%s, 'societe', 'DB-2', 'INFL_ENERGIE', 8, '2026-10')", (camp,))
    # rôle cdg : administrateur seulement
    refuse(jeu, connecte(jeu, CDG), "INSERT INTO budget_roles (email, role) VALUES (%s, 'cdg')", (DS,))
    connecte(jeu, CDG).execute("INSERT INTO budget_roles (email, role) VALUES (%s, 'dr')", (DS,))
