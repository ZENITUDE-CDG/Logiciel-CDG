"""Lot 39 dans un vrai navigateur (données fictives) : suivi des loyers.

- calculs de la page = référence Python (zenitude/loyers/calcul.py) sur toutes les résidences de démonstration, plusieurs
  périodes, et des réglages variés (trimestre échu, TVA, décalage négatif, tiers bailleurs, comptes propres, seuils) ;
- parcours : hypothèse créée et rendue officielle, montant daté, négociation proposée puis validée (palier et loyer
  officiel datés), alerte commentée puis ignorée, paramètres ; aucune erreur de page ;
- détail des calculs : comptabilisé et payé = écritures.
Ignorés si Playwright n'est pas installé.
"""
import json
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
sys.path.insert(0, str(RACINE))
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
from zenitude.loyers import calcul as c  # noqa: E402


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site39")
    demo = dossier / "demo"
    generer_demo.main(str(demo))
    donnees = generer_site.construire(str(demo))
    complet = dossier / "complet.html"
    generer_site.ecrire(str(complet), donnees)
    with playwright.sync_playwright() as p:
        try:
            nav = p.chromium.launch()
        except Exception as e:  # navigateur non installé
            pytest.skip(f"Chromium indisponible : {e}")
        yield {"nav": nav, "complet": complet, "donnees": donnees}
        nav.close()


def ouvrir(site, perimetre="GROUPE"):
    pg = site["nav"].new_page(viewport={"width": 1500, "height": 1000})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.on("dialog", lambda d: d.accept("fictif") if d.type == "prompt" else d.accept())
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    pg.click(f"#ecran-choix [data-p='{perimetre}']")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs


def variante():
    """Données de démonstration plus des cas difficiles."""
    x = c.donnees_demo()
    H, P, O = x["hypotheses"], x["paliers"], x["officiels"]
    n = max(h["id"] for h in H)
    H.append(dict(H[0], id=n + 1, dossier="DEMO-2007", type="autre", libelle="Bail fictif", periodicite="S", terme="echu", decalage=-1,
                  mois_depart="2025-07", taux_tva="5.5"))
    H.append(dict(H[0], id=n + 2, dossier="DEMO-2007", type="budget", libelle="Budget", periodicite="A", terme="echoir", decalage=2,
                  mois_depart="2026-01", taux_tva="20"))
    P += [{"id": 101, "hypothese_id": n + 1, "mois_effet": "2025-11", "montant_annuel": 10500033},
          {"id": 102, "hypothese_id": n + 1, "mois_effet": "2026-05", "montant_annuel": 11000017},
          {"id": 103, "hypothese_id": n + 2, "mois_effet": "2026-01", "montant_annuel": 9999999}]
    O += [{"id": 101, "dossier": "DEMO-2007", "hypothese_id": n + 1, "mois_effet": "2025-12"},
          {"id": 102, "dossier": "DEMO-2007", "hypothese_id": n + 2, "mois_effet": "2026-07"}]
    for h in H:
        if h["dossier"] == "DEMO-2004":
            h.update(periodicite="T", terme="echu", decalage=0, mois_depart="2025-11", taux_tva="10")
    x["residences"] = {"DEMO-2003": {"dossier": "DEMO-2003", "comptes_charges": ["6132", "614"], "tiers_bailleurs": ["FOU003", "FOU004"], "debut_suivi": "2026-01"},
                       "DEMO-2006": {"dossier": "DEMO-2006", "comptes_charges": None, "tiers_bailleurs": ["FOU001"], "debut_suivi": None}}
    x["parametres"] = dict(c.PARAMETRES_DEFAUT, seuil_pct="2.5", seuil_montant=20000, delai_retard=2)
    return x


INJECTER = """(x) => { LO.hyp = x.hypotheses.map(loNormHyp); LO.pal = x.paliers.map(loNormPal); LO.off = x.officiels.map(loNormOff);
  LO.res = loNormRes(Object.keys(x.residences).map(function (k) { return x.residences[k]; })); LO.param = loNormParam(x.parametres); loIndexer(); }"""


def reference(site, x, mois, dossiers):
    D = site["donnees"]
    L = c.Loyers(x["hypotheses"], x["paliers"], x["officiels"], x["residences"], x["parametres"], D["ecritures"],
                 D["calcul"]["couverts"], D["meta"]["dernier_mois_importe"])
    return {d: L.analyser(d, mois) for d in dossiers}


def test_page_identique_a_la_reference_python(site):
    pg, erreurs = ouvrir(site)
    D = site["donnees"]
    tous, dossiers = D["calcul"]["mois"], sorted(D["ecritures"])
    fenetres = [tous[:12], tous[3:15], tous[9:11], [m for m in tous if "2026-01" <= m <= "2027-03"]]
    codes, retards = set(), 0
    for x in (c.donnees_demo(), variante()):
        pg.evaluate(INJECTER, x)
        for ms in fenetres:
            page = pg.evaluate("(a) => { var o = {}; a[1].forEach(function (d) { o[d] = loAnalyser(d, a[0]); }); return JSON.parse(JSON.stringify(o)); }", [ms, dossiers])
            ref = json.loads(json.dumps(reference(site, x, ms, dossiers)))
            for d in dossiers:
                assert page[d] == ref[d], (d, ms[0], ms[-1])
                codes |= {a["code"] for a in ref[d]["alertes"]}
                retards += sum(1 for e in ref[d]["echeances"] if e["en_retard"])
    assert codes == {"L1", "L2", "L3", "L4"} and retards  # chaque type d'alerte est réellement comparé
    assert not erreurs


def test_detail_comptabilise_et_paye_egal_aux_ecritures(site):
    pg, erreurs = ouvrir(site, "DEMO-2001")
    pg.evaluate("allerA('loyers', 'lo_suivi')")
    for k in ("cpt", "pay"):
        r = pg.evaluate("(k) => { var R = EXPLIQUER.loy({ t: 'loy', k: k, d: ['DEMO-2001'], m: fenetre() }); return [R.controle && R.controle.ok, (R.ecritures || []).length]; }", k)
        assert r[0] is True and r[1] > 0
    assert not erreurs


def test_parcours_saisie_negociation_alertes_parametres(site):
    pg, erreurs = ouvrir(site, "DEMO-2007")
    pg.evaluate("allerA('loyers', 'lo_references')")
    assert "Aucune hypothèse de loyer" in pg.inner_text("#contenu")
    pg.click("#lo-nv-hyp")
    pg.fill("#lo-h-mnt", "120 000")
    pg.fill("#lo-h-effet", "2025-10")
    pg.select_option("#lo-h-per", "T")
    pg.click("#lo-mod-hyp-ok")
    pg.wait_for_selector("#lo-mod-hyp", state="detached")
    t = pg.inner_text("#contenu")
    assert "officiel" in t and "120 000,00 €" in t
    # montant daté (mensuel saisi)
    pg.click("[data-lo-pal-nv]")
    pg.fill("#lo-p-mnt", "9500")
    pg.select_option("#lo-p-mnt-u", "mois")
    pg.fill("#lo-p-effet", "2026-04")
    pg.click("#lo-mod-pal-ok")
    pg.wait_for_selector("#lo-mod-pal", state="detached")
    assert pg.evaluate("loAttendu('DEMO-2007', '2026-03')") == 1000000
    assert pg.evaluate("loAttendu('DEMO-2007', '2026-04')") == 950000
    # négociation proposée puis validée : nouvelle hypothèse « Loyer négocié », officielle à la date d'effet
    pg.evaluate("allerA('loyers', 'lo_negociations')")
    pg.click("#lo-neg-nv")
    pg.fill("#lo-n-obj", "Baisse (fictif)")
    pg.fill("#lo-n-mnt", "100000")
    pg.fill("#lo-n-m", "2026-07")
    pg.click("#lo-mod-neg-ok")
    pg.wait_for_selector("#lo-mod-neg", state="detached")
    pg.click("[data-lo-val]")
    pg.click("#lo-mod-val-ok")
    pg.wait_for_selector("#lo-mod-val", state="detached")
    assert "Validée" in pg.inner_text("#contenu")
    assert pg.evaluate("LO.H[loOfficielle('DEMO-2007', '2026-07')].type") == "negocie"
    assert pg.evaluate("loAttendu('DEMO-2007', '2026-06')") == 950000  # les mois antérieurs ne changent pas
    assert pg.evaluate("loAttendu('DEMO-2007', '2026-07')") == pytest.approx(833333, abs=1)
    # alertes : commentée puis ignorée, puis rétablie
    pg.evaluate("allerA('loyers', 'lo_alertes')")
    pg.click("[data-lo-com]")
    pg.select_option("#lo-al-st", "explique")
    pg.fill("#lo-al-com", "Facture reçue en retard (fictif)")
    pg.click("#lo-mod-al-ok")
    pg.wait_for_selector("#lo-mod-al", state="detached")
    assert "Facture reçue en retard" in pg.inner_text("#contenu")
    n = pg.locator("[data-lo-ign]").count()
    pg.locator("[data-lo-ign]").first.click()
    assert pg.locator("[data-lo-ign]").count() == n - 1  # ignorée : masquée par défaut
    # paramètres : seuil modifié, enregistré dans le navigateur
    pg.evaluate("allerA('loyers', 'lo_parametres')")
    pg.fill("#lo-p-sp", "3,5")
    pg.click("#lo-p-ok")
    assert pg.evaluate("LO.param.seuil_pct") == "3.5"
    assert pg.evaluate("JSON.parse(localStorage.getItem('zen-loyers')).param.seuil_pct") == "3.5"
    assert pg.evaluate("LO.journal.length") >= 6
    # toutes les pages, groupe compris, sans erreur
    for p in ("GROUPE", "DEMO-2001"):
        pg.evaluate(f"choisir('{p}')")
        for page in ("lo_suivi", "lo_alertes", "lo_references", "lo_negociations", "lo_parametres"):
            pg.evaluate(f"allerA('loyers', '{page}')")
            for g in ("trim", "periode"):
                if pg.locator(f"[data-lo-g='{g}']").count():
                    pg.click(f"[data-lo-g='{g}']")
    assert not erreurs
