"""Lot 49 - comptes, profils types et droits par domaine (migration 028).
Ignorés sans base de test (ZENITUDE_ENV=test et DATABASE_URL)."""
import json
import os

import pytest

psycopg = pytest.importorskip("psycopg")
from psycopg import errors  # noqa: E402

A1, A2, A3 = "admin1@exemple.invalid", "admin2@exemple.invalid", "admin3@exemple.invalid"
DS, RH, COPRO, LECT, ANCIEN = ("ds@exemple.invalid", "rh@exemple.invalid", "copro@exemple.invalid",
                               "lect@exemple.invalid", "ancien@exemple.invalid")


@pytest.fixture
def jeu():
    if os.environ.get("ZENITUDE_ENV") != "test" or not os.environ.get("DATABASE_URL"):
        pytest.skip("Base de test absente.")
    conn = psycopg.connect(os.environ["DATABASE_URL"])
    try:
        cur = conn.cursor()
        cur.execute("SELECT to_regclass('public.profils_types') IS NOT NULL")
        if not cur.fetchone()[0]:
            pytest.fail("Migration 028 non appliquée sur la base de test.")
        cur.executemany("INSERT INTO profils (email, nom, role) VALUES (%s, %s, 'administrateur')",
                        [(A1, "A1"), (A2, "A2")])
        cur.executemany("INSERT INTO profils (email, nom, role, profil_type) VALUES (%s, %s, 'lecture', %s)",
                        [(DS, "DS", "DS"), (RH, "RH", "RESP_RH_PAIE"), (COPRO, "Copro", "RESP_COPRO"), (LECT, "L", "LECT_RM")])
        cur.execute("INSERT INTO profils (email, nom, role) VALUES (%s, 'Ancien', 'collaborateur')", (ANCIEN,))
        cur.executemany("INSERT INTO residences (id, libelle, dossier_pennylane) VALUES (%s, %s, %s)",
                        [("RES-D01", "D1", "DD-1"), ("RES-D02", "D2", "DD-2")])
        for e in (DS, ANCIEN):
            cur.execute("INSERT INTO parcs (utilisateur_email, residence_id) VALUES (%s, 'RES-D01')", (e,))
        contenu = {"residence": {"dossier": "DD-1"}, "compta": {"2026-01": {"641": "10", "706": "50"}},
                   "ecritures": [["E1", "2026-01-31", "OD", "P1", "641", "Salaires", 1000],
                                 ["E2", "2026-01-31", "VT", "P2", "706", "Ventes", -5000]],
                   "tresorerie": {"banques": {"512": {"2026-01": [1, 2, 3, 4, 5]}}, "position": {"2026-01": [1, 2, 3]}}}
        cur.execute("INSERT INTO donnees_residences (residence_id, contenu, empreinte) VALUES ('RES-D01', %s, 'x')", (json.dumps(contenu),))
        cur.execute("INSERT INTO comptes_bancaires (dossier, compte, role) VALUES ('DD-1', '512', 'principal')")
        cur.execute("INSERT INTO dsn_etablissements (siret, dossier) VALUES ('12345678900011', 'DD-1')")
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


def un(cur, sql, params=None):
    cur.execute(sql, params)
    return cur.fetchone()[0]


def test_profils_de_depart_et_type_de_compte(jeu):
    cur = connecte(jeu, A1)
    assert un(cur, "SELECT count(*) FROM profils_types") >= 14
    assert un(cur, "SELECT count(*) FROM droits_domaines") == 9
    # le type de compte suit le profil (saisi « lecture », le profil DS est collaborateur)
    assert un(cur, "SELECT role FROM profils WHERE email = %s", (DS,)) == "collaborateur"
    assert un(cur, "SELECT role FROM profils WHERE email = %s", (LECT,)) == "lecture"
    # changer le type de compte d'un profil change celui de ses comptes
    cur.execute("UPDATE profils_types SET type_compte = 'lecture' WHERE code = 'DS'")
    assert un(cur, "SELECT role FROM profils WHERE email = %s", (DS,)) == "lecture"
    # un compte lecture ne dépasse jamais « consulter »
    assert un(cur, "SELECT niveau_pour(%s, 'BUDGET')", (DS,)) == "consulter"


def test_niveaux_profil_exception_et_comptes_historiques(jeu):
    cur = connecte(jeu, A1)
    assert un(cur, "SELECT niveau_pour(%s, 'SOCIAL')", (DS,)) == "aucun"
    assert un(cur, "SELECT niveau_pour(%s, 'BUDGET')", (DS,)) == "modifier"
    assert un(cur, "SELECT niveau_pour(%s, 'SOCIAL')", (RH,)) == "modifier"
    assert un(cur, "SELECT niveau_pour(%s, 'SOCIAL')", (ANCIEN,)) is None  # sans profil : règles historiques
    assert un(cur, "SELECT niveau_pour(%s, 'SOCIAL')", (A2,)) == "valider"
    cur.execute("INSERT INTO comptes_domaines (email, domaine, niveau) VALUES (%s, 'SOCIAL', 'consulter')", (DS,))
    assert un(cur, "SELECT niveau_pour(%s, 'SOCIAL')", (DS,)) == "consulter"
    d = un(cur, "SELECT droits_effectifs()")
    assert d[DS]["SOCIAL"] == "consulter" and d[COPRO]["LOYERS"] == "modifier"
    refuse(jeu, connecte(jeu, DS), "SELECT droits_effectifs()")
    refuse(jeu, connecte(jeu, DS), "INSERT INTO comptes_domaines (email, domaine, niveau) VALUES (%s, 'SOCIAL', 'valider')", (DS,))


def test_perimetre_tous(jeu):
    assert un(connecte(jeu, DS), "SELECT count(*) FROM residences WHERE id LIKE 'RES-D%%'") == 1  # son parc
    assert un(connecte(jeu, COPRO), "SELECT count(*) FROM residences WHERE id LIKE 'RES-D%%'") == 2  # profil « tous »
    cur = connecte(jeu, A1)
    cur.execute("UPDATE profils SET perimetre_tous = true WHERE email = %s", (DS,))
    assert un(connecte(jeu, DS), "SELECT count(*) FROM residences WHERE id LIKE 'RES-D%%'") == 2  # réglage du compte


def test_lecture_et_ecriture_par_domaine(jeu):
    # DS : trésorerie en consultation
    ds = connecte(jeu, DS)
    assert un(ds, "SELECT count(*) FROM comptes_bancaires WHERE dossier = 'DD-1'") == 1
    cur = connecte(jeu, A1)
    cur.execute("INSERT INTO comptes_domaines (email, domaine, niveau) VALUES (%s, 'TRESORERIE', 'aucun')", (DS,))
    assert un(connecte(jeu, DS), "SELECT count(*) FROM comptes_bancaires") == 0  # exception : plus rien
    # Copropriété : pas de budget ni de social
    copro = connecte(jeu, COPRO)
    assert un(copro, "SELECT count(*) FROM comptes_bancaires") == 0
    refuse(jeu, copro, "INSERT INTO ecarts_suivi (dossier) VALUES ('DD-1')")
    # Historique : un collaborateur sans profil garde les règles des lots précédents
    assert un(connecte(jeu, ANCIEN), "SELECT count(*) FROM comptes_bancaires") == 1


def test_social_ouvert_par_le_profil(jeu):
    assert un(connecte(jeu, ANCIEN), "SELECT count(*) FROM dsn_etablissements") == 0  # réservé aux administrateurs
    assert un(connecte(jeu, DS), "SELECT count(*) FROM dsn_etablissements") == 0
    assert un(connecte(jeu, RH), "SELECT count(*) FROM dsn_etablissements") == 1  # profil RH et paie, tout le parc
    rh = connecte(jeu, RH)
    rh.execute("INSERT INTO dsn_etablissements (siret, dossier) VALUES ('12345678900029', 'DD-2')")
    assert rh.rowcount == 1
    cur = connecte(jeu, A1)
    cur.execute("INSERT INTO comptes_domaines (email, domaine, niveau) VALUES (%s, 'SOCIAL', 'consulter')", (DS,))
    ds = connecte(jeu, DS)
    assert un(ds, "SELECT count(*) FROM dsn_etablissements") == 1  # seulement son parc
    ds.execute("UPDATE dsn_etablissements SET dossier = 'DD-1' WHERE siret = '12345678900011'")
    assert ds.rowcount == 0  # consultation seule
    refuse(jeu, ds, "INSERT INTO dsn_etablissements (siret, dossier) VALUES ('12345678900037', 'DD-1')")


def test_chiffres_publies_masques(jeu):
    ds = connecte(jeu, DS)
    assert un(ds, "SELECT count(*) FROM donnees_residences") == 0  # lecture directe fermée sans social
    ds.execute("SELECT residence_id, contenu FROM donnees_residences_lire()")
    lignes = ds.fetchall()
    assert [l[0] for l in lignes] == ["RES-D01"]
    c = lignes[0][1]
    assert [e[4] for e in c["ecritures"]] == ["706"] and c["masque_social"] is True
    assert c["compta"]["2026-01"]["641"] == "10"  # totaux par compte conservés : le résultat reste juste
    assert c["tresorerie"]["banques"]["512"]  # trésorerie consultable par le DS
    rh = connecte(jeu, RH)
    rh.execute("SELECT contenu FROM donnees_residences_lire() WHERE residence_id = 'RES-D01'")
    c = rh.fetchone()[0]
    assert len(c["ecritures"]) == 2 and c["tresorerie"]["banques"] == {} and c["masque_tresorerie"] is True
    an = connecte(jeu, ANCIEN)
    assert un(an, "SELECT count(*) FROM donnees_residences WHERE residence_id = 'RES-D01'") == 1  # historique
    an.execute("SELECT contenu FROM donnees_residences_lire()")
    assert len(an.fetchone()[0]["ecritures"]) == 2
    refuse(jeu, connecte(jeu, None), "SELECT count(*) FROM donnees_residences_lire()")  # personne non connectée


def test_validation_reservee_au_niveau_valider(jeu):
    cur = connecte(jeu, A1)
    cur.execute("INSERT INTO loyers_habilitations (email) VALUES (%s)", (COPRO,))
    copro = connecte(jeu, COPRO)
    copro.execute("INSERT INTO loyers_negociations (dossier, objet, montant_annuel, mois_effet) VALUES ('DD-1', 'Baisse', 100000, '2026-07') RETURNING id")
    nid = copro.fetchone()[0]
    refuse(jeu, copro, "SELECT loyers_valider_negociation(%s)", (nid,))  # niveau « modifier » seulement
    cur = connecte(jeu, A1)
    cur.execute("INSERT INTO comptes_domaines (email, domaine, niveau) VALUES (%s, 'LOYERS', 'valider')", (COPRO,))
    copro = connecte(jeu, COPRO)
    copro.execute("SELECT loyers_valider_negociation(%s)", (nid,))
    assert un(copro, "SELECT statut FROM loyers_negociations WHERE id = %s", (nid,)) == "validee"


def test_garde_fous_administrateurs(jeu):
    a1 = connecte(jeu, A1)
    refuse(jeu, a1, "UPDATE profils SET role = 'collaborateur' WHERE email = %s", (A1,))
    refuse(jeu, a1, "UPDATE profils SET actif = false WHERE email = %s", (A1,))
    refuse(jeu, a1, "UPDATE profils SET profil_type = 'DS' WHERE email = %s", (A1,))
    # deux administrateurs : retirer l'autre est refusé
    refuse(jeu, a1, "UPDATE profils SET actif = false WHERE email = %s", (A2,), errors.CheckViolation)
    refuse(jeu, a1, "DELETE FROM profils WHERE email = %s", (A2,), errors.CheckViolation)
    a1.execute("INSERT INTO profils (email, nom, role, profil_type) VALUES (%s, 'A3', 'lecture', 'CDG')", (A3,))
    assert un(a1, "SELECT role FROM profils WHERE email = %s", (A3,)) == "administrateur"
    a1.execute("UPDATE profils SET actif = false WHERE email = %s", (A2,))  # il en reste deux
    assert a1.rowcount == 1
    a1.execute("UPDATE profils SET nom = 'Nouveau nom' WHERE email = %s", (A1,))  # le reste de son compte se modifie
    assert a1.rowcount == 1


def test_journal_et_droits_de_la_personne(jeu):
    a1 = connecte(jeu, A1)
    a1.execute("UPDATE profils SET code = 'DS-001', libelle = 'Directeur de site Lyon' WHERE email = %s", (DS,))
    a1.execute("INSERT INTO comptes_pages (email, page, visible) VALUES (%s, 'tr_banques', false)", (DS,))
    a1.execute("SELECT objet, action, par FROM droits_journal WHERE objet IN ('profils', 'comptes_pages') ORDER BY id DESC LIMIT 2")
    assert a1.fetchall() == [("comptes_pages", "insert", A1), ("profils", "update", A1)]
    assert un(connecte(jeu, DS), "SELECT count(*) FROM droits_journal") == 0  # journal réservé aux administrateurs
    m = un(connecte(jeu, DS), "SELECT mes_droits()")
    assert m["code"] == "DS-001" and m["profil_type"] == "DS" and m["perimetre_tous"] is False
    assert m["domaines"]["SOCIAL"] == "aucun" and m["pages"] == {"tr_banques": False}
    assert m["pages_domaines"]["so_import"] == "SOCIAL"
    m = un(connecte(jeu, LECT), "SELECT mes_droits()")
    assert m["pages"] == {"externes": False, "parametres": False, "prompts": False}
    assert un(connecte(jeu, ANCIEN), "SELECT mes_droits()")["domaines"]["SOCIAL"] is None
    refuse(jeu, connecte(jeu, None), "SELECT mes_droits()")
