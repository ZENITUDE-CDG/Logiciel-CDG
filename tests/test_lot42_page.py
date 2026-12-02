"""Lot 42 (J0 du cahier des charges) dans un vrai navigateur, données fictives : menu par usage, accueil,
mes saisies, recherche globale, renvois cliquables, période repliée, cartes KPI comparées, feux lisibles
sans la couleur, contrastes et tailles de texte. Ignorés si Playwright est absent."""
import pathlib
import re
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
import generer_demo  # noqa: E402
import generer_site  # noqa: E402

RUBRIQUES = ["Accueil", "Mes saisies", "Piloter", "Analyser", "Contrôler", "Prévoir", "Administrer"]


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site42")
    demo = dossier / "demo"
    generer_demo.main(str(demo))
    complet = dossier / "complet.html"
    generer_site.ecrire(str(complet), generer_site.construire(str(demo)))
    with playwright.sync_playwright() as p:
        try:
            nav = p.chromium.launch()
        except Exception as e:  # navigateur non installé
            pytest.skip(f"Chromium indisponible : {e}")
        yield {"nav": nav, "complet": complet}
        nav.close()


def ouvrir(site, perimetre="DEMO-2006"):
    pg = site["nav"].new_page(viewport={"width": 1400, "height": 900})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Camille Démo', ini: 'CD' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    sel = "#choix-groupes" if perimetre == "GROUPE" else "#choix-res"
    pg.click(f"{sel} button[data-p={perimetre}]")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs


def test_menu_par_usage_et_arrivee_sur_l_accueil(site):
    pg, err = ouvrir(site)
    noms = [t.split("\n")[0] for t in pg.locator(".lat-item").all_inner_texts()]
    assert noms == RUBRIQUES
    assert pg.evaluate("etat.page") == "accueil"
    assert pg.inner_text("#contenu h1").startswith("Bonjour Camille")
    assert "Données à fin octobre 2026" in pg.inner_text("#j0-date")
    # Toutes les pages du menu s'ouvrent, sans erreur, avec un titre identique au libellé du menu.
    pages = pg.evaluate("J0_RUBRIQUES.map(function (r) { return SOUS[r[0]].map(function (x) { return [r[0], x[0], x[1]]; }); }).flat()")
    assert len(pages) >= 50
    for s, p, lib in pages:
        pg.evaluate(f"allerA('{s}', '{p}')")
        assert pg.evaluate("etat.section + '/' + etat.page") == f"{s}/{p}"
        if p != "accueil":
            assert pg.inner_text("#contenu h1").strip() in (lib, "Fiche de la résidence"), p
    assert not err


def test_compatibilite_des_anciennes_sections_et_doublons_retires(site):
    pg, err = ouvrir(site)
    pg.evaluate("allerA('tableaux', 'synthese')")
    assert pg.evaluate("etat.section") == "piloter"
    assert "Piloter" in pg.inner_text("#j0-fil") and "Synthèse d’activité" in pg.inner_text("#j0-fil")
    pg.evaluate("allerA('budgets')")
    assert pg.evaluate("etat.page") == "bu_pilotage" and "Module à venir" not in pg.inner_text("#contenu")
    retirees = pg.evaluate("Object.keys(J0_RETIREES)")
    dans_menu = pg.evaluate("J0_RUBRIQUES.map(function (r) { return SOUS[r[0]].map(function (x) { return x[0]; }); }).flat()")
    assert set(retirees) == {"indicateurs", "ecarts", "analytique", "so_controle", "so_budget", "budgets"}
    assert not set(retirees) & set(dans_menu)
    # Toutes les autres pages existantes restent accessibles par le menu.
    toutes = set(pg.evaluate("Object.keys(PAGES)"))
    assert toutes - set(dans_menu) == set(retirees)
    pg.evaluate("allerA('ajustements', 'ecarts')")  # page retirée : toujours ouvrable par le code
    assert pg.evaluate("etat.page") == "ecarts" and not err


def test_mes_saisies_et_renvois(site):
    pg, err = ouvrir(site, "GROUPE")
    pg.evaluate("allerA('saisies', 'saisies')")
    txt = pg.inner_text("#contenu")
    assert "Mes saisies" in txt and "Comptabilité complète" in txt and "Par résidence" in txt
    assert pg.locator("table.j0-saisies tbody tr").count() == len(pg.evaluate("perimetre('GROUPE').dossiers"))
    # Un bouton « Ouvrir » change de résidence et ouvre l'écran où corriger.
    b = pg.locator("table.j0-saisies [data-aller-d]").first
    d, cible = b.get_attribute("data-aller-d"), b.get_attribute("data-aller").split("|")[1]
    b.click()
    assert pg.evaluate("etat.perim") == d and pg.evaluate("etat.page") == cible
    # Le compteur du menu reprend le nombre de saisies en attente.
    pg.evaluate("allerA('saisies', 'saisies')")
    n = pg.evaluate("j0Saisies(perimetre(etat.perim), j0Periode()).aFaire")
    assert pg.inner_text("#j0-nb-saisies") == (str(n) if n else "")
    # Renvoi : le message « Export bloqué » porte un bouton vers Paramètres KPI.
    pg.evaluate("choisir('DEMO-2006'); allerA('administrer', 'externes')")
    pg.wait_for_timeout(100)
    if "Export bloqué" in pg.inner_text("#contenu"):
        pg.click(".j0-renvoi")
        assert pg.evaluate("etat.page") == "parametres"
    assert not err


def test_recherche_globale(site):
    pg, err = ouvrir(site)
    pg.keyboard.press("Control+k")
    assert pg.is_visible("#j0-recherche")
    pg.keyboard.type("loyer")
    assert "Suivi des loyers" in pg.inner_text("#j0-liste")
    pg.fill("#j0-q", "ebitda")
    assert "Compte de résultat" in pg.inner_text("#j0-liste")
    pg.fill("#j0-q", "belvedere")  # sans accent
    assert "Le Belvédère" in pg.inner_text("#j0-liste")
    pg.keyboard.press("Enter")
    assert pg.evaluate("etat.perim") == "DEMO-2002" and not pg.is_visible("#j0-recherche")
    pg.click("#btn-recherche")
    pg.keyboard.type("tresorerie position")
    pg.keyboard.press("Enter")
    assert pg.evaluate("etat.page") == "tr_position" and not err


def test_raccourci_cumul_de_l_exercice(site):
    # Lot 43 : la réglette reste toujours ouverte (plus de repli).
    pg, err = ouvrir(site)
    pg.evaluate("allerA('piloter', 'synthese')")
    assert pg.is_visible(".reg-piste")
    libs = pg.locator("#reg-rac button[data-r]").all_inner_texts()
    assert libs[0] == "Dernier mois" and "Cumul de l’exercice" in libs
    pg.click("#reg-rac button:has-text('Cumul de l’exercice')")
    x = pg.evaluate("exerciceActif(perimetre(etat.perim))")
    assert pg.evaluate("etat.lo") == x["lo"] and not err


def test_cartes_kpi_comparees_a_n1(site):
    pg, err = ouvrir(site, "GROUPE")
    pg.evaluate("allerA('piloter', 'synthese')")
    pg.click("#reg-rac button:has-text('Dernier mois')")
    cmp = pg.locator(".ruban .kpi-cmp").all_inner_texts()
    assert cmp and all(("vs N-1" in c) or ("N-1 non disponible" in c) or ("N-1 nul" in c) for c in cmp)
    # Le sens est écrit en toutes lettres (jamais la couleur seule).
    assert all(re.search(r"favorable|défavorable|stable|N-1", c) for c in cmp)
    assert not err


def test_feux_et_accueil_lisibles_sans_couleur(site):
    pg, err = ouvrir(site)
    feux = pg.locator("#contenu .rap-feu").all_inner_texts()
    assert feux and all(re.search(r"FAVORABLE|À SURVEILLER|DÉFAVORABLE|NON ÉVALUÉ", f.upper()) for f in feux)
    assert pg.locator("#contenu .rap-feu .pt[aria-label]").count() == len(feux)
    assert "Accès rapides" in pg.inner_text("#contenu") and not err


def _contraste(a, b):
    def lum(c):
        r = [int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)]
        r = [x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4 for x in r]
        return 0.2126 * r[0] + 0.7152 * r[1] + 0.0722 * r[2]
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def test_contrastes_et_tailles_de_texte():
    g = (RACINE / "interface" / "gabarit.html").read_text(encoding="utf-8")
    racine = re.search(r":root \{(.*?)\}", g, re.S).group(1)
    v = dict(re.findall(r"--([a-z-]+):(#[0-9A-Fa-f]{6})", racine))
    for t in ("mut", "faible", "txt", "titre"):
        for f in ("fond", "surface", "entete"):
            assert _contraste(v[t], v[f]) >= 4.5, (t, f)
    sombre = re.search(r':root\[data-theme="dark"\] \{(.*?)\}', g, re.S).group(1)
    w = dict(re.findall(r"--([a-z-]+):(#[0-9A-Fa-f]{6})", sombre))
    for t in ("mut", "faible", "txt"):
        for f in ("fond", "surface", "entete"):
            assert _contraste(w[t], w[f]) >= 4.5, ("sombre", t, f)
    style = g[g.index("<style>"):g.index("</style>")]
    petites = [ligne for ligne in style.split("\n") if "rap-" not in ligne and "@media print" not in ligne
               and any(float(x) < 12 for x in re.findall(r"font-size:\s*([0-9.]+)px", ligne))]
    assert not petites, petites[:3]


def test_dernier_mois_sans_date_figee():
    """Lot 44 (décision 0036) : plus de variable ZENITUDE_DERNIER_MOIS ni de date écrite dans le code ; le dernier
    mois arrêté est calculé par société (tests détaillés : tests/test_lot44.py)."""
    texte = (RACINE / "interface" / "generer_site.py").read_text(encoding="utf-8")
    assert "ANNEE = 2026" not in texte and "DEMO_DERNIER_MOIS" not in texte and "ZENITUDE_DERNIER_MOIS" not in texte
    for wf in (RACINE / ".github" / "workflows").glob("*.yml"):
        assert "ZENITUDE_DERNIER_MOIS" not in wf.read_text(encoding="utf-8"), wf.name
