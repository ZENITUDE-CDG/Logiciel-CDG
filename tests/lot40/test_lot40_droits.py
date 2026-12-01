"""Lot 40 - import des loyers (migration 023) : tout ou rien, avec les droits de la personne connectée.
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, COLLAB, LECTURE = "admin@exemple.invalid", "collab@exemple.invalid", "lecture@exemple.invalid"


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regprocedure('loyers_importer(jsonb)') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 023 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (COLLAB, "C", "collaborateur"), (LECTURE, "L", "lecture")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-I01", "F1", "DI-1"), ("RES-I02", "F2", "DI-2")])
        cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-I01'), (%s, 'RES-I01')", (COLLAB, LECTURE))
        yield conn
    finally:
        conn.rollback()
        conn.close()


def connecte(conn, email):
    cur = conn.cursor()
    cur.execute("RESET ROLE")
    cur.execute("SET ROLE authenticated")
    cur.execute("SELECT set_config('request.jwt.claims', %s, true)", (json.dumps({"email": email}),))
    return cur


def hyp(d, cle="h1", **kw):
    h = {"cle": cle, "id": None, "modifier": False, "dossier": d, "libelle": "Bail", "type": "initial", "periodicite": "T", "terme": "echu",
         "decalage": 1, "mois_depart": "2025-10", "taux_tva": "10"}
    h.update(kw)
    return h


def importer(cur, p):
    cur.execute("SELECT loyers_importer(%s::jsonb)", (json.dumps(p),))
    return cur.fetchone()[0]


def compte(cur, table, d):
    cur.execute(f"SELECT count(*) FROM {table} WHERE dossier = %s", (d,))
    return cur.fetchone()[0]


def test_import_complet_puis_mise_a_jour(jeu):
    a = connecte(jeu, ADMIN)
    r = importer(a, {"hypotheses": [hyp("DI-1")], "paliers": [{"cle_hyp": "h1", "mois_effet": "2025-10", "montant_annuel": 12000000, "motif": ""},
                                                              {"cle_hyp": "h1", "mois_effet": "2026-10", "montant_annuel": 12300000, "motif": "Indexation"}],
                     "officiels": [{"cle_hyp": "h1", "dossier": "DI-1", "mois_effet": "2025-10", "motif": ""}]})
    assert r == {"hypotheses": 1, "paliers": 2, "officiels": 1}
    a.execute("SELECT id, periodicite, taux_tva FROM loyers_hypotheses WHERE dossier = 'DI-1'")
    hid, per, tva = a.fetchone()
    assert per == "T" and float(tva) == 10
    importer(a, {"hypotheses": [hyp("DI-1", id=hid, modifier=True, periodicite="M")],
                 "paliers": [{"cle_hyp": "h1", "mois_effet": "2026-10", "montant_annuel": 12400000, "motif": "Avenant"}], "officiels": []})
    a.execute("SELECT montant_annuel, motif FROM loyers_paliers WHERE hypothese_id = %s ORDER BY mois_effet", (hid,))
    assert a.fetchall() == [(12000000, ""), (12400000, "Avenant")]
    a.execute("SELECT periodicite FROM loyers_hypotheses WHERE id = %s", (hid,))
    assert a.fetchone()[0] == "M"
    assert compte(a, "loyers_journal", "DI-1") >= 5


def test_tout_ou_rien_selon_les_droits(jeu):
    c = connecte(jeu, COLLAB)
    # Une ligne hors parc annule tout
    with pytest.raises(errors.InsufficientPrivilege):
        with jeu.transaction():
            importer(c, {"hypotheses": [hyp("DI-1"), hyp("DI-2", cle="h2")], "paliers": [], "officiels": []})
    assert compte(c, "loyers_hypotheses", "DI-1") == 0
    # Le loyer officiel est réservé aux personnes habilitées : tout l'import est refusé
    with pytest.raises(errors.InsufficientPrivilege):
        with jeu.transaction():
            importer(c, {"hypotheses": [hyp("DI-1")], "paliers": [{"cle_hyp": "h1", "mois_effet": "2025-10", "montant_annuel": 1, "motif": ""}],
                         "officiels": [{"cle_hyp": "h1", "dossier": "DI-1", "mois_effet": "2025-10", "motif": ""}]})
    assert compte(c, "loyers_hypotheses", "DI-1") == 0
    r = importer(c, {"hypotheses": [hyp("DI-1")], "paliers": [{"cle_hyp": "h1", "mois_effet": "2025-10", "montant_annuel": 1, "motif": ""}], "officiels": []})
    assert r["paliers"] == 1
    lec = connecte(jeu, LECTURE)
    with pytest.raises(errors.InsufficientPrivilege):
        with jeu.transaction():
            importer(lec, {"hypotheses": [hyp("DI-1", cle="h9", libelle="Autre")], "paliers": [], "officiels": []})
