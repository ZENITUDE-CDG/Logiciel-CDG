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
    # Lot 43 : le rapport suit la réglette ; « Dernier mois » donne le rapport du mois.
    pg.evaluate("allerA('rapports', 'rapport_activite')")
    pg.click("#reg-rac button:has-text('Dernier mois')")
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
              "TRÉSORERIE ET ENCAISSEMENTS", "ÉVOLUTION, ", "DÉFINITIONS", "Ce qui progresse", "À surveiller", "Effort de loyer", "EBITDA par nuitée disponible"):
        assert t in texte.upper() or t in texte, t
    # Cumul de l'exercice et réglette
    pg.click("#reg-rac button:has-text('Cumul de l’exercice')")
    ms = pg.evaluate("rapPeriode(perimetre(etat.perim))")
    assert len(ms) > 1 and ms[-1] == dm and "Cumul de l’exercice" in pg.inner_text(".rap-cartouche")
    pg.click("#reg-rac button:has-text('12 derniers mois')")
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
      D.enLigne = { email: 'ds@exemple.invalid', role: 'lecture' }; var b = rapPersonnelHtml(A); D.enLigne = null; return [a.indexOf('Effectifs et absences (DSN)') >= 0, b.indexOf('Effectifs et absences') >= 0, b.indexOf('réservés aux administrateurs') >= 0]; }""")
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
    assert "M-1" in carte and "N-1" in carte and "Moy. " in carte and "min." in carte and "max." in carte
    assert pg.evaluate("document.querySelectorAll('.rap-carte')[0].querySelectorAll('svg rect').length") == 12
    assert pg.evaluate("document.querySelector('.rap-carte svg rect:last-of-type').getAttribute('fill')") == "#DE7233"  # mois du rapport en orange
    # Sans N-1, le feu se compare à la moyenne des 12 mois précédents
    f = pg.evaluate("""(dm) => { var A = rapAnalyse(perimetre('DEMO-2001'), [dm], ajuste()); A.cN = { ds: [], ref: null, cur: null }; return rapFeux(A, null)[1]; }""", dm)
    assert "vs moy. 12 mois" in f["txt"] and f["feu"] in ("vert", "orange", "rouge")
    assert erreurs == []
    pg.close()


# Lot 36 : contrôle automatique de la mise en page. Tout texte reste dans sa zone, aucune police sous 8,5 px, aucune
# colonne écrasée ; à partir de 760 px de large et à l'impression A4, aucun tableau ne défile.
AUDIT = """(sel) => {
  var out = [];
  document.querySelectorAll(sel).forEach(function (page, ip) {
    var pr = page.getBoundingClientRect();
    page.querySelectorAll('*').forEach(function (e) {
      if (e.closest('svg') && e.tagName.toLowerCase() !== 'svg') return;
      var r = e.getBoundingClientRect(); if (!r.width || !r.height) return;
      var cs = getComputedStyle(e), defile = e.closest('.rap-defile'), dr = defile && getComputedStyle(defile).overflowX === 'auto';
      var nom = e.tagName + ' « ' + (e.textContent || '').trim().slice(0, 40) + ' »';
      if (!dr && (r.right > pr.right + 1 || r.left < pr.left - 1)) out.push('sort de la page : ' + nom);
      if (e.scrollWidth > e.clientWidth + 1 && e.clientWidth > 0 && ['auto', 'scroll'].indexOf(cs.overflowX) < 0 && !dr && !/^(TABLE|TBODY|THEAD|TR|svg)$/i.test(e.tagName)) out.push('déborde : ' + nom);
      if (defile && defile.scrollWidth > defile.clientWidth + 1) out.push('défile : ' + defile.textContent.slice(0, 30));
      if (Array.prototype.some.call(e.childNodes, function (n) { return n.nodeType === 3 && n.textContent.trim(); }) && parseFloat(cs.fontSize) < 8.5) out.push('texte trop petit : ' + nom);
      if ((e.tagName === 'TD' || e.tagName === 'TH') && r.width < 34 && e.textContent.trim().length > 4) out.push('colonne trop étroite : ' + nom);
    });
  });
  return Array.from(new Set(out));
}"""


def defauts(pg, largeur, imprime=False):
    sel = ".rap-page"
    if imprime:
        pg.emulate_media(media="print")
        pg.evaluate("document.body.appendChild(Object.assign(document.createElement('div'), { id: 'rap-impression', innerHTML: el('rap-doc').innerHTML })); document.body.classList.add('impression-rapport')")
        sel = "#rap-impression .rap-page"
    d = pg.evaluate(AUDIT, sel)
    if largeur < 760 and not imprime:
        d = [x for x in d if not x.startswith("défile")]  # téléphone : les tableaux larges défilent dans leur cadre
    return d


@pytest.mark.parametrize("per", ["DEMO-2001", "GROUPE"])
@pytest.mark.parametrize("mode", ["mois", "cumul", "periode"])
def test_mise_en_page(site, per, mode):
    for largeur, imprime in ((1400, False), (1000, False), (760, False), (390, False), (718, True)):
        ctx = site["nav"].new_context(viewport={"width": largeur, "height": 1000})
        pg = ctx.new_page()
        erreurs = []
        pg.on("pageerror", lambda x: erreurs.append(str(x)))
        pg.goto(site["complet"].as_uri())
        pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
        pg.reload()
        pg.wait_for_selector("#ecran-choix.visible")
        pg.evaluate(f"choisir('{per}'); var iD = idxMois(D.meta.dernier_mois_importe), x = exerciceActif(perimetre(etat.perim)); if ('{mode}' === 'mois') {{ etat.lo = iD; etat.hi = iD + 1; }} else if ('{mode}' === 'cumul' && x) {{ etat.lo = x.lo; etat.hi = Math.min(iD + 1, x.hi); }}; RAP.pages = {'true' if per == 'GROUPE' else 'false'}; allerA('rapports', 'rapport_activite')")
        pg.wait_for_selector(".rap-page")
        assert defauts(pg, largeur, imprime) == [], (per, mode, largeur, imprime)
        assert erreurs == []
        ctx.close()


def test_tableau_dsn_compact(site):
    pg, erreurs = ouvrir(site, "DEMO-2001")
    aller(pg)
    pg.evaluate("""() => { dsnMoisAvec = function () { return ['x']; };
      dsnSomme = function (k) { return { effectif: 13, etp: 11500, entrees: 1, sorties: 0, brut: 4512300, hs_heures: 400 }[k]; };
      dsnRatio = function (k) { return { val: { absenteisme: 0.074, turnover: 0.038, cout_etp: 5019 }[k], fmt: k === 'cout_etp' ? 'eur' : 'pct', formule: 'définition' }; }; majContenu(); }""")
    pg.wait_for_selector("text=Effectifs et absences (DSN)")
    t = pg.inner_text("#rap-doc")
    for x in ("Effectif fin de mois", "ETP fin de mois", "Taux d’absentéisme", "Turnover", "Coût mensuel par ETP", "Heures supplémentaires"):
        assert x in t, x
    assert pg.query_selector(".rap-page .indic") is None  # plus de cartes à longues définitions dans le rapport
    assert defauts(pg, 1500) == [] and defauts(pg, 718, True) == []
    assert erreurs == []
    pg.close()


def test_kpi_importes_prioritaires_sans_doublon(site):
    """Lot 37 : quand le catalogue suit l'indicateur, le rapport ne garde que le KPI importé (une seule ligne)."""
    pg, erreurs = ouvrir(site, "DEMO-2001")
    aller(pg)
    avant = pg.evaluate("(function () { var A = rapAnalyse(perimetre('DEMO-2001'), rapPeriode(perimetre('DEMO-2001')), ajuste()); return rapVal(rapInd('PM'), A.P); })()")
    assert avant is not None  # sans modèle de suivi : KPI de la configuration
    pg.evaluate("RES_MODELES['DEMO-2001'] = 'TOURISME'; majContenu()")
    pg.wait_for_selector("text=Autres KPI importés")
    r = pg.evaluate("""(function () { var p = perimetre('DEMO-2001'), ms = rapPeriode(p), A = rapAnalyse(p, ms, ajuste());
      var cat = function (c) { var x = valeurIndicateur(CAT.find(function (i) { return i.code === c; }), p.dossiers, ms); return x.nc ? null : x.v; };
      return { to: rapVal(rapInd('TO'), A.P), toCat: cat('TO_RES'), pm: rapVal(rapInd('PM'), A.P), pmCat: cat('PM') }; })()""")
    assert r["to"] == r["toCat"] and r["pm"] == r["pmCat"]  # même valeur que le KPI importé (n.c. s'il n'est pas importé)
    t = pg.inner_text("#rap-doc")
    i = t.upper().index("ACTIVITÉ\nINDICATEUR")
    activite = t[i:t.upper().index("CHIFFRE D’AFFAIRES PAR NATURE", i)]
    assert activite.count("Taux d’occupation\t") == 1 and activite.count("Prix moyen") <= 1 and activite.count("RevPAR") <= 1  # KPI non importé : ligne masquée, jamais remplacée par l’autre source
    for lib in ("Taux d'occupation de la résidence", "Prix moyen chambre", "RevPar\t", "Durée moyenne de séjour\t", "Taux de captage petit-déjeuner"):
        assert lib not in activite, lib
    assert "Taux d'occupation hôtelier" in activite  # les autres KPI importés restent
    assert erreurs == []
    pg.close()


def test_graphiques_suivent_la_reglette(site):
    """Lot 38 : barres des chiffres clés et graphiques d'évolution = mois de la réglette (réalisés)."""
    pg, erreurs = ouvrir(site)
    aller(pg)
    dm = site["donnees"]["meta"]["dernier_mois_importe"]
    def regler(debut, fin):
        pg.evaluate(f"etat.lo = idxMois('{debut}'); etat.hi = idxMois('{fin}') + 1; majContenu()")
        pg.wait_for_selector(".rap-page")
        return pg.evaluate("[document.querySelectorAll('.rap-carte')[0].querySelectorAll('svg rect').length, document.querySelector('#rap-doc').innerText]")
    n, t = regler("2026-01", "2026-06")
    assert n == 6 and "Janv. 26 → Juin 26 (6 mois)" in t
    n, t = regler("2025-10", dm)
    attendu = pg.evaluate(f"idxMois('{dm}') - idxMois('2025-10') + 1")
    assert n == min(attendu, 24) and f"({min(attendu, 24)} mois)" in t
    n, t = regler("2026-03", "2026-03")  # un seul mois : les 12 mois qui finissent au mois du rapport
    assert n == 6 and "Oct. 25 → Mars 26 (6 mois)" in t  # la frise commence en octobre 2025
    n, t = regler("2026-01", "2027-06")  # mois de projection exclus
    assert n == pg.evaluate(f"idxMois('{dm}') - idxMois('2026-01') + 1")
    assert erreurs == []
    pg.close()
