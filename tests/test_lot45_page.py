"""Lot 45 dans un vrai navigateur (données fictives, base simulée) : dépôt direct de l'export du tableau de bord Mews.

- export reconnu (onglet « Export info », feuilles « Property name ») ; un consolidé ou un fichier quelconque reste refusé ;
- rattachement par le code placé avant le tiret : code Mews de la fiche Société, sinon code de la résidence ;
  résidence inconnue listée sans bloquer ;
- colonnes reconnues par leur intitulé ; ventilation hôtelier / total selon le modèle de suivi ; lots = capacité / jours ;
- contrôles : aucune nuitée, CA hébergement > CA total, absente des réservations ; enregistrement par l'aperçu habituel.
Tous les noms et chiffres sont fictifs. Ignorés si Playwright n'est pas installé.
"""
import datetime
import json
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
from test_lot18b_page import demarrer, site  # noqa: E402,F401
from test_lot20_page import groupe, page, tables  # noqa: E402

NOV = datetime.date(2026, 11, 1).isoformat()
ENTETES = ["Property name", "Business day item consumed time - Month/Year", "Total spaces", "Somme de Occupied",
           "Total operating revenue (Accounting category classification name: Accommodation)",
           'Total operating revenue: "Accounting category classification name: n’est pas ExternalRevenue"',
           "Total operating revenue (Accounting category classification name: FoodAndBeverage)",
           "Total operating revenue (Accounting category classification name: Wellness)", "Guests present by age category"]
KPI = [ENTETES,
       ["TPA - Les Terrasses du Port (fictif)", NOV, 1500, 900, 60000.5, 70000.25, 5000, 0, 1200],     # code Mews de la fiche
       [" DEMO-2002 - Le Belvédère (fictif) ", NOV, 1200, 0, 100, 90, 0, 0, 0],                         # code résidence ; contrôles
       ["DEMO-2003 - Résidence seniors (fictif)", NOV, 600, 300, 20000, 21000, 0, 0, 350],              # modèle Seniors
       ["ZZZ - Résidence inconnue (fictif)", NOV, 999, 1, 1, 1, 0, 0, 1]]
RESA = [["Property name", "Business day item consumed time - Month/Year", "Nombre de Reservation ID (billItem)"],
        ["TPA - Les Terrasses du Port (fictif)", NOV, 310], ["DEMO-2003 - Résidence seniors (fictif)", NOV, 12]]
CLASSEUR = {"Export info": [["Exported at", "fictif"], [], ["Filters"], ["Date range", "Last month"]],
            "Test KPI - CDG": KPI, "Test KPI - CDG - Reservations": RESA}


def lignes_js():
    """Classeur simulé tel que lireFichierImport le rend (dates en objets Date, comme XLSX avec cellDates)."""
    return ("(() => { const C = " + json.dumps(CLASSEUR, ensure_ascii=False) + ";"
            " Object.keys(C).forEach(n => C[n].forEach(l => { if (l[1] && /^\\d{4}-\\d{2}-\\d{2}$/.test(l[1])) l[1] = new Date(l[1] + 'T00:00:00'); }));"
            " const L = C['Export info']; L.classeur = C; return L; })()")


def demarrer45(site):
    t = tables()
    t["residences"][0]["code_mews"] = "TPA"  # DEMO-2001 : code Mews renseigné dans la fiche Société
    t["mesures_importees"] = []
    return demarrer(site, tables_en_plus=t)


def test_export_mews_reconnu_et_ventile(site):
    pg, erreurs = demarrer45(site)
    gid = groupe(pg, "DEMO-2001", "DEMO-2002", "DEMO-2003")
    page(pg, "import", "externes", gid)
    pg.evaluate(f"window.L = {lignes_js()}; true")
    assert pg.evaluate("estExportMewsBi(L)") is True and pg.evaluate("estModeleKpi(L)") is False
    assert pg.evaluate("estExportMewsBi(Object.assign([['Résidence (nom Mews)']], { classeur: { 'Données KPI': [['Résidence (nom Mews)', 'Mois']] } }))") is False
    assert pg.evaluate("codeMewsDe('DNNZS- Quality Aparthotel (fictif)')") == "DNNZS"
    assert pg.evaluate("codeMewsDe('BDA - Hôtel-Résidences - Ville (fictif)')") == "BDA"
    assert pg.evaluate("codeMewsDe('RES-TEST')") == "RES-TEST" and pg.evaluate("codeMewsDe(' res-test ')") == "RES-TEST"
    R = pg.evaluate(f"validerExportMewsBi(L, perimetre('{gid}'))")
    assert R["erreurs"] == []
    v = {(x["dossier"], x["mesure"]): x["valeur"] for x in R["valeurs"]}
    # Tourisme : hôtelier et totaux ; lots = capacité / 30 jours
    assert v[("DEMO-2001", "LN_DISPO_HOT")] == 1500 and v[("DEMO-2001", "LN_DISPONIBLES")] == 1500 and v[("DEMO-2001", "LOTS_HOT")] == 50
    assert v[("DEMO-2001", "LN_VENDUES_HOT")] == 900 and v[("DEMO-2001", "LN_VENDUES")] == 900
    assert v[("DEMO-2001", "CA_MEWS_HEB_HOT")] == 60000.5 and v[("DEMO-2001", "CA_MEWS_HOTELIER")] == 70000.25 and v[("DEMO-2001", "CA_MEWS_TOTAL")] == 70000.25
    assert v[("DEMO-2001", "NUITEES_CLIENTS")] == 1200 and v[("DEMO-2001", "NB_SEJOURS")] == 310 and v[("DEMO-2001", "CA_MEWS_SPA")] == 0
    assert all(x["mois"] == "2026-11" for x in R["valeurs"])
    # Seniors (lot 46 : tout vient de Mews) : totaux importés ; sans colonnes seniors, rien n'est retranché ;
    # le spa n'est pas suivi par ce modèle
    assert v[("DEMO-2003", "LN_VENDUES")] == 300 and v[("DEMO-2003", "CA_MEWS_TOTAL")] == 21000
    assert ("DEMO-2003", "CA_MEWS_SPA") not in v and R["ignorees"] > 0
    motifs = " | ".join(a["motif"] for a in R["avertissements"])
    assert "1 résidence(s) Mews sans correspondance" in motifs and "ZZZ" in motifs
    assert "aucune nuitée vendue" in motifs and "CA hébergement supérieur au CA total" in motifs and "absente de l’onglet des réservations" in motifs
    assert "CA_MEWS_FB absente ou désactivée dans le catalogue" in motifs and "Last month" in motifs
    assert erreurs == []
    pg.close()


def test_export_mews_depose_et_enregistre(site):
    pg, erreurs = demarrer45(site)
    gid = groupe(pg, "DEMO-2001", "DEMO-2002", "DEMO-2003")
    page(pg, "import", "externes", gid)
    assert "export Excel du tableau de bord Mews" in pg.inner_text("#mod-bloc")
    pg.evaluate("""(C) => { window.XLSX = { read: function () { return { SheetNames: Object.keys(C), Sheets: C }; },
      utils: { sheet_to_json: function (s) { return s; } } }; }""", CLASSEUR)
    pg.set_input_files("#imp-fichier", files=[{"name": "Test_KPI_-_CDG.xlsx", "mimeType": "application/octet-stream", "buffer": b"fictif"}])
    pg.wait_for_selector("#cons-resultat")
    texte = pg.inner_text("#cons-resultat")
    assert "export du tableau de bord Mews" in texte and "Points d’attention" in texte and "Dépôt refusé" not in texte
    n = pg.evaluate("etat.import.R.valeurs.length")
    pg.click("#cons-ok")
    pg.wait_for_function("!document.getElementById('cons-resultat')")
    assert len(pg.evaluate("tablesTest.mesures_importees")) == n and pg.evaluate("tablesTest.depots_kpi.length") == 1
    # Redépôt identique : rien de nouveau
    pg.set_input_files("#imp-fichier", files=[{"name": "Test_KPI_-_CDG.xlsx", "mimeType": "application/octet-stream", "buffer": b"fictif"}])
    pg.wait_for_selector("#cons-resultat")
    assert pg.evaluate("etat.import.R.valeurs.length") == 0 and pg.query_selector("#cons-ok") is None
    assert erreurs == []
    pg.close()


def test_export_mews_refus(site):
    pg, erreurs = demarrer45(site)
    gid = groupe(pg, "DEMO-2001")
    page(pg, "import", "externes", gid)
    # Aucune résidence rattachée dans le périmètre : refus explicite
    pg.evaluate(f"window.L = {lignes_js()}; true")
    R = pg.evaluate("(() => { const C = L.classeur; C['Test KPI - CDG'] = C['Test KPI - CDG'].filter((l, i) => i === 0 || /ZZZ/.test(l[0])); C['Test KPI - CDG - Reservations'] = [C['Test KPI - CDG - Reservations'][0]]; return validerExportMewsBi(L, perimetre('GR-TEST')); })()")
    assert "aucune résidence de l’export n’est rattachée" in R["erreurs"][0]["motif"]
    # Colonne du mois absente
    pg.evaluate(f"window.L = {lignes_js()}; true")
    R = pg.evaluate("(() => { L.classeur['Test KPI - CDG'][0][1] = 'Autre'; return validerExportMewsBi(L, perimetre('GR-TEST')); })()")
    assert any("colonne du mois introuvable" in e["motif"] for e in R["erreurs"])
    # Colonne en double
    pg.evaluate(f"window.L = {lignes_js()}; true")
    R = pg.evaluate("(() => { L.classeur['Test KPI - CDG'][0][3] = 'Total spaces'; return validerExportMewsBi(L, perimetre('GR-TEST')); })()")
    assert any("en double" in e["motif"] for e in R["erreurs"])
    assert erreurs == []
    pg.close()


def test_nouvelle_donnee_quand_toutes_les_residences_ont_un_modele(site):
    """Correctif : « Enregistrer » ne faisait rien (TypeError) quand le bouton « Proposer les modèles » était absent."""
    t = tables()
    t["residence_modele"] = [{"dossier": d, "modele": "TOURISME"} for d in [f"DEMO-200{i}" for i in range(1, 9)] + ["PENNY-TEST"]]
    pg, erreurs = demarrer(site, tables_en_plus=t)
    pg.evaluate("choisir('GROUPE'); allerA('administrer', 'parametres')")
    pg.wait_for_selector("#cat-nouv-don")
    assert pg.query_selector("#cat-proposer") is None
    pg.click("#cat-nouv-don")
    pg.fill("#cat-code", "CA_MEWS_FB")
    pg.fill("#cat-libelle", "CA restauration HT (F&B, fictif)")
    pg.select_option("#cat-unite", "euro")
    pg.select_option("#cat-signe", "signe")
    pg.check("input[name='cat-modele'][value='TOURISME']")
    pg.click("#cat-ok")
    pg.wait_for_selector("#cat-form", state="detached")
    x = pg.evaluate("tablesTest.kpi_catalogue.find(x => x.code === 'CA_MEWS_FB')")
    assert x and x["type"] == "donnee" and x["signe"] == "signe" and x["unite"] == "euro"
    assert erreurs == []
    pg.close()
