"""Lot 40 dans un vrai navigateur (données fictives) : import et export Excel des loyers, loyers à venir dans la
trésorerie prévisionnelle. Le lecteur Excel est simulé (window.XLSX) ; le fichier exporté est relu par openpyxl.
Ignorés si Playwright n'est pas installé.
"""
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")
openpyxl = pytest.importorskip("openpyxl")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
from test_lot39_page import ouvrir, site  # noqa: E402,F401

CLASSEUR = """(ds) => { var o = {}; loExportFeuilles(ds).forEach(function (f) { o[f.nom] = f.lignes.map(function (r) { return r.map(loValeurCellule); }); }); return o; }"""
LECTEUR = """(c) => { window.XLSX = { read: function () { return { SheetNames: Object.keys(c), Sheets: c }; }, utils: { sheet_to_json: function (s) { return s; } } }; return true; }"""


def importer(pg, classeur):
    pg.evaluate(LECTEUR, classeur)
    pg.set_input_files("#lo-xl-imp", files=[{"name": "loyers.xlsx", "mimeType": "application/octet-stream", "buffer": b"fictif"}])
    pg.wait_for_selector("#lo-mod-imp")
    return pg.inner_text("#lo-mod-imp")


def test_export_relu_par_excel_puis_reimport_sans_changement(site, tmp_path):
    pg, erreurs = ouvrir(site, "GROUPE")
    pg.evaluate("allerA('loyers', 'lo_references')")
    with pg.expect_download() as dl:
        pg.click("#lo-xl-exp")
    f = tmp_path / "loyers.xlsx"
    dl.value.save_as(str(f))
    wb = openpyxl.load_workbook(f)
    assert wb.sheetnames == ["Loyers", "Loyer officiel", "Lisez-moi"]
    lignes = list(wb["Loyers"].iter_rows(values_only=True))
    assert lignes[0][0] == "Code résidence" and len(lignes) == 1 + pg.evaluate("LO.pal.length")
    assert len(list(wb["Loyer officiel"].iter_rows(values_only=True))) == 1 + pg.evaluate("LO.off.length")
    # Le fichier relu tel quel ne change rien
    classeur = {n: [list(r) for r in wb[n].iter_rows(values_only=True)] for n in wb.sheetnames}
    texte = importer(pg, classeur)
    assert "ne change rien" in texte
    assert erreurs == []


def test_import_controle_tout_le_fichier_puis_applique(site):
    pg, erreurs = ouvrir(site, "GROUPE")
    pg.evaluate("allerA('loyers', 'lo_references')")
    ds = pg.evaluate("perimetre('GROUPE').dossiers")
    c = pg.evaluate(CLASSEUR, ds)
    avant = pg.evaluate("[LO.hyp.length, LO.pal.length, LO.off.length]")
    # Erreurs : type inconnu, mois illisible, définition incohérente (2e ligne de « Bail C »), résidence inconnue -> rien n'est importé
    mauvais = [list(r) for r in c["Loyers"]]
    mauvais.append(["DEMO-2007", "", "Bail 2007", "Loyer de rêve", "Mensuel", "À échoir", 0, "2026-01", 0, "2026-01", 1000, ""])
    mauvais.append(["DEMO-2007", "", "Bail B", "Loyer initial (bail)", "Mensuel", "À échoir", 0, "2026-01", 0, "janvier", 1000, ""])
    mauvais.append(["DEMO-2007", "", "Bail C", "Loyer initial (bail)", "Mensuel", "À échoir", 0, "2026-01", 0, "2026-01", 1000, ""])
    mauvais.append(["DEMO-2007", "", "Bail C", "Loyer initial (bail)", "Trimestriel", "À échoir", 0, "2026-01", 0, "2026-04", 1000, ""])
    mauvais.append(["XXX-0", "", "Bail", "Loyer initial (bail)", "Mensuel", "À échoir", 0, "2026-01", 0, "2026-01", 1000, ""])
    texte = importer(pg, dict(c, Loyers=mauvais))
    assert "4 erreurs : rien ne sera importé" in texte and "type inconnu" in texte and "résidence inconnue" in texte and "définition différente" in texte
    pg.click("#lo-mod-imp-ok")
    assert pg.evaluate("[LO.hyp.length, LO.pal.length, LO.off.length]") == avant
    # Fichier correct : une nouvelle hypothèse avec deux montants et son loyer officiel, un montant modifié
    bon = [list(r) for r in c["Loyers"]]
    bon.append(["DEMO-2007", "", "Bail 2007", "Loyer initial (bail)", "Trimestriel", "Échu", 1, "2025-10", 10, "2025-10", "120 000,00", "fictif"])
    bon.append(["DEMO-2007", "", "Bail 2007", "Loyer initial (bail)", "Trimestriel", "Échu", 1, "2025-10", 10, "2026-10", 123600, "Indexation"])
    i = next(k for k, r in enumerate(bon) if r[0] == "RES-001" or (r[0] or "").endswith("2001"))
    bon[i] = bon[i][:10] + [340000, "Avenant (fictif)"]
    off = [list(r) for r in c["Loyer officiel"]] + [["DEMO-2007", "", "Bail 2007", "2025-10", ""]]
    texte = importer(pg, dict(c, Loyers=bon, **{"Loyer officiel": off}))
    assert "Hypothèses créées" in texte and "Montants datés modifiés" in texte
    pg.click("#lo-mod-imp-ok")
    pg.wait_for_selector("#lo-mod-imp", state="detached")
    apres = pg.evaluate("[LO.hyp.length, LO.pal.length, LO.off.length]")
    assert apres == [avant[0] + 1, avant[1] + 2, avant[2] + 1]
    assert pg.evaluate("loAttendu('DEMO-2007', '2026-01')") == 1000000
    assert pg.evaluate("loEcheancesDues('DEMO-2007', '2026-02').map(function (x) { return x.ttc; })") == [3300000]  # oct.-déc., échu + 1 mois, TVA 10 %
    assert pg.evaluate("LO.journal.filter(function (j) { return j.dossier === 'DEMO-2007'; }).length") >= 4
    assert erreurs == []


def test_loyers_a_venir_dans_la_tresorerie(site):
    pg, erreurs = ouvrir(site, "DEMO-2006")
    pg.evaluate("etat.tpRef = '2026-11-01'; etat.tpHorizon = '60'")
    pg.evaluate("allerA('tresorerie', 'tr_previsions')")
    items = pg.evaluate("calculTreso({ dossiers: ['DEMO-2006'] }).residences[0].F.items.filter(function (x) { return x.type === 'loyer'; })")
    attendu = pg.evaluate("['2026-11', '2026-12'].map(function (m) { return loEcheancesDues('DEMO-2006', m)[0].ttc; })")
    assert [(x["date"], -x["montant"]) for x in items] == [("2026-11-01", attendu[0]), ("2026-12-01", attendu[1])]
    assert all(x["compte"] == "512" for x in items)
    pg.uncheck("#tp-loyers")
    assert pg.evaluate("calculTreso({ dossiers: ['DEMO-2006'] }).residences[0].F.items.filter(function (x) { return x.type === 'loyer'; }).length") == 0
    assert erreurs == []
