"""Lot 46 dans un vrai navigateur (données fictives, base simulée) : seniors et petit-déjeuner depuis l'export Mews.

- colonnes « Capacity GLS », « Occupied in GLS », CA seniors (hébergement, restauration, autres), CA et volume
  petit-déjeuner reconnues par leur intitulé renommé ou par les catégories comptables listées ;
- l'hôtelier = total - seniors (capacité, nuitées, CA hébergement, restauration, CA hôtelier) ; lots = capacité / jours ;
- cellule senior ou petit-déjeuner vide = 0, sans « cellule vide » signalée ;
- ventilation faite une seule fois par résidence et par mois (feuille KPI + feuille réservations) ;
- clients présents et réservations hôteliers = total - seniors (GLS) ;
- contrôles seniors : nuitées seniors > capacité seniors.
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
           "Total operating revenue (Accounting category classification name: Wellness)", "Guests present by age category",
           "Capacity GLS", "Occupied in GLS", "CA hebergement seniors", "CA restauration seniors", "CA autres seniors",
           "CA PDJ hotel", "PDJ servis hotel", "Clients presents seniors"]
KPI = [ENTETES,
       # Tourisme : colonnes seniors vides (= 0)
       ["DEMO-2001 - Hôtel du Port (fictif)", NOV, 1500, 900, 60000, 70000, 8000, 0, 1200, None, None, None, None, None, 3000, 300, None],
       # Mixte : 3 000 de capacité dont 1 200 seniors
       ["DEMO-2008 - Résidence mixte (fictif)", NOV, 3000, 2100, 150000, 175000, 12000, 0, 2500, 1200, 1100, 90000, 4000, 1500, 2500, 250, 1150],
       # Seniors : nuitées seniors > capacité seniors -> contrôle
       ["DEMO-2003 - Résidence seniors (fictif)", NOV, 600, 650, 40000, 41000, 1000, 0, 700, 600, 650, 40000, 1000, 0, 0, 0, 700]]
RESA = [["Property name", "Business day item consumed time - Month/Year", "Nombre de Reservation ID (billItem)", "Reservations seniors"],
        ["DEMO-2001 - Hôtel du Port (fictif)", NOV, 310, None], ["DEMO-2008 - Résidence mixte (fictif)", NOV, 220, 40],
        ["DEMO-2003 - Résidence seniors (fictif)", NOV, 20, 20]]
CLASSEUR = {"Export info": [["Date range", "Last month"]], "Test KPI - CDG": KPI, "Test KPI - CDG - Reservations": RESA}


def lignes_js(classeur=CLASSEUR):
    return ("(() => { const C = " + json.dumps(classeur, ensure_ascii=False) + ";"
            " Object.keys(C).forEach(n => C[n].forEach(l => { if (l[1] && /^\\d{4}-\\d{2}-\\d{2}$/.test(l[1])) l[1] = new Date(l[1] + 'T00:00:00'); }));"
            " const L = C['Export info']; L.classeur = C; return L; })()")


def demarrer46(site):
    t = tables()
    t["residence_modele"] = t["residence_modele"] + [{"dossier": "DEMO-2008", "modele": "MIXTE"}]
    t["mesures_importees"] = []
    return demarrer(site, tables_en_plus=t)


def valider(pg, gid, classeur=CLASSEUR):
    pg.evaluate(f"window.L = {lignes_js(classeur)}; true")
    return pg.evaluate(f"validerExportMewsBi(L, perimetre('{gid}'))")


def test_seniors_et_petit_dejeuner_ventiles(site):
    pg, erreurs = demarrer46(site)
    gid = groupe(pg, "DEMO-2001", "DEMO-2003", "DEMO-2008")
    page(pg, "import", "externes", gid)
    R = valider(pg, gid)
    assert R["erreurs"] == []
    v = {(x["dossier"], x["mesure"]): x["valeur"] for x in R["valeurs"]}
    # Mixte : hôtelier = total - seniors
    m = "DEMO-2008"
    assert v[(m, "LN_DISPONIBLES")] == 3000 and v[(m, "LN_DISPO_SEN")] == 1200 and v[(m, "LN_DISPO_HOT")] == 1800
    assert v[(m, "LOTS_HOT")] == 60 and v[(m, "LOTS_SEN")] == 40 and v[(m, "LOTS_SEN_OCC")] == pytest.approx(36.67)
    assert v[(m, "LN_VENDUES")] == 2100 and v[(m, "NUITEES_SEN")] == 1100 and v[(m, "LN_VENDUES_HOT")] == 1000
    assert v[(m, "CA_MEWS_HEB_SEN")] == 90000 and v[(m, "CA_MEWS_HEB_HOT")] == 60000
    assert v[(m, "CA_RESTO_SEN")] == 4000 and v[(m, "CA_MEWS_PDJ")] == 2500 and v[(m, "COUVERTS_PDJ")] == 250
    assert v[(m, "CA_MEWS_RESTO")] == 12000 - 4000 - 2500
    assert v[(m, "CA_MEWS_TOTAL")] == 175000 and v[(m, "CA_MEWS_HOTELIER")] == 175000 - 90000 - 4000 - 1500
    # Clients et réservations hôteliers = total - seniors (catégories d'espace GLS)
    assert v[(m, "NB_SEJOURS")] == 180 and v[(m, "NUITEES_CLIENTS")] == 1350
    assert v[("DEMO-2003", "NB_SEJOURS")] == 0 and v[("DEMO-2003", "NUITEES_CLIENTS")] == 0
    # Tourisme : colonnes seniors vides = 0, aucune donnée senior (non suivie par le modèle), pas de cellule vide signalée
    t = "DEMO-2001"
    assert v[(t, "LN_DISPO_HOT")] == 1500 and v[(t, "CA_MEWS_HEB_HOT")] == 60000 and v[(t, "CA_MEWS_HOTELIER")] == 70000
    assert v[(t, "COUVERTS_PDJ")] == 300 and v[(t, "CA_MEWS_RESTO")] == 5000 and (t, "LN_DISPO_SEN") not in v
    assert R["manquantes"] == 0
    # Une seule valeur par résidence, mois et donnée (feuille réservations comprise)
    cles = [(x["dossier"], x["mois"], x["mesure"]) for x in R["valeurs"]]
    assert len(cles) == len(set(cles))
    motifs = " | ".join(a["motif"] for a in R["avertissements"])
    assert "nuitées seniors (650) supérieures à la capacité seniors (600)" in motifs
    assert "colonne attendue absente" not in motifs and "non reconnue" not in motifs
    assert erreurs == []
    pg.close()


def test_intitules_non_renommes(site):
    """Colonnes non renommées dans Mews : reconnues par les catégories comptables de leur filtre."""
    pg, erreurs = demarrer46(site)
    gid = groupe(pg, "DEMO-2008")
    page(pg, "import", "externes", gid)
    C = json.loads(json.dumps(CLASSEUR))
    C["Test KPI - CDG - Reservations"][0][3] = "Nombre de Reservation ID (billItem) (Space category name: Studio - GLS)"
    C["Test KPI - CDG"][0][16] = "Guests present by age category (Space category name: Studio - GLS)"
    C["Test KPI - CDG"][0][11:16] = [
        "Total operating revenue (Accounting category name: HEBERGEMENT - SENIOR, REMISE - SENIOR)",
        "Total operating revenue (Accounting category name: PETIT DEJEUNER - SENIOR, RESTAURATION RESIDENT - SENIOR)",
        "Total operating revenue (Accounting category name: FRAIS DE DOSSIER - SENIOR, JETON LAVERIE - SENIOR)",
        "Total operating revenue (Accounting category name: Petit-déjeuner, Petit-déjeuner enfant)",
        "Product volume (Accounting category name: Petit-déjeuner, Petit-déjeuner enfant)"]
    R = valider(pg, gid, C)
    assert R["erreurs"] == []
    v = {(x["dossier"], x["mesure"]): x["valeur"] for x in R["valeurs"]}
    assert v[("DEMO-2008", "CA_MEWS_HEB_SEN")] == 90000 and v[("DEMO-2008", "CA_RESTO_SEN")] == 4000
    assert v[("DEMO-2008", "CA_MEWS_PDJ")] == 2500 and v[("DEMO-2008", "COUVERTS_PDJ")] == 250
    assert v[("DEMO-2008", "CA_MEWS_TOTAL")] == 175000 and v[("DEMO-2008", "CA_MEWS_HOTELIER")] == 79500
    assert v[("DEMO-2008", "NB_SEJOURS")] == 180 and v[("DEMO-2008", "NUITEES_CLIENTS")] == 1350
    assert erreurs == []
    pg.close()


def test_depot_enregistre_une_fois(site):
    pg, erreurs = demarrer46(site)
    gid = groupe(pg, "DEMO-2001", "DEMO-2003", "DEMO-2008")
    page(pg, "import", "externes", gid)
    pg.evaluate("""(C) => { window.XLSX = { read: function () { return { SheetNames: Object.keys(C), Sheets: C }; },
      utils: { sheet_to_json: function (s) { return s; } } }; }""", CLASSEUR)
    pg.set_input_files("#imp-fichier", files=[{"name": "Test_KPI_-_CDG.xlsx", "mimeType": "application/octet-stream", "buffer": b"fictif"}])
    pg.wait_for_selector("#cons-resultat")
    n = pg.evaluate("etat.import.R.valeurs.length")
    pg.click("#cons-ok")
    pg.wait_for_function("!document.getElementById('cons-resultat')")
    assert len(pg.evaluate("tablesTest.mesures_importees")) == n and pg.evaluate("tablesTest.depots_kpi.length") == 1
    assert erreurs == []
    pg.close()
