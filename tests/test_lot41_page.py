"""Lot 41 dans un vrai navigateur (données fictives) : module Budget.

- calculs de la page = référence Python (zenitude/budget/calcul.py) sur des cas variés ;
- parcours complet : campagne, ouverture pré-remplie (réel N-1 retraité), saisie (commentaire obligatoire, collage,
  répartition), activité et recalcul du CA, hypothèse et recalcul, dépôts des services, revue DR, proposition,
  validation, clôture, réouverture ; jamais deux versions validées ;
- intégrations : compte de résultat budgété, écarts au budget, colonnes budget du tableau EBITDA, rapport mensuel,
  détail des calculs ; aucune erreur de page.
Ignorés si Playwright n'est pas installé.
"""
import json
import pathlib
import random
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
sys.path.insert(0, str(RACINE))
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
from zenitude.budget import calcul as c  # noqa: E402


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site41")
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
        yield {"nav": nav, "complet": complet}
        nav.close()


def ouvrir(site, perimetre="GROUPE"):
    pg = site["nav"].new_page(viewport={"width": 1500, "height": 1000})
    erreurs, dialogues = [], []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.on("dialog", lambda d: (dialogues.append(d.message), d.accept()))
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    pg.click(f"#ecran-choix [data-p='{perimetre}']")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs, dialogues


def test_calculs_page_egaux_python(site):
    pg, erreurs, _ = ouvrir(site)
    rnd = random.Random(41)
    for _ in range(60):
        a, b, d = rnd.randint(-10**9, 10**9), rnd.randint(0, 10**6), rnd.choice([1, 3, 7, 100, 9999, 10000, -12])
        assert pg.evaluate(f"buMulDiv({a}, {b}, {d})") == c.mul_div(a, b, d)
    for t in ["2,5", "-1.005", "0.125", "12", "3.14159", "-0,004"]:
        assert pg.evaluate(f"buTauxBp({json.dumps(t)})") == c.taux_bp(t), t
    for _ in range(25):
        n = rnd.randint(1, 15)
        base, taux, poids = [rnd.randint(-10**7, 10**8) for _ in range(n)], [rnd.randint(-500, 1500) for _ in range(n)], [rnd.randint(0, 50) for _ in range(n)]
        for s in ("n1", "lineaire", "perso"):
            assert pg.evaluate(f"buReconduction({base}, {taux}, '{s}', {poids})") == c.reconduction(base, taux, s, poids)
        u, to, pm = [rnd.randint(0, 9000) for _ in range(n)], [rnd.randint(0, 10000) for _ in range(n)], [rnd.randint(0, 90000) for _ in range(n)]
        assert pg.evaluate(f"buCaDriver({u}, {to}, {pm})") == c.ca_driver(u, to, pm)
        assert pg.evaluate(f"buVendues({u}, {to})") == c.vendues(u, to)
        vr = rnd.randint(0, 50000)
        assert pg.evaluate(f"buCvDriver({sum(base)}, {vr}, {u}, {taux})") == c.cv_driver(sum(base), vr, u, taux)
        assert pg.evaluate(f"buRepartir({sum(base)}, {poids})") == c.repartir(sum(base), poids)
    mois = c.mois_suivants("2026-10", 12)
    lignes = [{"etp_centi": 175, "salaire": 213456, "mois_debut": None, "mois_fin": "2027-03", "taux_charges_bp": None, "compte_salaire": "6411", "compte_charges": "645"},
              {"etp_centi": 33, "salaire": 1999999, "mois_debut": "2027-02", "mois_fin": None, "taux_charges_bp": 4321, "compte_salaire": "6411", "compte_charges": "6451"}]
    rev = [0] * 4 + [250] * 8
    assert pg.evaluate(f"buMasseSalariale({json.dumps(lignes)}, {json.dumps(mois)}, {rev}, 4200)") == c.masse_salariale(lignes, mois, rev, 4200)
    H = [{"id": 1, "niveau": "groupe", "cible": "", "code": "INFL_CHARGES", "valeur": "2", "mois_effet": "2026-10", "statut": "validee"},
         {"id": 2, "niveau": "region", "cible": "G1", "code": "INFL_CHARGES", "valeur": "3.5", "mois_effet": "2027-01", "statut": "travail"},
         {"id": 3, "niveau": "region", "cible": "G2", "code": "INFL_CHARGES", "valeur": "7", "mois_effet": "2026-10", "statut": "validee"},
         {"id": 4, "niveau": "societe", "cible": "D1", "code": "INFL_ENERGIE", "valeur": "9", "mois_effet": "2027-05", "statut": "validee"},
         {"id": 5, "niveau": "societe", "cible": "D1", "code": "INFL_CHARGES", "valeur": "1", "mois_effet": "2026-10", "statut": "proposee"}]
    for gr in (["G1", "G2"], ["G2", "G1"], []):
        assert pg.evaluate(f"buTauxMensuels({json.dumps(H)}, ['INFL_ENERGIE', 'INFL_CHARGES'], 'D1', {json.dumps(gr)}, {json.dumps(mois)})") == \
            c.taux_mensuels(H, ["INFL_ENERGIE", "INFL_CHARGES"], "D1", gr, mois)
    compta = {"2025-10": {"706": 1000, "6152": 5, "411": 3}, "2024-11": {"706": 700}, "2025-12": {"7061": -4}}
    assert pg.evaluate(f"buBaseN1Brut({json.dumps(compta)}, {{'2025-10': true, '2024-11': true, '2025-12': true}}, {json.dumps(mois[:3])})") == \
        c.base_n1(compta, {"2025-10", "2024-11", "2025-12"}, mois[:3])
    assert pg.evaluate("buLoinMediane(0.6, [0.3, 0.35, 0.4, 0.5], 30).alerte") is c.loin_de_la_mediane(0.6, [0.3, 0.35, 0.4, 0.5], 30)["alerte"]
    assert pg.evaluate("buCoherence(130, 100, 105, 100, '10').alerte") is True
    assert not erreurs


def etape(pg, action, service=None, com=""):
    pg.evaluate(f"buEtape([BU.V[etat.buVersion]], {json.dumps(action)}, {json.dumps(service)}, {json.dumps(com)})")
    pg.wait_for_timeout(250)


def test_parcours_complet(site):
    pg, erreurs, dialogues = ouvrir(site, "DEMO-2001")
    pg.evaluate("allerA('budgets', 'bu_pilotage')")
    pg.click("#bu-camp-nv")
    pg.fill("#bu-c-debut", "2026-10")
    pg.fill("#bu-c-contributions", "2020-01-01")  # échéance dépassée : retard signalé
    pg.click("#bu-mod-camp-ok")
    pg.click("[data-bu-ouvrir]")
    pg.wait_for_function("BU.ver.length === 1")
    v = pg.evaluate("BU.ver[0]")
    assert (v["mois_debut"], v["nb_mois"], v["statut"], v["etape"]) == ("2026-10", 12, "travail", "ouverture")
    # pré-remplissage = réel N-1 retraité du même mois (vue ajustée), modules et drivers
    x = pg.evaluate("""(function () { var v = BU.ver[0], L = buLignes(v), b = buBaseN1(v.dossier, buMoisVersion(v)), ok = true;
      L.forEach(function (l) { if (l.mode === 'reconduction' && l.montants.join() !== b.comptes[l.compte].join()) ok = false; });
      return { ok: ok, modes: L.map(function (l) { return l.mode; }), act: buActivite(v).length, rh: buRhDe(v).length, recalc: buARecalculer(v).length }; })()""")
    assert x["ok"] and "driver_ca" in x["modes"] and "module" in x["modes"] and x["act"] == 1 and x["rh"] >= 1 and x["recalc"] == 0
    # saisie avant le lancement : seul le CDG ; lancement, puis saisie d'un compte (commentaire obligatoire au-delà du seuil)
    pg.click("[data-bu-act='lancer']")
    pg.wait_for_function("BU.ver[0].etape === 'contributions'")
    assert "en retard" in pg.inner_text("#contenu")
    pg.evaluate("allerA('budgets', 'bu_saisie')")
    pg.click("[data-bu-bloc='CF']")
    cpt = pg.get_attribute(".bu-grille tbody tr[data-bu-c]", "data-bu-c")
    avant = pg.evaluate(f"buLignes(BU.ver[0]).find(function (l) {{ return l.compte === '{cpt}'; }}).montants")
    cel = pg.locator(f"tr[data-bu-c='{cpt}'] input[data-k='0']")
    cel.fill("999 999")
    cel.press("Tab")
    pg.click("#bu-sauver")
    pg.wait_for_timeout(300)
    assert any("commentaire obligatoire" in d for d in dialogues)
    pg.click(f"[data-bu-lig='{cpt}']")
    pg.fill("#bu-l-com", "Gros entretien prévu")
    pg.fill("#bu-l-piece", "https://armoires.zeendoc.com/exemple")
    pg.click("#bu-mod-lig-ok")
    pg.click("#bu-sauver")
    pg.wait_for_timeout(300)
    l = pg.evaluate(f"buLignes(BU.ver[0]).find(function (l) {{ return l.compte === '{cpt}'; }})")
    assert l["montants"][0] == 99999900 and l["montants"][1:] == avant[1:] and l["mode"] == "saisie" and l["commentaire"]
    # collage depuis Excel (deux mois) et répartition d'un total annuel
    pg.evaluate(f"""(function () {{ var i = document.querySelector("tr[data-bu-c='{cpt}'] input[data-k='2']"), dt = new DataTransfer(); dt.setData('text/plain', '10\\t20,5');
      i.dispatchEvent(new ClipboardEvent('paste', {{ clipboardData: dt, bubbles: true, cancelable: true }})); }})()""")
    pg.click(f"[data-bu-rep='{cpt}']")
    pg.fill("#bu-r-tot", "1200")
    pg.select_option("#bu-r-sais", "lineaire")
    pg.click("#bu-mod-rep-ok")
    pg.click("#bu-sauver")
    pg.wait_for_timeout(300)
    l = pg.evaluate(f"buLignes(BU.ver[0]).find(function (l) {{ return l.compte === '{cpt}'; }})")
    assert l["montants"] == [10000] * 12
    # activité : le prix moyen change, le CA du driver est recalculé
    pg.click("[data-bu-bloc='ACTIVITE']")
    ca0 = pg.evaluate("buDonnees(BU.ver[0]).cr.CA")
    pm = pg.locator("input[data-cle='pm'][data-k='0']")
    pm.fill("150")
    pm.press("Tab")
    pg.click("#bu-act-ok")
    pg.wait_for_timeout(400)
    a = pg.evaluate("buActivite(BU.ver[0])[0]")
    caLigne = pg.evaluate(f"buLignes(BU.ver[0]).find(function (l) {{ return l.compte === '{a['compte']}'; }}).montants[0]")
    assert a["pm"][0] == 15000 and caLigne == c.ca_driver(a["unites"][:1], a["to_bp"][:1], a["pm"][:1])[0]
    assert pg.evaluate("buDonnees(BU.ver[0]).cr.CA") != ca0
    # hypothèse d'inflation : les lignes reconduites sont à recalculer, puis recalculées
    pg.evaluate("allerA('budgets', 'bu_hypotheses')")
    pg.click("#bu-h-nv")
    pg.fill("#bu-y-val", "2,5")
    pg.click("#bu-mod-hyp-ok")
    pg.wait_for_timeout(200)
    assert pg.evaluate("buARecalculer(BU.ver[0]).length") > 0
    pg.evaluate("allerA('budgets', 'bu_saisie')")
    pg.click("#bu-recalc")
    pg.wait_for_timeout(400)
    assert pg.evaluate("buARecalculer(BU.ver[0]).length") == 0
    r = pg.evaluate("(function () { var l = buLignes(BU.ver[0]).find(function (x) { return x.mode === 'reconduction' && x.compte.charAt(0) === '6'; }); return [l.params.base, l.montants]; })()")
    assert r[1] == c.reconduction(r[0], [250] * 12)
    # dépôts des services, revue DR, proposition, validation, clôture
    for s in ("rm", "rh", "ds"):
        pg.click(f"[data-bu-dep='{s}']")
        pg.click("#bu-mod-txt-ok")
        pg.wait_for_timeout(250)
    assert pg.evaluate("BU.ver[0].etape") == "revue_dr"
    pg.evaluate("allerA('budgets', 'bu_controles')")
    pg.click("[data-bu-cact='fin_revue']")
    pg.click("#bu-mod-txt-ok")
    pg.wait_for_timeout(250)
    pg.click("[data-bu-cact='proposer']")
    pg.wait_for_timeout(250)
    assert pg.evaluate("BU.ver[0].statut") == "proposee"
    assert pg.evaluate("(function () { try { buEnregistrerLignes(BU.ver[0], []); buControleLocalLigne(BU.ver[0], buLignes(BU.ver[0])[0], null); return 'modifiable'; } catch (e) { return e.message; } })()").startswith("Version 1 figée")
    pg.click("[data-bu-cact='valider']")
    pg.wait_for_timeout(250)
    etat = pg.evaluate("[BU.ver[0].statut, BU.ver[0].etape]")
    assert etat == ["validee", "cloture"]
    pg.evaluate("allerA('budgets', 'bu_pilotage')")
    pg.click("[data-bu-act='cloturer']")
    pg.wait_for_timeout(250)
    # écarts au budget, colonnes budget du tableau EBITDA, rapport mensuel (exercice N+1 : octobre 2026 importé)
    pg.evaluate("etat.exercice = 'N+1'; appliquerExercice(); allerA('tableaux', 'synthese')")
    assert "Écart au budget" in pg.inner_text("#contenu")
    pg.evaluate("allerA('analyse', 'an_budget')")
    t = pg.inner_text("#contenu")
    assert "Par nature" in t and "Écart au budget" in t
    B = pg.evaluate("buLignesCR(buReferences(['DEMO-2001']), function (m) { return m === '2026-10'; }).CA")
    assert B == pg.evaluate("buVersionValidee(BU.ver[0].campagne_id, 'DEMO-2001') && buLignesCR([BU.ver[0]], function (m) { return m === '2026-10'; }).CA")
    pg.evaluate("allerA('rapports', 'rapport_activite')")
    assert "Écarts au budget" in pg.text_content("#rap-doc")
    # réouverture motivée : nouvelle version de travail, l'ancienne reste la référence jusqu'à la nouvelle validation
    pg.evaluate("allerA('budgets', 'bu_pilotage')")
    pg.click("[data-bu-act='rouvrir']")
    pg.fill("#bu-t-txt", "Nouveau bail")
    pg.click("#bu-mod-txt-ok")
    pg.wait_for_function("BU.ver.length === 2")
    assert pg.evaluate("BU.ver.map(function (v) { return [v.numero, v.statut]; })") == [[1, "validee"], [2, "travail"]]
    pg.evaluate("etat.buVersion = BU.ver[1].id")
    etape(pg, "proposer")
    etape(pg, "valider")
    assert pg.evaluate("BU.ver.map(function (v) { return v.statut; })") == ["revisee", "validee"]
    # CR budgété, détail des calculs, autres pages
    pg.evaluate("allerA('budgets', 'bu_cr')")
    pg.click(".bu-cr td[data-x]")
    assert pg.inner_text("#pan-titre")
    pg.keyboard.press("Escape")
    for page in ("bu_saisie", "bu_hypotheses", "bu_arbitrages", "bu_parametres", "bu_controles"):
        pg.evaluate(f"allerA('budgets', '{page}')")
    pg.evaluate("allerA('budgets', 'bu_arbitrages')")
    pg.click("#bu-arb-nv")
    pg.fill("#bu-ar-obj", "Prix moyen trop optimiste")
    pg.click("#bu-mod-arb-ok")
    pg.wait_for_timeout(200)
    pg.click("[data-bu-arb]")
    pg.fill("#bu-ar-dec", "Ramené au niveau N-1")
    pg.fill("#bu-ar-imp", "-12000")
    pg.click("#bu-mod-arb-ok")
    pg.wait_for_timeout(200)
    assert pg.evaluate("[BU.arb[0].statut, BU.arb[0].impact]") == ["accepte", -1200000]
    assert pg.evaluate("BU.journal.filter(function (j) { return j.objet === 'etape'; }).length") >= 8
    assert not erreurs, erreurs


def test_groupe_et_controles(site):
    pg, erreurs, _ = ouvrir(site)
    pg.evaluate("allerA('budgets', 'bu_pilotage')")
    pg.click("#bu-camp-nv")
    pg.fill("#bu-c-debut", "2026-10")
    pg.click("#bu-mod-camp-ok")
    pg.click("[data-bu-masse='ouvrir']")
    pg.wait_for_function("BU.ver.length === 8", timeout=20000)
    # exercices décalés respectés : sociétés en année civile budgétées de janvier à décembre 2027
    assert pg.evaluate("BU.ver.find(function (v) { return v.dossier === 'DEMO-2002'; }).mois_debut") == "2027-01"
    pg.evaluate("allerA('budgets', 'bu_cr')")
    tot = pg.evaluate("buLignesCR(BU.ver).EBITDA")
    somme = pg.evaluate("BU.ver.reduce(function (s, v) { return s + (buLignesCR([v]).EBITDA || 0); }, 0)")
    assert tot == somme  # consolidé = somme des sociétés
    # bloc obligatoire manquant : proposition refusée
    pg.evaluate("BU.act = []; buIndexer(); buSauverLocal()")
    ctl = pg.evaluate("buControles(BU.ver[0], BU.ver).map(function (x) { return x.code; })")
    assert "C1" in ctl
    pg.evaluate("etat.buVersion = BU.ver[0].id")
    etape(pg, "lancer")
    etape(pg, "arbitrer", None, "test")
    r = pg.evaluate("buEtape([BU.ver[0]], 'proposer', null, '')")
    assert r["ok"] == 0 and "Bloc obligatoire manquant" in r["erreurs"][0]
    pg.evaluate("allerA('budgets', 'bu_controles')")
    assert "Bloc obligatoire non déposé" in pg.inner_text("#contenu")
    assert not erreurs, erreurs
