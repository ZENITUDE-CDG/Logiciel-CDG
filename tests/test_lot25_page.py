"""Lot 25 dans un vrai navigateur (données fictives) : paquet pour Claude et missions.

- les fichiers construits par la page (socleConstruire) sont exactement ceux de la référence Python
  (zenitude/socle/paquet.py), sur plusieurs périmètres et périodes, avec des anomalies fictives ajoutées ;
- le bouton télécharge un .zip complet (CSV, LISEZ-MOI.md, MISSION.md, synthese.xlsx lisible) ;
- missions : code, catégorie, livrables, versions (chaque modification crée une version), archivage, recherche, copie ;
- historique : chaque paquet reçoit une référence (citée dans LISEZ-MOI.md et MISSION.md avec l'empreinte des
  données) et le document produit se note ensuite.
Ignorés si Playwright n'est pas installé.
"""
import copy
import csv
import io
import pathlib
import sys
import zipfile

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
sys.path.insert(0, str(RACINE))
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
from zenitude import socle  # noqa: E402


def anomalies(donnees):
    """Ajoute à DEMO-2001 des écritures fictives qui déclenchent les contrôles C05 à C10."""
    d = copy.deepcopy(donnees)
    def e(i, date, j, piece, compte, lib, m, tiers=""):
        return [f"{piece}-{i}", date, j, piece, compte, lib, m, tiers, "", ""]
    d["ecritures"]["DEMO-2001"] += [
        e(1, "2026-03-12", "HA", "ZZ1", "401", "Linge (fictif)", 33300, "FOU-ZZ"), e(2, "2026-03-12", "HA", "ZZ1", "6135", "Linge (fictif)", -33300),
        e(1, "2026-03-15", "HA", "ZZ2", "401", "Linge (fictif)", 33300, "FOU-ZZ"), e(2, "2026-03-15", "HA", "ZZ2", "6135", "Linge (fictif)", -33300),
        e(1, "2026-03-20", "BQ", "ZZ3", "401", "Acompte (fictif)", -7700, "FOU-ACOMPTE"), e(2, "2026-03-20", "BQ", "ZZ3", "512", "Acompte (fictif)", 7700),
        e(1, "2026-03-21", "BQ", "ZZ4", "512", "Avance, client \"X\" (fictif)", -2500), e(2, "2026-03-21", "BQ", "ZZ4", "411", "Avance (fictif)", 2500, "CLI-ZZ"),
        e(1, "2026-03-22", "BQ", "ZZ5", "471", "Inconnu (fictif)", -999), e(2, "2026-03-22", "BQ", "ZZ5", "512", "Inconnu (fictif)", 999),
        e(1, "2026-03-23", "BQ", "ZZ6", "580", "Virement (fictif)", -5000), e(2, "2026-03-23", "BQ", "ZZ6", "512", "Virement (fictif)", 5000),
        e(1, "2026-03-24", "VT", "ZZ7", "411", "Taxe de séjour (fictif)", -1500, "CLI001"), e(2, "2026-03-24", "VT", "ZZ7", "708", "Taxe de séjour (fictif)", 1500)]
    return d


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site25")
    demo = dossier / "demo"
    generer_demo.main(str(demo))
    donnees = anomalies(generer_site.construire(str(demo)))
    complet = dossier / "complet.html"
    generer_site.ecrire(str(complet), donnees)
    with playwright.sync_playwright() as p:
        try:
            nav = p.chromium.launch()
        except Exception as ex:  # navigateur non installé
            pytest.skip(f"Chromium indisponible : {ex}")
        yield {"nav": nav, "complet": complet, "donnees": donnees}
        nav.close()


REPONSES = []


def ouvrir(site, perimetre="GROUPE"):
    ctx = site["nav"].new_context(viewport={"width": 1500, "height": 1000}, accept_downloads=True, permissions=["clipboard-read", "clipboard-write"])
    pg = ctx.new_page()
    erreurs = []
    pg.on("pageerror", lambda x: erreurs.append(str(x)))
    pg.on("dialog", lambda x: x.accept(REPONSES.pop(0)) if REPONSES else x.accept())
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    pg.click(f"#ecran-choix [data-p='{perimetre}']")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs


def dossiers(site, per):
    return next(p for p in site["donnees"]["perimetres"] if p["id"] == per)["dossiers"]


@pytest.mark.parametrize("per, du, au, complet", [("GROUPE", "2025-10", "2026-09", True), ("DEMO-2001", "2025-10", "2026-09", True),
                                                 ("DEMO-2003", "2026-01", "2027-06", False), ("GROUPE", "2026-03", "2026-03", False)])
def test_page_identique_a_la_reference_python(site, per, du, au, complet):
    pg, erreurs = ouvrir(site)
    ds = dossiers(site, per)
    page = pg.evaluate("(a) => { var P = socleConstruire(a[0], a[1], a[2], a[3], { perimetre: 'P', genere_le: 'G', auteur: 'A' }); var o = {}; P.fichiers.forEach(function (f) { o[f.nom] = f.texte; }); return o; }",
                       [ds, du, au, complet])
    ref = socle.construire(site["donnees"], ds, du, au, complet=complet, genere_le="G", auteur="A", perimetre="P")
    assert list(page) == list(ref)
    for nom in ref:
        assert page[nom] == ref[nom], nom
    if per in ("GROUPE", "DEMO-2001") and du <= "2026-03" <= au:
        codes = {r["code"] for r in csv.DictReader(io.StringIO(ref["controles.csv"])) if r["dossier"] == "DEMO-2001"}
        assert {"C05", "C06", "C07", "C08", "C09", "C10"} <= codes
    assert erreurs == []
    pg.close()


def creer_prompt(pg, code, titre, hypotheses):
    """Lot 34 : un prompt se crée dans Rapports, Prompts Claude (éditeur structuré)."""
    pg.evaluate("allerA('rapports', 'prompts')")
    pg.click("#pr-nouveau")
    pg.fill("#pr-titre", titre)
    pg.fill("#pr-code", code)
    pg.fill("#pr-cat", "Budget")
    for c in ("ROLE", "CONTEXTE", "FINALITE", "DONNEES", "LIVRABLE"):
        pg.click(f"[data-pr-ex='{c}']")
    pg.fill("#pr-t-HYPOTHESES", hypotheses)
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('Enregistré')")


def test_telechargement_du_paquet_avec_mission(site):
    pg, erreurs = ouvrir(site)
    creer_prompt(pg, "normatif-test", "Normatif de test", "Hypothèse : taux Choice 4,6 %.")
    pg.click("#pr-utiliser-apres")
    pg.wait_for_selector("#soc-telecharger")
    with pg.expect_download() as dl:
        pg.click("#soc-telecharger")
    chemin = dl.value.path()
    assert dl.value.suggested_filename.startswith("Paquet_Claude_LOCAL-000001_Groupe") and dl.value.suggested_filename.endswith(".zip")
    z = zipfile.ZipFile(chemin)
    noms = z.namelist()
    assert noms[:2] == ["LISEZ-MOI.md", "MISSION.md"] and "synthese.xlsx" in noms and "ecritures.csv" in noms
    mission = z.read("MISSION.md").decode("utf-8")
    assert mission.startswith("# Mission : Normatif de test\n\n- Code : NORMATIF-TEST ; version 1\n- Référence du paquet : LOCAL-000001")
    assert "taux Choice 4,6 %" in mission and "n’interroge pas Pennylane" in mission and "Référence d’utilisation du prompt : LOCAL-PR-000001" in mission
    lisez = z.read("LISEZ-MOI.md").decode("utf-8")
    assert "par demo@exemple.invalid" in lisez and "Référence du paquet : LOCAL-000001" in lisez
    emp = socle.empreinte([(n, z.read(n).decode("utf-8")) for n in noms if n.endswith(".csv")])
    assert "empreinte des données : " + emp in lisez and emp in mission
    # historique (page Prompts Claude) : le paquet apparaît avec son prompt, puis on note le document produit
    pg.click("#pr-biblio")
    pg.wait_for_selector("text=LOCAL-000001")
    assert "NORMATIF-TEST v1" in pg.inner_text("#contenu")
    REPONSES[:] = ["https://exemple.invalid/Normatif_Groupe.xlsx", "première version"]
    pg.click("[data-noter='1']")
    pg.wait_for_selector("a[href='https://exemple.invalid/Normatif_Groupe.xlsx']")
    assert "première version" in pg.inner_text("#contenu")
    f = pg.evaluate("fenetre()")
    ref = socle.construire(site["donnees"], dossiers(site, "GROUPE"), f[0], f[-1], complet=True)
    for nom in ref:
        if nom.endswith(".csv"):
            assert z.read(nom).decode("utf-8") == ref[nom], nom
    import openpyxl
    wb = openpyxl.load_workbook(io.BytesIO(z.read("synthese.xlsx")))
    assert wb.sheetnames == ["Lisez-moi", "Résidences", "CR de gestion", "Contrôles"]
    assert wb["Résidences"].max_row == 1 + len(dossiers(site, "GROUPE"))
    assert erreurs == []
    pg.close()


def test_niveau_synthese_et_copie(site):
    pg, erreurs = ouvrir(site, "DEMO-2002")
    pg.evaluate("allerA('rapports', 'prompts')")
    pg.click("[data-mi-utiliser='demo-1']")  # mission en texte libre du lot 25 : utilisable telle quelle
    pg.wait_for_selector("#soc-niveau")
    assert "ecritures.csv" in pg.evaluate("document.querySelector('.pr-details').textContent")  # une résidence : complet par défaut
    pg.select_option("#soc-niveau", "synthese")
    pg.wait_for_function("!document.querySelector('.pr-details').textContent.includes('ecritures.csv')")
    pg.click("#pr-copier")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('copié')")
    t = pg.evaluate("navigator.clipboard.readText()")
    assert socle.ENTETE_MISSION in t and "Pour chaque résidence du paquet" in t
    assert erreurs == []
    pg.close()


def test_missions_modifier_archiver_copier(site):
    pg, erreurs = ouvrir(site)
    pg.evaluate("allerA('rapports', 'prompts')")
    pg.click("[data-mi-modifier='demo-1']")  # texte libre : s'ouvre dans l'éditeur, converti
    pg.wait_for_selector("#pr-t-METHODE")
    pg.fill("#pr-titre", "")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('obligatoire')")
    pg.fill("#pr-titre", "Lecture d’une résidence (modifiée)")
    for c in ("ROLE", "CONTEXTE", "FINALITE", "DONNEES"):
        pg.click(f"[data-pr-ex='{c}']")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('v2')")
    pg.click("#pr-biblio")
    pg.wait_for_selector("text=Lecture d’une résidence (modifiée)")
    pg.click("[data-mi-versions='demo-1']")
    pg.click("[data-v-copier='1']")
    pg.wait_for_function("navigator.clipboard.readText().then(function (t) { return t.indexOf('version 1') > 0; })")
    assert pg.evaluate("navigator.clipboard.readText()").startswith("# Exemple : lecture d’une résidence")
    pg.fill("#mi-rech", "introuvable")
    pg.press("#mi-rech", "Enter")
    pg.wait_for_selector("text=Aucun prompt ne correspond")
    pg.fill("#mi-rech", "")
    pg.press("#mi-rech", "Enter")
    pg.click("[data-mi-archiver='demo-1']")
    pg.wait_for_function("!document.querySelector(\"[data-mi-utiliser='demo-1']\")")
    assert pg.query_selector("[data-mi-dupliquer='demo-1']") is None  # archivé : masqué par défaut
    pg.check("#mi-archives")
    pg.wait_for_selector("text=archivé")
    assert pg.query_selector("[data-mi-utiliser='demo-1']") is None  # un prompt archivé ne s'utilise plus
    assert erreurs == []
    pg.close()
