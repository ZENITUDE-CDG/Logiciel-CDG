"""Lot 39 en ligne (base simulée, données fictives) : loyers lus dans la base, écritures envoyées à la base, boutons
selon les droits (habilitation aux négociations), validation par la fonction loyers_valider_negociation,
migration 022 absente. Ignorés si Playwright n'est pas installé.
"""
import json
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE))
from zenitude.loyers import calcul as c  # noqa: E402
from test_lot18b_page import demarrer, site  # noqa: E402,F401

RPC = """window.appelsRpc = []; window.ZRPC = function (nom, args) { appelsRpc.push({ nom: nom, args: JSON.parse(JSON.stringify(args)) }); return Promise.resolve({ data: 1, error: null }); }; true;"""


def tables39(habilites=()):
    x = c.donnees_demo()
    return {"loyers_parametres": [dict(x["parametres"], id=1, seuil_pct=1, tva_defaut=0)],
            "loyers_hypotheses": [dict(h, taux_tva=float(h["taux_tva"])) for h in x["hypotheses"]],
            "loyers_paliers": x["paliers"], "loyers_officiel": x["officiels"], "loyers_residences": [],
            "loyers_negociations": [dict(n, cree_par="autre@exemple.invalid") for n in x["negociations"]], "loyers_suivi": [],
            "loyers_habilitations": [{"email": e} for e in habilites], "loyers_journal": []}


def brancher_rpc(pg):
    pg.evaluate(RPC)
    pg.evaluate("ZCLIENT.rpc = function (n, a) { return ZRPC(n, a); }; true")


def test_en_ligne_lecture_et_droits_du_collaborateur(site):
    pg, erreurs = demarrer(site, role="collaborateur", tables_en_plus=tables39())
    pg.evaluate("choisir('DEMO-2001'); allerA('loyers', 'lo_suivi')")
    assert pg.evaluate("D.lot39") is True
    t = pg.inner_text("#contenu")
    assert "Loyer négocié" in t and "Reste à payer" in t
    pg.evaluate("allerA('loyers', 'lo_references')")
    assert pg.query_selector("#lo-off-nv") is None and pg.query_selector("[data-lo-off-sup]") is None  # non habilité
    assert pg.query_selector("[data-lo-pal-nv]") is not None and pg.query_selector("[data-lo-hyp-sup]") is None
    pg.evaluate("choisir('DEMO-2003'); allerA('loyers', 'lo_negociations')")
    assert pg.query_selector("[data-lo-val]") is None and "seule une personne habilitée" in pg.inner_text("#contenu")
    pg.click("#lo-neg-nv")
    pg.fill("#lo-n-obj", "Proposition (fictif)")
    pg.fill("#lo-n-mnt", "220000")
    pg.fill("#lo-n-m", "2027-04")
    pg.click("#lo-mod-neg-ok")
    pg.wait_for_function("tablesTest.loyers_negociations.length === 3")
    ligne = pg.evaluate("tablesTest.loyers_negociations[2]")
    assert {k: ligne[k] for k in ("dossier", "montant_annuel", "mois_effet", "rendre_officielle")} == \
        {"dossier": "DEMO-2003", "montant_annuel": 22000000, "mois_effet": "2027-04", "rendre_officielle": True}
    assert "statut" not in ligne  # statut, auteur et dates posés par la base
    # Alerte commentée : ligne écrite dans loyers_suivi avec la clé et le montant de l'écart
    pg.evaluate("allerA('loyers', 'lo_alertes')")
    pg.click("[data-lo-com]")
    pg.fill("#lo-al-com", "Vu avec la comptabilité (fictif)")
    pg.click("#lo-mod-al-ok")
    pg.wait_for_function("tablesTest.loyers_suivi.length === 1")
    s = pg.evaluate("tablesTest.loyers_suivi[0]")
    assert s["cle"].startswith(("L2|DEMO-2003|", "L3|DEMO-2003|")) and s["dossier"] == "DEMO-2003" and s["statut"] == "a_traiter"
    pg.evaluate("allerA('loyers', 'lo_parametres')")
    assert "Lecture seule" in pg.inner_text("#contenu") and pg.query_selector("#lo-p-ok") is None
    assert erreurs == []
    pg.close()


def test_en_ligne_validation_par_la_fonction_de_la_base(site):
    pg, erreurs = demarrer(site, role="lecture", tables_en_plus=tables39(habilites=["admin@exemple.invalid"]))
    brancher_rpc(pg)
    pg.evaluate("choisir('DEMO-2003'); allerA('loyers', 'lo_negociations')")
    pg.click("[data-lo-val]")
    pg.click("#lo-mod-val-ok")
    pg.wait_for_function("appelsRpc.length === 1")
    assert pg.evaluate("appelsRpc[0]") == {"nom": "loyers_valider_negociation",
                                           "args": {"p_id": 2, "p_hypothese": None, "p_officielle": True, "p_commentaire": ""}}
    pg.evaluate("allerA('loyers', 'lo_references')")
    assert pg.query_selector("#lo-off-nv") is not None  # habilitée : choisit le loyer officiel
    assert erreurs == []
    pg.close()


def test_en_ligne_migration_absente(site):
    pg, erreurs = demarrer(site)
    pg.evaluate("D.lot39 = false; choisir('GROUPE')")
    for page in ("lo_suivi", "lo_alertes", "lo_references", "lo_negociations", "lo_parametres"):
        pg.evaluate(f"allerA('loyers', '{page}')")
        assert "Migration 022 non appliquée" in pg.inner_text("#contenu")
    assert erreurs == []
    pg.close()


def test_en_ligne_import_par_la_fonction_de_la_base(site):
    """Lot 40 : l'import passe par loyers_importer (tout ou rien, droits de la personne)."""
    pg, erreurs = demarrer(site, tables_en_plus=tables39())
    brancher_rpc(pg)
    pg.evaluate("choisir('DEMO-2007'); allerA('loyers', 'lo_references')")
    c = {"Loyers": [["Code résidence", "Résidence", "Hypothèse", "Type", "Paiement", "Terme", "Décalage (mois)", "Première période", "TVA (%)", "À partir de", "Montant annuel HT (€)", "Motif"],
                    ["DEMO-2007", "", "Bail", "Loyer initial (bail)", "Mensuel", "À échoir", 1, "2025-10", 0, "2025-10", 100000, ""]],
         "Loyer officiel": [["Code résidence", "Résidence", "Hypothèse officielle", "À partir de", "Motif"], ["DEMO-2007", "", "Bail", "2025-10", ""]]}
    pg.evaluate("""(c) => { window.XLSX = { read: function () { return { SheetNames: Object.keys(c), Sheets: c }; }, utils: { sheet_to_json: function (s) { return s; } } }; return true; }""", c)
    pg.set_input_files("#lo-xl-imp", files=[{"name": "loyers.xlsx", "mimeType": "application/octet-stream", "buffer": b"fictif"}])
    pg.click("#lo-mod-imp-ok")
    pg.wait_for_function("appelsRpc.length === 1")
    a = pg.evaluate("appelsRpc[0]")
    assert a["nom"] == "loyers_importer"
    p = a["args"]["p"]
    assert [h["libelle"] for h in p["hypotheses"]] == ["Bail"] and p["hypotheses"][0]["id"] is None
    assert p["paliers"] == [{"cle_hyp": "DEMO-2007|bail", "mois_effet": "2025-10", "montant_annuel": 10000000, "motif": ""}]
    assert p["officiels"] == [{"cle_hyp": "DEMO-2007|bail", "dossier": "DEMO-2007", "mois_effet": "2025-10", "motif": ""}]
    assert erreurs == []
    pg.close()
