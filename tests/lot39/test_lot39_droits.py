"""Lot 39 - droits et contrôles de la migration 022 (suivi des loyers).
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, COLLAB, LECTURE, PRESIDENT = "admin@exemple.invalid", "collab@exemple.invalid", "lecture@exemple.invalid", "president@exemple.invalid"


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.loyers_hypotheses') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 022 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (COLLAB, "C", "collaborateur"), (LECTURE, "L", "lecture"), (PRESIDENT, "P", "lecture")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-L01", "F1", "DL-1"), ("RES-L02", "F2", "DL-2")])
        cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-L01'), (%s, 'RES-L01'), (%s, 'RES-L01')", (COLLAB, LECTURE, PRESIDENT))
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


HYP = "INSERT INTO loyers_hypotheses (dossier, libelle, type, mois_depart) VALUES (%s, 'Bail', 'initial', '2025-10') RETURNING id"


def test_saisie_selon_le_role_et_le_parc(jeu):
    c = connecte(jeu, COLLAB)
    c.execute(HYP, ("DL-1",))
    h = c.fetchone()[0]
    c.execute("INSERT INTO loyers_paliers (hypothese_id, mois_effet, montant_annuel) VALUES (%s, '2025-10', 12000000) RETURNING dossier, cree_par", (h,))
    assert c.fetchone() == ("DL-1", COLLAB)  # résidence et auteur posés par la base
    refuse(jeu, c, HYP, ("DL-2",), errors.InsufficientPrivilege)  # hors parc
    refuse(jeu, c, "INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet) VALUES ('DL-1', %s, '2025-10')", (h,))
    c.execute("DELETE FROM loyers_hypotheses WHERE id = %s", (h,))
    assert c.rowcount == 0  # suppression : administrateur seulement
    lec = connecte(jeu, LECTURE)
    lec.execute("SELECT count(*) FROM loyers_paliers")
    assert lec.fetchone()[0] == 1
    refuse(jeu, lec, HYP, ("DL-1",))
    lec.execute("UPDATE loyers_paliers SET montant_annuel = 1")
    assert lec.rowcount == 0
    anon = connecte(jeu, None)
    refuse(jeu, anon, "SELECT count(*) FROM loyers_hypotheses")


def test_habilitation_officiel_et_validation(jeu):
    a = connecte(jeu, ADMIN)
    a.execute(HYP, ("DL-1",))
    h = a.fetchone()[0]
    a.execute("INSERT INTO loyers_paliers (hypothese_id, mois_effet, montant_annuel) VALUES (%s, '2025-10', 12000000)", (h,))
    a.execute("INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet) VALUES ('DL-1', %s, '2025-10')", (h,))
    a.execute(HYP, ("DL-2",))
    h2 = a.fetchone()[0]
    c = connecte(jeu, COLLAB)
    c.execute("INSERT INTO loyers_negociations (dossier, objet, montant_annuel, mois_effet) VALUES ('DL-1', 'Baisse', 11000000, '2026-04') RETURNING id")
    n = c.fetchone()[0]
    refuse(jeu, c, "UPDATE loyers_negociations SET statut = 'validee' WHERE id = %s", (n,), errors.CheckViolation)
    refuse(jeu, c, "SELECT loyers_valider_negociation(%s)", (n,))
    refuse(jeu, c, "UPDATE loyers_negociations SET statut = 'refusee' WHERE id = %s", (n,))
    p = connecte(jeu, PRESIDENT)  # lecture seule, pas encore habilité
    refuse(jeu, p, "SELECT loyers_valider_negociation(%s)", (n,))
    a = connecte(jeu, ADMIN)
    a.execute("INSERT INTO loyers_habilitations (email) VALUES (%s)", (PRESIDENT,))
    p = connecte(jeu, PRESIDENT)
    p.execute("SELECT loyers_valider_negociation(%s, NULL, true, 'Accord')", (n,))
    pal = p.fetchone()[0]
    p.execute("SELECT statut, decide_par, palier_id, hypothese_id FROM loyers_negociations WHERE id = %s", (n,))
    st, par, pid, hn = p.fetchone()
    assert (st, par, pid) == ("validee", PRESIDENT, pal) and hn != h
    p.execute("SELECT type, periodicite FROM loyers_hypotheses WHERE id = %s", (hn,))
    assert p.fetchone() == ("negocie", "M")
    p.execute("SELECT hypothese_id FROM loyers_officiel WHERE dossier = 'DL-1' ORDER BY mois_effet")
    assert [r[0] for r in p.fetchall()] == [h, hn]
    refuse(jeu, p, "SELECT loyers_valider_negociation(%s)", (n,), errors.CheckViolation)  # déjà décidée
    refuse(jeu, p, "UPDATE loyers_negociations SET objet = 'x' WHERE id = %s", (n,), errors.CheckViolation)
    p.execute("SELECT count(*) FROM loyers_journal WHERE objet = 'loyers_negociations'")
    assert p.fetchone()[0] >= 2
    refuse(jeu, p, "INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet) VALUES ('DL-2', %s, '2026-01')", (h2,))  # hors parc


def test_controles_et_alertes(jeu):
    a = connecte(jeu, ADMIN)
    a.execute(HYP, ("DL-1",))
    h = a.fetchone()[0]
    a.execute(HYP, ("DL-2",))
    h2 = a.fetchone()[0]
    refuse(jeu, a, "INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet) VALUES ('DL-1', %s, '2025-10')", (h2,), errors.CheckViolation)
    refuse(jeu, a, "UPDATE loyers_hypotheses SET dossier = 'DL-2' WHERE id = %s", (h,), errors.CheckViolation)
    refuse(jeu, a, "INSERT INTO loyers_negociations (dossier, objet, montant_annuel, mois_effet, statut) VALUES ('DL-1', 'x', 1, '2026-01', 'validee')", None, errors.CheckViolation)
    refuse(jeu, a, "UPDATE loyers_parametres SET comptes_charges = '{61A}'", None, errors.CheckViolation)
    c = connecte(jeu, COLLAB)
    c.execute("INSERT INTO loyers_suivi (cle, dossier, code, statut, commentaire) VALUES ('L3|DL-1|2026-05|2026-04', 'DL-1', 'L3', 'ignore', 'Payé en direct') RETURNING id")
    s = c.fetchone()[0]
    refuse(jeu, c, "UPDATE loyers_suivi SET cle = 'L3|DL-1|2026-06|2026-05' WHERE id = %s", (s,), errors.CheckViolation)
    refuse(jeu, c, "INSERT INTO loyers_suivi (cle, dossier, code) VALUES ('L2|DL-2|2026-01|2026-03', 'DL-2', 'L2')")
    c.execute("UPDATE loyers_parametres SET seuil_pct = 5")
    assert c.rowcount == 0
    refuse(jeu, c, "INSERT INTO loyers_habilitations (email) VALUES (%s)", (COLLAB,))
