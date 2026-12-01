"""Lot 32 - droits et contrôles de la migration 021 (bibliothèque commune de prompts, journal des utilisations).
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, COLLAB, LECTURE, AUTRE = "admin@exemple.invalid", "collab@exemple.invalid", "lecture@exemple.invalid", "autre@exemple.invalid"
STRUCTURE = json.dumps({"source": "paquet", "sections": {"ROLE": "Tu es contrôleur de gestion (fictif)."}, "usage": ["CONTEXTE"]})


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.prompts_utilisations') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 021 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (COLLAB, "C", "collaborateur"), (LECTURE, "L", "lecture"), (AUTRE, "O", "collaborateur")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-001", "F1", "D-1"), ("RES-002", "F2", "D-2")])
        cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-001'), (%s, 'RES-001'), (%s, 'RES-002')", (COLLAB, LECTURE, AUTRE))
        yield conn
    finally:
        conn.rollback()
        conn.close()


def connecte(conn, email):
    cur = conn.cursor()
    cur.execute("SET ROLE authenticated" if email else "SET ROLE anon")
    cur.execute("SELECT set_config('request.jwt.claims', %s, true)", (json.dumps({"email": email}) if email else "",))
    return cur


def refuse(conn, cur, sql, params=None, erreur=errors.InsufficientPrivilege):
    with pytest.raises(erreur):
        with conn.transaction():
            cur.execute(sql, params)


PROMPT = ("INSERT INTO missions_claude (code, categorie, titre, consignes, format, structure, cree_par) "
          "VALUES (%s, 'Analyse', 'Écarts', '### Ton rôle', %s, %s::jsonb, 'pirate@exemple.invalid') RETURNING id, version, cree_par")
UTIL = ("INSERT INTO prompts_utilisations (mission_id, mission_code, mission_version, perimetre, dossiers, du, au, valeurs, cree_par, reference) "
        "VALUES (%s, 'ECARTS', 1, 'F1', %s, '2025-10', '2026-09', %s::jsonb, 'pirate@exemple.invalid', 'PR-999999') RETURNING id, reference, cree_par")


def test_bibliotheque_commune(jeu):
    c = connecte(jeu, COLLAB)
    c.execute(PROMPT, ("ECARTS", "structure", STRUCTURE))
    mid, version, par = c.fetchone()
    assert version == 1 and par == COLLAB  # auteur posé par la base, jamais celui fourni
    l = connecte(jeu, LECTURE)
    l.execute(PROMPT, ("LECTURE-1", "structure", STRUCTURE))  # lecture seule : crée aussi dans la bibliothèque
    lid = l.fetchone()[0]
    # Modification par l'auteur : nouvelle version, structure archivée, auteur figé
    c = connecte(jeu, COLLAB)
    c.execute("UPDATE missions_claude SET structure = %s::jsonb, cree_par = %s WHERE id = %s RETURNING version, cree_par",
              (json.dumps({"source": "fichiers", "sections": {}, "usage": []}), ADMIN, mid))
    assert c.fetchone() == (2, COLLAB)
    c.execute("SELECT version, format, structure->>'source' FROM missions_versions WHERE mission_id = %s", (mid,))
    assert c.fetchall() == [(1, "structure", "paquet")]
    c.execute("UPDATE missions_claude SET actif = false WHERE id = %s RETURNING version", (mid,))
    assert c.fetchone()[0] == 2  # archiver ne crée pas de version
    # Les autres lisent mais ne modifient pas ; seul un administrateur supprime
    for email in (LECTURE, AUTRE):
        o = connecte(jeu, email)
        o.execute("SELECT count(*) FROM missions_claude WHERE id = %s", (mid,))
        assert o.fetchone()[0] == 1
        o.execute("UPDATE missions_claude SET titre = 'x' WHERE id = %s", (mid,))
        assert o.rowcount == 0
    c.execute("DELETE FROM missions_claude WHERE id = %s", (lid,))
    assert c.rowcount == 0
    a = connecte(jeu, ADMIN)
    a.execute("UPDATE missions_claude SET titre = 'Écarts (admin)' WHERE id = %s RETURNING version, cree_par", (mid,))
    assert a.fetchone() == (3, COLLAB)
    a.execute("DELETE FROM missions_claude WHERE id = %s", (lid,))
    assert a.rowcount == 1
    # Contrôles du format
    refuse(jeu, c, PROMPT, ("SANS-STRUCT", "structure", None), errors.CheckViolation)
    refuse(jeu, c, PROMPT, ("LIBRE-STRUCT", "libre", STRUCTURE), errors.CheckViolation)
    refuse(jeu, c, PROMPT, ("SANS-SECTIONS", "structure", json.dumps({"source": "paquet"})), errors.CheckViolation)
    refuse(jeu, c, PROMPT, ("FORMAT-X", "autre", None), errors.CheckViolation)
    refuse(jeu, connecte(jeu, None), "SELECT count(*) FROM missions_claude")
    refuse(jeu, connecte(jeu, None), PROMPT, ("ANON", "structure", STRUCTURE))


def test_journal_des_utilisations(jeu):
    c = connecte(jeu, COLLAB)
    c.execute(PROMPT, ("ECARTS", "structure", STRUCTURE))
    mid = c.fetchone()[0]
    c.execute(UTIL, (mid, ["D-1"], json.dumps({"CONTEXTE": "Comité de décembre (fictif)"})))
    uid, ref, par = c.fetchone()
    assert ref == "PR-" + str(uid).zfill(6) and par == COLLAB  # référence et auteur posés par la base
    refuse(jeu, c, UTIL, (mid, ["D-1", "D-2"], "{}"))  # D-2 hors de son parc
    refuse(jeu, c, UTIL, (mid, ["D-1"], "[]"), errors.CheckViolation)  # valeurs : un objet
    refuse(jeu, c, "UPDATE prompts_utilisations SET perimetre = 'x' WHERE id = %s", (uid,))
    refuse(jeu, c, "DELETE FROM prompts_utilisations WHERE id = %s", (uid,))
    o = connecte(jeu, AUTRE)
    o.execute("SELECT count(*) FROM prompts_utilisations")
    assert o.fetchone()[0] == 0  # ne voit que ses propres utilisations
    a = connecte(jeu, ADMIN)
    a.execute("SELECT reference, valeurs->>'CONTEXTE' FROM prompts_utilisations")
    assert a.fetchall() == [(ref, "Comité de décembre (fictif)")]
    refuse(jeu, a, "UPDATE prompts_utilisations SET perimetre = 'x' WHERE id = %s", (uid,))  # jamais modifié, même par un administrateur
    a.execute("DELETE FROM missions_claude WHERE id = %s", (mid,))
    a.execute("SELECT mission_id, mission_code FROM prompts_utilisations WHERE id = %s", (uid,))
    assert a.fetchone() == (None, "ECARTS")  # le journal survit au prompt
