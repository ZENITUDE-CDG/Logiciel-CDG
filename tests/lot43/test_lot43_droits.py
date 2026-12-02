"""Lot 43 - droits et contrôles de la migration 025 (lots des résidences).
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

ADMIN, COLLAB, LECT, AUTRE = "admin@exemple.invalid", "collab@exemple.invalid", "lecture@exemple.invalid", "autre@exemple.invalid"


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.lots_situations') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 025 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, %s)",
                        [(ADMIN, "A", "administrateur"), (COLLAB, "C", "collaborateur"), (LECT, "L", "lecture"), (AUTRE, "O", "collaborateur")])
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-L01", "L1", "DL-1"), ("RES-L02", "L2", "DL-2")])
        for e in (COLLAB, LECT):
            cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-L01')", (e,))
        cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-L02')", (AUTRE,))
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


LIGNES = json.dumps([{"typologie": "T1", "statut": "gestion", "motif": None, "nombre": 40},
                     {"typologie": "T1", "statut": "ferme", "motif": "TRAVAUX", "nombre": 2}])


def test_saisie_selon_le_parc_et_le_role(jeu):
    cur = connecte(jeu, COLLAB)
    cur.execute("INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-01', %s) RETURNING id, cree_par", (LIGNES,))
    sid, par = cur.fetchone()
    assert par == COLLAB  # auteur posé par la base
    refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-2', '2026-01', %s)", (LIGNES,), errors.InsufficientPrivilege)
    cur = connecte(jeu, LECT)
    cur.execute("SELECT count(*) FROM lots_situations")
    assert cur.fetchone()[0] == 1  # lecture de son parc
    refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-02', %s)", (LIGNES,))
    cur = connecte(jeu, AUTRE)
    cur.execute("SELECT count(*) FROM lots_situations")
    assert cur.fetchone()[0] == 0  # pas son parc
    cur = connecte(jeu, COLLAB)
    cur.execute("DELETE FROM lots_situations WHERE id = %s", (sid,))
    assert cur.rowcount == 0  # suppression réservée aux administrateurs
    cur = connecte(jeu, ADMIN)
    cur.execute("DELETE FROM lots_situations WHERE id = %s", (sid,))
    assert cur.rowcount == 1
    cur.execute("SELECT action FROM lots_journal WHERE objet = 'lots_situations' AND dossier = 'DL-1' ORDER BY id")
    assert [r[0] for r in cur.fetchall()] == ["insert", "delete"]
    refuse(jeu, connecte(jeu, None), "SELECT * FROM lots_situations")


def test_controles_des_lignes(jeu):
    cur = connecte(jeu, COLLAB)
    mauvais = [[{"typologie": "XX", "statut": "gestion", "nombre": 1}], [{"typologie": "T1", "statut": "vendu", "nombre": 1}],
               [{"typologie": "T1", "statut": "gestion", "motif": "TRAVAUX", "nombre": 1}], [{"typologie": "T1", "statut": "ferme", "motif": "INCONNU", "nombre": 1}],
               [{"typologie": "T1", "statut": "gestion", "nombre": 0}], [{"typologie": "T1", "statut": "gestion", "nombre": 1.5}],
               [{"typologie": "T1", "statut": "gestion", "nombre": 1}, {"typologie": "T1", "statut": "gestion", "nombre": 2}]]
    for i, l in enumerate(mauvais):
        refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', %s, %s)", (f"2026-{i + 1:02d}", json.dumps(l)), errors.CheckViolation)
    refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-13', '[]')", None, errors.CheckViolation)
    cur.execute("INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-01', %s)", (LIGNES,))
    refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-01', %s)", (LIGNES,), errors.UniqueViolation)


def test_listes_reservees_aux_administrateurs(jeu):
    cur = connecte(jeu, COLLAB)
    cur.execute("SELECT count(*) FROM lots_typologies WHERE actif")
    assert cur.fetchone()[0] >= 6
    refuse(jeu, cur, "INSERT INTO lots_typologies (code, libelle) VALUES ('DUPLEX', 'Duplex')")
    cur = connecte(jeu, ADMIN)
    cur.execute("INSERT INTO lots_typologies (code, libelle) VALUES ('DUPLEX', 'Duplex')")
    cur.execute("INSERT INTO lots_motifs (code, libelle, statuts) VALUES ('SINISTRE', 'Sinistre', '{ferme}')")
    refuse(jeu, cur, "UPDATE lots_typologies SET code = 'DUP' WHERE code = 'DUPLEX'", None, errors.CheckViolation)
    refuse(jeu, cur, "INSERT INTO lots_motifs (code, libelle, statuts) VALUES ('X', 'X', '{gestion}')", None, errors.CheckViolation)
    cur.execute("UPDATE lots_typologies SET actif = false WHERE code = 'T4P'")
    cur = connecte(jeu, COLLAB)
    refuse(jeu, cur, "INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-05', %s)",
           (json.dumps([{"typologie": "T4P", "statut": "gestion", "nombre": 1}]),), errors.CheckViolation)  # typologie désactivée
    cur.execute("INSERT INTO lots_situations (dossier, mois_effet, lignes) VALUES ('DL-1', '2026-05', %s)",
                (json.dumps([{"typologie": "DUPLEX", "statut": "ferme", "motif": "SINISTRE", "nombre": 1}]),))
