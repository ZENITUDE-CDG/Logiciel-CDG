"""Lot 44 - droits et contrôles de la migration 026 (historique repris par FEC). Ignorés sans base de test
(ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, COLLAB, LECT = "admin@exemple.invalid", "collab@exemple.invalid", "lect@exemple.invalid"
EMP = "a" * 64
DEPOSER = "SELECT fec_deposer(%s, %s, %s, 'f.txt', %s, 10, '{\"lignes\": 4}'::jsonb, %s, %s)"


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.historique_fec') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 026 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (COLLAB, "C", "collaborateur"), (LECT, "L", "lecture")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane, fictif) VALUES (%s, %s, %s, %s)",
                        [("RES-001", "F1", "D-1", True), ("RES-002", "F2", "D-2", True), ("RES-REEL", "R", "D-R", False)])
        cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-001')", (LECT,))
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


def refuse(conn, cur, sql, params=None, erreur=errors.InsufficientPrivilege):
    with pytest.raises(erreur):
        with conn.transaction():
            cur.execute(sql, params)


def test_depot_reserve_aux_administrateurs_et_aux_societes_fictives(jeu):
    c = connecte(jeu, COLLAB)
    refuse(jeu, c, DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, ["eA=="], False))
    a = connecte(jeu, ADMIN)
    refuse(jeu, a, DEPOSER, ("RES-REEL", "2023-10-01", "2024-09-30", EMP, ["eA=="], False), errors.CheckViolation)
    refuse(jeu, a, DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, [], False), errors.CheckViolation)
    refuse(jeu, a, DEPOSER, ("RES-001", "2024-10-01", "2023-09-30", EMP, ["eA=="], False), errors.CheckViolation)
    refuse(jeu, a, DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", "pas-une-empreinte", ["eA=="], False), errors.CheckViolation)
    a.execute(DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, ["eA==", "eB=="], False))
    ident = a.fetchone()[0]
    a.execute("SELECT morceaux, depose_par, statut FROM historique_fec WHERE id = %s", (ident,))
    assert a.fetchone() == (2, ADMIN, "actif")


def test_chevauchement_remplacement_et_retrait(jeu):
    a = connecte(jeu, ADMIN)
    a.execute(DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, ["eA=="], False))
    premier = a.fetchone()[0]
    refuse(jeu, a, DEPOSER, ("RES-001", "2024-01-01", "2024-12-31", EMP, ["eA=="], False), errors.UniqueViolation)
    a.execute(DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, ["eB=="], True))
    second = a.fetchone()[0]
    a.execute("SELECT id, statut, retire_par FROM historique_fec WHERE residence_id = 'RES-001' ORDER BY id")
    assert a.fetchall() == [(premier, "retiré", ADMIN), (second, "actif", None)]
    c = connecte(jeu, COLLAB)
    refuse(jeu, c, "SELECT fec_retirer(%s)", (second,))
    a = connecte(jeu, ADMIN)
    a.execute("SELECT fec_retirer(%s)", (second,))
    refuse(jeu, a, "SELECT fec_retirer(%s)", (second,), errors.NoDataFound)


def test_lecture_selon_le_parc_fichier_jamais_lu_par_la_page(jeu):
    a = connecte(jeu, ADMIN)
    a.execute(DEPOSER, ("RES-001", "2023-10-01", "2024-09-30", EMP, ["eA=="], False))
    a.execute(DEPOSER, ("RES-002", "2023-10-01", "2024-09-30", EMP, ["eA=="], False))
    l = connecte(jeu, LECT)
    l.execute("SELECT residence_id FROM historique_fec")
    assert [x[0] for x in l.fetchall()] == ["RES-001"]
    refuse(jeu, l, "SELECT * FROM historique_fec_morceaux")
    refuse(jeu, l, "INSERT INTO historique_fec (residence_id, exercice_debut, exercice_fin, nom_fichier, empreinte, taille, morceaux) "
                   "VALUES ('RES-001', '2020-01-01', '2020-12-31', 'x', %s, 1, 1)", (EMP,))
    a = connecte(jeu, ADMIN)
    refuse(jeu, a, "SELECT * FROM historique_fec_morceaux")
    refuse(jeu, a, "UPDATE historique_fec SET statut = 'retiré'")
