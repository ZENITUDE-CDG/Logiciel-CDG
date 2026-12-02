"""Lot 41 en ligne (base simulée, données fictives) : budget lu dans la base, saisie envoyée à la base selon les blocs
du rôle, actions du workflow par la fonction budget_etape, migration 024 absente. Ignorés sans Playwright.
"""
import json
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE))
from test_lot18b_page import demarrer, site  # noqa: E402,F401

MOIS = 12


def tables41(roles):
    z = [0] * MOIS
    return {
        "budget_parametres": [{"id": 1, "seuil_commentaire_pct": 10, "seuil_commentaire_eur": 500000, "seuil_variation_pct": 15, "seuil_coherence_pts": 10,
                               "seuil_mediane_pct": 30, "tolerance_historique": 5, "comptes": {"salaires": "6411", "charges": "645", "fees": {"*": "6113"}, "loyers": "6132"},
                               "segments": [{"code": "HEB", "libelle": "Hébergement"}]}],
        "budget_campagnes": [{"id": 1, "libelle": "Budget 2026-2027", "debut": "2026-10", "statut": "ouverte", "echeances": {}}],
        "budget_versions": [{"id": 7, "campagne_id": 1, "dossier": "DEMO-2001", "numero": 1, "statut": "travail", "etape": "contributions", "mois_debut": "2026-10",
                             "mois_fin": "2027-09", "nb_mois": MOIS, "base": {}}],
        "budget_contributions": [{"id": i + 1, "version_id": 7, "dossier": "DEMO-2001", "service": s, "statut": "en_cours"} for i, s in enumerate(["rm", "rh", "ds", "dr"])],
        "budget_lignes": [{"id": 1, "version_id": 7, "dossier": "DEMO-2001", "compte": "706", "ligne_cr": "CT_SEJ", "bloc": "CA", "mode": "saisie", "params": {}, "montants": [100000] * MOIS, "reference": 1200000, "commentaire": "", "piece": ""},
                          {"id": 2, "version_id": 7, "dossier": "DEMO-2001", "compte": "615", "ligne_cr": "DIVERS", "bloc": "CF", "mode": "saisie", "params": {}, "montants": [5000] * MOIS, "reference": 60000, "commentaire": "", "piece": ""}],
        "budget_activite": [], "budget_rh": [], "budget_hypotheses": [], "budget_arbitrages": [], "budget_notifications": [], "budget_journal": [],
        "budget_roles": [{"email": "admin@exemple.invalid", "role": r} for r in roles], "budget_blocs": [],
    }


def test_en_ligne_saisie_par_bloc_et_depot(site):
    pg, erreurs = demarrer(site, role="collaborateur", tables_en_plus=tables41(["rm"]))
    pg.evaluate("window.appels = []; ZCLIENT.rpc = function (n, a) { appels.push([n, a]); return Promise.resolve({ data: 7, error: null }); }; true")
    pg.evaluate("choisir('DEMO-2001'); allerA('budgets', 'bu_saisie')")
    assert pg.evaluate("D.lot41") is True and pg.evaluate("buCdg()") is False
    pg.click("[data-bu-bloc='CA']")
    assert pg.locator(".bu-grille input").count() == MOIS  # son bloc : saisissable
    cel = pg.locator("tr[data-bu-c='706'] input[data-k='3']")
    cel.fill("1 050")
    cel.press("Tab")
    pg.click("#bu-sauver")
    pg.wait_for_timeout(300)
    maj = [q for q in pg.evaluate("journalBase") if q["table"] == "budget_lignes" and q["op"] == "update"]
    assert maj and maj[-1]["valeurs"]["montants"][3] == 105000 and ["id", 1] in maj[-1]["filtres"]
    pg.click("[data-bu-bloc='CF']")
    assert pg.locator(".bu-grille input").count() == 0  # bloc d'un autre service : grisé
    pg.click("[data-bu-bloc='CA']")
    pg.click("[data-bu-dep='rm']")
    pg.click("#bu-mod-txt-ok")
    pg.wait_for_timeout(300)
    assert pg.evaluate("appels")[-1] == ["budget_etape", {"p_version": 7, "p_action": "deposer", "p_service": "rm", "p_commentaire": ""}]
    pg.evaluate("allerA('budgets', 'bu_pilotage')")
    assert pg.locator("#bu-camp-nv2").count() == 0 and pg.locator("[data-bu-act]").count() == 0  # actions du CDG masquées
    assert erreurs == []


def test_en_ligne_migration_absente(site):
    pg, erreurs = demarrer(site, role="administrateur")
    pg.evaluate("D.lot41 = false; choisir('GROUPE'); allerA('budgets', 'bu_pilotage')")
    assert "Migration 024 non appliquée" in pg.inner_text("#contenu")
    assert erreurs == []
