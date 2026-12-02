"""Lot 44 (décision 0035) dans un vrai navigateur, données fictives : sept exercices pour une société (six repris
par FEC), réglette lisible sur un long historique, colonnes et barres regroupées, dernier mois arrêté par
périmètre, lecture et dépôt d'un FEC. Ignorés si Playwright est absent."""
import base64
import gzip
import hashlib
import json
import pathlib
import sys
from datetime import date

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE))
import fec_fictif  # noqa: E402
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
import source_pennylane  # noqa: E402
from zenitude.connecteurs import fec  # noqa: E402


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site44")
    demo, source = dossier / "demo", dossier / "source"
    generer_demo.main(str(demo))
    hist = []
    for i, a in enumerate(range(2019, 2025)):
        d, f = date(a, 10, 1), date(a + 1, 9, 30)
        lignes, _ = fec.lire(fec_fictif.octets_fec(d, f, graine=i), "x")
        ecr, _ = fec.vers_ecritures(lignes, "DEMO-2001", d, f)
        hist.append({"dossier": "DEMO-2001", "debut": d, "fin": f, "lignes": ecr, "ref": i + 1})
    source_pennylane.assembler(str(demo), str(source), historiques=hist)
    complet = dossier / "complet.html"
    generer_site.ecrire(str(complet), generer_site.construire(str(source)))
    with playwright.sync_playwright() as p:
        try:
            nav = p.chromium.launch()
        except Exception as e:  # navigateur non installé
            pytest.skip(f"Chromium indisponible : {e}")
        yield {"nav": nav, "complet": complet}
        nav.close()


def ouvrir(site, perimetre="DEMO-2001", section="piloter", page="synthese"):
    pg = site["nav"].new_page(viewport={"width": 1400, "height": 900})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Camille Démo', ini: 'CD' }));"
                "sessionStorage.setItem('zen-reglette-ouverte', 'true'); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    sel = "#choix-groupes" if perimetre == "GROUPE" else "#choix-res"
    pg.click(f"{sel} button[data-p={perimetre}]")
    pg.wait_for_selector("#rub-haut")
    pg.evaluate(f"allerA('{section}', '{page}')")
    return pg, erreurs


def periode_complete(pg):
    pg.click("#reg-rac button:has-text('Toute la période')")
    pg.wait_for_timeout(150)


def test_exercices_en_nombre_libre_et_reglette_sur_trois_ans(site):
    pg, err = ouvrir(site)
    rangs = pg.evaluate("exercicesPerim(perimetre('DEMO-2001')).map(function (x) { return x.rang; })")
    assert rangs == ["N-6", "N-5", "N-4", "N-3", "N-2", "N-1", "N", "N+1"]
    n, V = pg.evaluate("[MOIS.length, vueReglette()]")
    assert n == 99 and V[1] - V[0] == 36 and V[0] <= pg.evaluate("etat.lo") and pg.evaluate("etat.hi") <= V[1]
    assert pg.locator("#reg-tout").inner_text() == "Tout l’historique"
    # ‹ Avant : douze mois plus tôt, la période choisie ne change pas
    lo, hi = pg.evaluate("[etat.lo, etat.hi]")
    pg.click("[data-nav='-12']")
    assert pg.evaluate("vueReglette()") == [V[0] - 12, V[1] - 12] and pg.evaluate("[etat.lo, etat.hi]") == [lo, hi]
    # Toute la période : piste entière, graduations par année seulement
    periode_complete(pg)
    assert pg.evaluate("vueReglette()") == [0, 99]
    labels = pg.locator(".reg-an").all_inner_texts()
    assert labels and all(l.strip().isdigit() and len(l.strip()) == 4 for l in labels)
    assert "par exercice" in pg.inner_text("#reg-nb")
    # Exercice choisi dans le ruban : la vue revient autour de lui
    pg.evaluate("choisirExercice('N-4')")
    V = pg.evaluate("vueReglette()")
    assert V[1] - V[0] == 36 and pg.evaluate("MOIS[etat.lo]") == "2021-10" and V[0] <= pg.evaluate("etat.lo")
    assert err == []
    pg.close()


def test_colonnes_et_graphiques_regroupes(site):
    pg, err = ouvrir(site)
    periode_complete(pg)
    tetes = pg.locator("table.fin thead tr:first-child th").all_inner_texts()[1:-2]
    assert tetes[:7] == ["2019-20", "2020-21", "2021-22", "2022-23", "2023-24", "2024-25", "2025-26"]
    assert tetes[-1].endswith("*")  # octobre-décembre 2027 : colonne partielle signalée
    # Une colonne regroupée = le calcul sur ses mois (jamais une somme de ratios)
    ok = pg.evaluate("""(function () { var c = decouper(fenetre(), perimetre('DEMO-2001'))[3];
      var T = tableauJS(D.lignes_ebitda, ['DEMO-2001'], c.mois, ajuste(), VUES_FIN.ebitda.ratio).total;
      var lig = Array.from(document.querySelectorAll('table.fin tbody tr')).find(function (r) { return r.cells[0].innerText.trim() === "Chiffre d'affaires"; });
      return [lig.cells[4].innerText.trim(), eur(T.CA / 100)]; })()""")
    assert ok[0] == ok[1]
    pts = pg.locator(".graphe svg").first.locator("circle[r='9']").count()
    assert 0 < pts <= 9  # un point par exercice (au plus), au lieu de 99 mois
    assert "par exercice" in pg.locator(".graphe .gt b").first.inner_text()
    pg.select_option("#reg-grain", "trimestre")
    pg.wait_for_timeout(150)
    tetes = pg.locator("table.fin thead tr:first-child th").all_inner_texts()[1:-2]
    assert tetes[0] == "T4 19" and len(tetes) == 33
    pg.select_option("#reg-grain", "mois")
    pg.wait_for_timeout(150)
    assert len(pg.locator("table.fin thead tr:first-child th").all_inner_texts()) == 99 + 3
    assert pg.evaluate("session('grain')") == "mois"
    # Trésorerie : barres par exercice sur tout l'historique
    pg.select_option("#reg-grain", "auto")
    pg.evaluate("allerA('prevoir', 'tr_position')")
    pg.wait_for_timeout(150)
    titres = pg.locator(".graphe .gt b").all_inner_texts()
    assert titres[0] == "Solde de trésorerie en fin de mois (par exercice)"
    assert pg.locator(".graphe svg").first.locator("rect[rx]").count() <= 9
    assert err == []
    pg.close()


def test_toutes_les_pages_avec_un_long_historique(site):
    pg, err = ouvrir(site, page="synthese")
    periode_complete(pg)
    pages = pg.evaluate("J0_RUBRIQUES.map(function (r) { return SOUS[r[0]].map(function (x) { return [r[0], x[0]]; }); }).flat()")
    for sec, page in pages:
        pg.evaluate(f"allerA('{sec}', '{page}')")
        assert err == [], (page, err)
    pg.close()


def test_dernier_mois_par_perimetre(site):
    pg, err = ouvrir(site, perimetre="GROUPE", section="accueil", page="accueil")
    assert pg.evaluate("D.meta.dernier_mois_importe") == "2026-10"
    pg.evaluate("residence('DEMO-2002').dernier_mois = '2026-08'; rendre()")
    assert pg.evaluate("D.meta.dernier_mois_importe") == "2026-08" and pg.evaluate("estProj('2026-09')")
    assert "Données à fin août 2026 (7 sociétés déjà plus avancées)" in pg.inner_text("#j0-date")
    pg.evaluate("choisir('DEMO-2001')")
    assert pg.evaluate("D.meta.dernier_mois_importe") == "2026-10" and not pg.evaluate("estProj('2026-09')")
    assert err == []
    pg.close()


def _fichier(octets, nom="123456789FEC20240930.txt"):
    return {"name": nom, "mimeType": "text/plain", "buffer": octets}


def test_lecture_du_fec_identique_au_moteur(site):
    pg, err = ouvrir(site, section="administrer", page="pennylane")
    assert "Fichier FEC" in pg.inner_text("#contenu table") and "Pas encore ouvert" not in pg.inner_text("#contenu table")
    octets = fec_fictif.octets_fec(date(2018, 10, 1), date(2019, 9, 30), graine=9)
    _, r = fec.lire(octets, "123456789FEC20190930.txt")
    pg.set_input_files("#fec-fichier", _fichier(octets, "123456789FEC20190930.txt"))
    pg.wait_for_selector("#fec-apercu")
    assert pg.inner_text("#fec-lignes") == pg.evaluate(f"nb({r['lignes']})")
    deb = pg.evaluate(f"eurCt(Math.round({r['totaux']['debit']} * 100))")
    assert pg.inner_text("#fec-debit") == deb == pg.inner_text("#fec-credit")
    assert pg.input_value("#fec-debut") == "2018-10-01" and pg.input_value("#fec-fin") == "2019-09-30"
    assert pg.get_attribute("#fec-deposer", "title") == "Disponible dans le logiciel en ligne"
    # Exercice raccourci : lignes hors exercice comptées comme le moteur
    pg.fill("#fec-debut", "2018-11-01")
    pg.dispatch_event("#fec-debut", "change")
    pg.wait_for_selector("#fec-hors")
    lignes, _ = fec.lire(octets, "x")
    _, hors = fec.vers_ecritures(lignes, "X", date(2018, 11, 1), date(2019, 9, 30))
    assert pg.inner_text("#fec-hors").startswith(f"{hors} ligne(s)")
    # Fichier déséquilibré : dépôt impossible
    pg.set_input_files("#fec-fichier", _fichier(fec_fictif.octets_fec(date(2018, 10, 1), date(2018, 12, 31), desequilibre=100)))
    pg.wait_for_function("FEC.apercu && FEC.apercu.R && !FEC.apercu.R.equilibre")
    assert pg.is_disabled("#fec-deposer") and "Dépôt impossible" in pg.inner_text("#fec-apercu")
    # Fichier illisible : refusé avec le motif
    pg.set_input_files("#fec-fichier", _fichier(b"colonne1;colonne2\n1;2\n", "faux.txt"))
    pg.wait_for_function("FEC.apercu && FEC.apercu.erreur")
    assert "colonnes absentes" in pg.inner_text("#fec-apercu")
    assert err == []
    pg.close()


BASE_SIMULEE = """
window.rpcFec = [];
D.enLigne = { email: 'admin@exemple.invalid', nom: 'Admin', role: 'administrateur' };
ZCLIENT = { rpc: function (nom, args) { rpcFec.push({ nom: nom, args: args });
    return Promise.resolve({ data: 1, error: null }); },
  from: function () { var api = { select: function () { return api; }, order: function () { return api; },
    then: function (ok, ko) { return Promise.resolve({ data: [{ id: 1, residence_id: residence('DEMO-2001').code, exercice_debut: '2018-10-01', exercice_fin: '2019-09-30',
      nom_fichier: 'f.txt', resume: { lignes: 122 }, statut: 'actif', depose_par: 'admin@exemple.invalid', depose_le: '2026-12-02T10:00:00Z' }], error: null }).then(ok, ko); } };
    return api; } };
FEC.liste = null; true
"""


def test_depot_en_ligne_fichier_d_origine_compresse(site):
    pg, err = ouvrir(site, section="administrer", page="pennylane")
    pg.evaluate(BASE_SIMULEE)
    pg.evaluate("allerA('administrer', 'pennylane')")
    octets = fec_fictif.octets_fec(date(2018, 10, 1), date(2019, 9, 30), graine=9)
    pg.set_input_files("#fec-fichier", _fichier(octets, "123456789FEC20190930.txt"))
    pg.wait_for_selector("#fec-deposer:not([disabled])")
    pg.check("#fec-remplacer")
    pg.click("#fec-deposer")
    pg.wait_for_function("rpcFec.length === 1 && el('fec-message')")
    a = pg.evaluate("rpcFec[0]")
    assert a["nom"] == "fec_deposer"
    x = a["args"]
    assert x["p_residence"] == pg.evaluate("residence('DEMO-2001').code") and x["p_debut"] == "2018-10-01" and x["p_fin"] == "2019-09-30" and x["p_remplacer"] is True
    assert gzip.decompress(base64.b64decode("".join(x["p_morceaux"]))) == octets
    assert x["p_empreinte"] == hashlib.sha256(octets).hexdigest() and x["p_taille"] == len(octets)
    assert x["p_resume"]["lignes"] == 122 and "debit" not in json.dumps(x["p_resume"])  # aucun montant dans le résumé
    assert "Historique déposé" in pg.inner_text("#fec-message")
    pg.wait_for_selector("#fec-liste")
    assert "à la prochaine synchronisation" in pg.inner_text("#fec-liste")
    assert err == []
    pg.close()

