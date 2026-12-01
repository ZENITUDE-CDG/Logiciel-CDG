"""Lot 33 dans un vrai navigateur (données fictives) : rapport d'activité.

- montants du rapport = tableau EBITDA de la page (mêmes sommes), ratios = ratios de sommes ;
- période : mois, cumul de l'exercice ou réglette, jamais au-delà du dernier mois importé ;
- résidence sans comptabilité complète : écartée des montants et signalée (une absence n'est jamais zéro) ;
- groupe : tableau par résidence et, sur demande, une page par résidence ; PDF = impression du seul rapport ;
- social (DSN) réservé aux administrateurs en ligne. Ignorés si Playwright n'est pas installé.
"""
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
from test_lot32_page import ouvrir, site  # noqa: E402,F401


def aller(pg):
    pg.evaluate("allerA('rapports', 'rapport_activite')")
    pg.wait_for_selector(".rap-page")


def test_montants_egaux_au_tableau_ebitda(site):
    pg, erreurs = ouvrir(site)
    aller(pg)
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    assert pg.evaluate("rapPeriode(perimetre(etat.perim))") == [dm]  # réglette jusqu'à décembre : le rapport s'arrête au dernier mois importé
    r = pg.evaluate("""(dm) => { var p = perimetre('GROUPE'), T = tableauJS(D.lignes_ebitda, p.dossiers, [dm], ajuste(), VUES_FIN.ebitda.ratio).total, A = rapAnalyse(p, [dm], ajuste());
      return { ca: T.CA / 100, eb: T.EBITDA / 100, rca: rapVal(rapInd('CA'), A.P), reb: rapVal(rapInd('EBITDA'), A.P), marge: rapVal(rapInd('EBITDA_CA'), A.P),
               to: rapVal(rapInd('TO'), A.P), kto: resultatFen(p.dossiers, [dm], ajuste())['TO-SEN'].valeur }; }""", dm)
    assert r["rca"] == r["ca"] and r["reb"] == r["eb"] and abs(r["marge"] - r["eb"] / r["ca"]) < 1e-12 and r["to"] == r["kto"]
    carte = pg.inner_text(".rap-carte >> nth=0")
    assert "Chiffre d’affaires total" in carte and pg.evaluate("eur(%r)" % r["ca"]) in carte
    texte = pg.inner_text("#rap-doc")
    for t in ("TABLEAU DE BORD", "RÉSIDENCES DU PÉRIMÈTRE", "ACTIVITÉ", "CHIFFRE D’AFFAIRES PAR NATURE", "COMPTE DE RÉSULTAT DE GESTION", "CHARGES ET RENTABILITÉ", "PERSONNEL",
              "TRÉSORERIE ET ENCAISSEMENTS", "ÉVOLUTION SUR 12 MOIS", "DÉFINITIONS", "Ce qui progresse", "À surveiller", "Effort de loyer", "EBITDA par nuitée disponible"):
        assert t in texte.upper() or t in texte, t
    # Cumul de l'exercice et réglette
    pg.click("[data-rap-mode='cumul']")
    ms = pg.evaluate("rapPeriode(perimetre(etat.perim))")
    assert len(ms) > 1 and ms[-1] == dm and "Cumul de l’exercice" in pg.inner_text(".rap-cartouche")
    pg.click("[data-rap-mode='periode']")
    assert pg.evaluate("rapPeriode(perimetre(etat.perim))")[-1] == dm
    assert erreurs == []
    pg.close()


def test_comptabilite_incomplete_ecartee(site):
    pg, erreurs = ouvrir(site)
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    r = pg.evaluate("""(dm) => { delete COUV['DEMO-2002'][dm]; var p = perimetre('GROUPE'), A = rapAnalyse(p, [dm], ajuste()),
      autres = p.dossiers.filter(function (d) { return d !== 'DEMO-2002'; }), T = tableauJS(D.lignes_ebitda, autres, [dm], ajuste(), VUES_FIN.ebitda.ratio).total;
      return { retenues: A.dP.length, total: p.dossiers.length, ca: rapVal(rapInd('CA'), A.P), attendu: T.CA / 100 }; }""", dm)
    assert r["retenues"] == r["total"] - 1 and r["ca"] == r["attendu"]
    aller(pg)
    t = pg.inner_text("#rap-doc")
    assert "1 résidence(s) sans comptabilité complète, hors des montants : Le Belvédère" in t and "comptabilité incomplète" in t
    assert "POINTS D’ATTENTION" not in t.upper() and "écart(s) comptable(s)" not in t  # lot 35 : plus d'écarts comptables dans le rapport
    assert erreurs == []
    pg.close()


def test_pages_par_residence_et_pdf(site):
    pg, erreurs = ouvrir(site)
    aller(pg)
    assert pg.evaluate("document.querySelectorAll('.rap-page').length") == 1
    pg.check("#rap-pages")
    n = len(site["donnees"]["residences"])
    pg.wait_for_function(f"document.querySelectorAll('.rap-page').length === {n + 1}")
    pg.evaluate("window.print = function () { window._imp = [document.querySelectorAll('#rap-impression .rap-page').length, document.title, document.body.classList.contains('impression-rapport')]; }")
    pg.click("#rap-pdf")
    imp = pg.evaluate("window._imp")
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    assert imp == [n + 1, "Rapport_mensuel_Groupe-Zenitude_" + dm, True]
    pg.wait_for_function("!document.getElementById('rap-impression') && !document.body.classList.contains('impression-rapport')")
    # Une résidence : pas de tableau par résidence, même présentation
    pg.evaluate("choisir('DEMO-2001')")
    pg.wait_for_selector(".rap-page")
    t = pg.inner_text("#rap-doc").upper()
    assert "RÉSIDENCES DU PÉRIMÈTRE" not in t and "TABLEAU DE BORD" in t and pg.query_selector("#rap-pages") is None
    pg.emulate_media(media="print")
    pg.evaluate("document.body.appendChild(Object.assign(document.createElement('div'), { id: 'rap-impression', innerHTML: el('rap-doc').innerHTML })); document.body.classList.add('impression-rapport')")
    assert pg.evaluate("(function () { var x = document.getElementById('app'); while (x.parentElement !== document.body) x = x.parentElement; return [getComputedStyle(x).display, getComputedStyle(document.getElementById('rap-impression')).display]; })()") == ["none", "block"]  # seul le rapport s'imprime
    assert erreurs == []
    pg.close()


def test_social_reserve_aux_administrateurs(site):
    pg, erreurs = ouvrir(site)
    aller(pg)
    r = pg.evaluate("""() => { var p = perimetre('GROUPE'), A = rapAnalyse(p, rapPeriode(p), false); dsnMoisAvec = function () { return ['x']; };
      dsnCarte = function () { return '<i>carte</i>'; }; dsnCarteRatio = dsnCarte; var a = rapPersonnelHtml(A);
      D.enLigne = { email: 'ds@exemple.invalid', role: 'lecture' }; var b = rapPersonnelHtml(A); D.enLigne = null; return [a.indexOf('<i>carte</i>') >= 0, b.indexOf('<i>carte</i>') >= 0, b.indexOf('réservés aux administrateurs') >= 0]; }""")
    assert r == [True, False, True]
    assert erreurs == []
    pg.close()


def test_mois_precedent_feux_et_compte_de_resultat(site):
    pg, erreurs = ouvrir(site, "DEMO-2001")
    aller(pg)
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    r = pg.evaluate("""(dm) => { var p = perimetre('DEMO-2001'), A = rapAnalyse(p, [dm], ajuste()), m1 = MOIS[idxMois(dm) - 1];
      var T = function (ms) { return tableauJS(D.lignes_ebitda, p.dossiers, ms, ajuste(), VUES_FIN.ebitda.ratio).total; };
      var l = rapLigne(A, rapInd('CA')), cr = rapLigneCR(A, 'EBITDA', 1), F = rapFeux(A, rapTreso(A));
      return { m1: l.m1, attM1: T([m1]).CA / 100, n1: l.n1, attN1: T([socleMoinsDouze(dm)]).CA / 100, eb: cr.v, attEb: T([dm]).EBITDA / 100,
               ecart: cr.ecart, attEcart: (T([dm]).EBITDA - T([socleMoinsDouze(dm)]).EBITDA) / 100, feux: F.map(function (f) { return [f.dom, ['vert', 'orange', 'rouge', 'gris'].indexOf(f.feu) >= 0]; }) }; }""", dm)
    assert r["m1"] == r["attM1"] and r["n1"] == r["attN1"] and r["eb"] == r["attEb"] and abs(r["ecart"] - r["attEcart"]) < 1e-6
    assert r["feux"] == [[d, True] for d in ("Activité", "Chiffre d’affaires", "Rentabilité", "Masse salariale", "Trésorerie", "Fiabilité des données")]
    assert pg.evaluate("document.querySelectorAll('.rap-feu').length") == 6 and pg.evaluate("document.querySelectorAll('svg.rap-mini').length") == 8
    assert erreurs == []
    pg.close()


def test_cartes_lisibles_et_moyenne_12_mois(site):
    pg, erreurs = ouvrir(site, "DEMO-2001")
    aller(pg)
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    r = pg.evaluate("""(dm) => { var p = perimetre('DEMO-2001'), A = rapAnalyse(p, [dm], ajuste()), i = idxMois(dm), ms = MOIS.slice(i - 12, i);
      var T = tableauJS(D.lignes_ebitda, p.dossiers, ms, ajuste(), VUES_FIN.ebitda.ratio).total, ca = rapRef12(A, rapInd('CA')), mg = rapRef12(A, rapInd('EBITDA_CA'));
      return { ca: ca.v, attCa: T.CA / 100 / ms.length, mg: mg.v, attMg: T.EBITDA / T.CA, n: ca.n }; }""", dm)
    assert r["n"] == 12 and abs(r["ca"] - r["attCa"]) < 1e-6 and abs(r["mg"] - r["attMg"]) < 1e-12  # montant : moyenne mensuelle ; ratio : ratio de sommes
    carte = pg.inner_text(".rap-carte >> nth=0")
    assert "M-1" in carte and "N-1" in carte and "Moy. " in carte and " à " in carte
    assert pg.evaluate("document.querySelectorAll('.rap-carte')[0].querySelectorAll('svg rect').length") == 12
    assert pg.evaluate("document.querySelector('.rap-carte svg rect:last-of-type').getAttribute('fill')") == "#DE7233"  # mois du rapport en orange
    # Sans N-1, le feu se compare à la moyenne des 12 mois précédents
    f = pg.evaluate("""(dm) => { var A = rapAnalyse(perimetre('DEMO-2001'), [dm], ajuste()); A.cN = { ds: [], ref: null, cur: null }; return rapFeux(A, null)[1]; }""", dm)
    assert "vs moy. 12 mois" in f["txt"] and f["feu"] in ("vert", "orange", "rouge")
    assert erreurs == []
    pg.close()
