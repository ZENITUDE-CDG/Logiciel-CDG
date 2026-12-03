"""Lot 48 dans un vrai navigateur (données fictives, base simulée) : une source par vue pour les indicateurs.

- vue Réel : montants Mews ; vue Ajusté : montants du CR de gestion ajusté (lignes tourisme / seniors), volumes Mews ;
- les KPI de la Synthèse qui ont un équivalent dans le catalogue prennent sa valeur (même chiffre partout) ;
- la page « Indicateurs suivis » a le choix de vue et indique la source.
Ignorés si Playwright n'est pas installé.
"""
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
from test_lot18b_page import demarrer, site  # noqa: E402,F401
from test_lot20_page import tables  # noqa: E402

PREPARER = """() => {
  const d = 'DEMO-2001', m = Object.keys(COUV[d] || {}).filter(x => COUV[d][x]).sort().pop();
  EXPL[d] = EXPL[d] || {}; EXPL[d][m] = Object.assign({}, EXPL[d][m] || {}, { LN_VENDUES_HOT: 1000, LN_DISPO_HOT: 2000,
    CA_MEWS_HEB_HOT: 50000, CA_MEWS_HOTELIER: 80000, NUITEES_CLIENTS: 1600, LN_VENDUES: 1000, LN_DISPONIBLES: 2000,
    NB_SEJOURS: 400, COUVERTS_PDJ: 800 });
  ajVider(); return m; }"""


def test_source_par_vue(site):
    pg, erreurs = demarrer(site, tables_en_plus=tables())
    m = pg.evaluate(PREPARER)
    assert m
    r = pg.evaluate("""(m) => { const pm = elementCat('PM'), d = ['DEMO-2001'];
      const heb = montantCompta('DEMO-2001', m, IND_AJUSTE.CA_MEWS_HEB_HOT);
      return { reel: valeurIndicateur(pm, d, [m], false).v, ajuste: valeurIndicateur(pm, d, [m], true).v, heb: heb,
               synthese: resultatFen(d, [m], false)['PRIX-MOYEN'], syntheseAj: resultatFen(d, [m], true)['PRIX-MOYEN'],
               to: resultatFen(d, [m], true)['TO-SEN'] }; }""", m)
    assert r["reel"] == 50                                    # Mews : 50 000 € / 1 000 nuitées
    assert r["heb"] is not None and r["ajuste"] == pytest.approx(r["heb"] / 1000)  # comptabilité ajustée / nuitées Mews
    assert r["synthese"]["valeur"] == 50 and r["synthese"]["catalogue"] == "PM"     # même chiffre que le catalogue
    assert r["syntheseAj"]["valeur"] == pytest.approx(r["ajuste"])
    assert r["to"]["valeur"] == 0.5                           # volumes Mews dans les deux vues
    assert erreurs == []
    pg.close()


def test_page_suivi_avec_choix_de_vue(site):
    pg, erreurs = demarrer(site, tables_en_plus=tables())
    pg.evaluate(PREPARER)
    pg.evaluate("choisir('DEMO-2001'); etat.vue = 'reel'; ajVider(); allerA('piloter', 'suivi')")
    pg.wait_for_selector("#contenu h1")
    assert "Vue Réel : données Mews" in pg.inner_text("#contenu")
    assert pg.evaluate("PAGES_SANS_VUE.indexOf('suivi')") == -1
    pg.evaluate("etat.vue = 'ajuste'; ajVider(); allerA('piloter', 'suivi')")
    pg.wait_for_selector("#contenu h1")
    assert "Vue Ajusté : montants de la comptabilité ajustée" in pg.inner_text("#contenu")
    assert erreurs == []
    pg.close()
