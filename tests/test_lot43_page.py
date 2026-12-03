"""Lot 43 dans un vrai navigateur, données fictives : réglette sur toutes les pages de chiffres, plus de choix de
période propre à une page, lots des résidences (calcul identique à Python, saisie, listes). Ignorés sans Playwright."""
import json
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "interface"))
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
from zenitude.lots import calcul as lots  # noqa: E402

SANS_REGLETTE = {"pennylane", "so_import", "plan", "journaux", "parametres", "cp_parametrage", "lo_parametres", "bu_parametres", "an_parametres",
                 "so_postes", "bu_pilotage", "bu_saisie", "bu_hypotheses", "bu_cr", "bu_controles", "bu_arbitrages",
                 "ad_droits"}  # lot 49 : page des droits, sans chiffres


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site43")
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


def ouvrir(site, perimetre="DEMO-2004"):
    pg = site["nav"].new_page(viewport={"width": 1400, "height": 900})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.on("dialog", lambda d: d.accept())
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    sel = "#choix-groupes" if perimetre == "GROUPE" else "#choix-res"
    pg.click(f"{sel} button[data-p={perimetre}]")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs


def test_reglette_sur_toutes_les_pages_de_chiffres(site):
    pg, err = ouvrir(site, "GROUPE")
    pages = pg.evaluate("J0_RUBRIQUES.map(function (r) { return SOUS[r[0]].map(function (x) { return [r[0], x[0]]; }); }).flat()")
    sans = []
    for s, p in pages:
        pg.evaluate(f"allerA('{s}', '{p}')")
        if not pg.is_visible("#zone-periode .reglette .reg-piste"):
            sans.append(p)
    assert set(sans) == SANS_REGLETTE
    assert not err


def test_plus_de_choix_de_periode_propre_a_une_page(site):
    pg, err = ouvrir(site, "GROUPE")
    dm = pg.evaluate("D.meta.dernier_mois_importe")
    # Rapport mensuel : le mois, le cumul ou la période viennent de la réglette.
    pg.evaluate("allerA('piloter', 'rapport_activite')")
    assert not pg.is_visible("[data-rap-mode]")
    pg.click("#reg-rac button:has-text('Dernier mois')")
    assert pg.evaluate("rapPeriode(perimetre(etat.perim))") == [dm] and pg.evaluate("RAP.mode") == "mois"
    pg.click("#reg-rac button:has-text('12 derniers mois')")
    assert len(pg.evaluate("rapPeriode(perimetre(etat.perim))")) == 12 and pg.evaluate("RAP.mode") == "periode"
    # Écarts au budget, modèle KPI, FEES : pas de sélecteur à eux.
    pg.evaluate("allerA('analyser', 'an_budget')")
    assert not pg.is_visible("[data-an-bu]") and pg.evaluate("etat.anBuMode") == "periode"
    pg.evaluate("allerA('administrer', 'externes')")
    assert not pg.is_visible("#mod-debut")
    pg.evaluate("allerA('controler', 'cp_fees')")
    assert not pg.is_visible("#cp-mois")
    pg.click("#reg-rac button:has-text('Dernier mois')")
    assert pg.evaluate("cpMoisRef()") == dm
    # Contrôle des données : une colonne par mois de la réglette.
    pg.evaluate("allerA('controler', 'controle')")
    assert pg.locator("#contenu thead th.c").count() == pg.evaluate("fenetre().length")
    # Compte de résultat : tableau de gestion de la période en tête.
    pg.click("#reg-rac button:has-text('12 derniers mois')")
    pg.evaluate("allerA('piloter', 'resultat')")
    assert "jusqu’à l’EBITDA" in pg.inner_text("#contenu") and pg.evaluate("libFenetre()") in pg.inner_text("#contenu .bloc h2 >> nth=0")
    assert not err


def test_lots_page_egale_python(site):
    pg, err = ouvrir(site)
    situations = lots.donnees_demo()
    mois = pg.evaluate("MOIS.slice()")
    for d in sorted({s["dossier"] for s in situations}):
        mes = [s for s in situations if s["dossier"] == d]
        attendu = lots.serie(mes, mois)
        page = pg.evaluate("([d, ms]) => lotsSerie(lotsDe(d), ms)", [d, mois])
        assert json.loads(json.dumps(attendu)) == page, d
    typ = [t[0] for t in lots.TYPOLOGIES_DEPART]
    mot = {m[0]: m[2] for m in lots.MOTIFS_DEPART}
    cas = [{"mois_effet": "2026-01", "lignes": [{"typologie": "T1", "statut": "gestion", "motif": "TRAVAUX", "nombre": 1}]},
           {"mois_effet": "2026-1", "lignes": [{"typologie": "X", "statut": "autre", "motif": None, "nombre": 0}]},
           {"mois_effet": "2026-02", "lignes": [{"typologie": "T1", "statut": "ferme", "motif": "TRAVAUX", "nombre": 2}, {"typologie": "T1", "statut": "ferme", "motif": "TRAVAUX", "nombre": 3}]}]
    for x in cas:
        assert pg.evaluate("([s, t, m]) => lotsControler(s, t, m)", [x, typ, mot]) == lots.controler(x, typ, mot)
    assert not err


def test_lots_fiche_saisie_et_groupe(site):
    pg, err = ouvrir(site)
    pg.evaluate("allerA('administrer', 'residence')")
    bloc = pg.inner_text("#lots-bloc")
    assert "Lots au total" in bloc and "En gestion" in bloc and "Hors gestion" in bloc and "Situations saisies" in bloc
    assert pg.locator("#lots-bloc svg.lots-graphe rect").count() >= 12
    assert "⚠" in pg.inner_text(".lots-tab")  # mois de travaux : capacité des KPI supérieure aux lots en gestion
    # Nouvelle situation : 3 T2 sortis de gestion pour fin de bail à partir du dernier mois de la réglette.
    pg.click("#reg-rac button:has-text('Dernier mois')")
    pg.click("#lots-nouvelle")
    n = pg.locator("#lots-lignes tr").count()
    pg.click("#lots-ajout")
    pg.select_option(f"#lots-lignes tr >> nth={n} >> [data-k=typologie]", "T2")
    pg.select_option(f"#lots-lignes tr >> nth={n} >> [data-k=statut]", "hors_gestion")
    pg.select_option(f"#lots-lignes tr >> nth={n} >> [data-k=motif]", "FIN_BAIL")
    pg.fill(f"#lots-lignes tr >> nth={n} >> [data-k=nombre]", "3")
    pg.dispatch_event(f"#lots-lignes tr >> nth={n} >> [data-k=nombre]", "change")
    pg.fill("#lots-com", "Trois T2 rendus aux propriétaires")
    pg.click("#lots-ok")
    pg.wait_for_selector("#lots-modale", state="detached")
    dm = pg.evaluate("fenetre()[fenetre().length - 1]")
    e = pg.evaluate("(m) => lotsEtatMois(lotsDe('DEMO-2004'), m)", dm)
    assert e["hors_gestion"] == 3 and e["total"] == 83 and e["mois_effet"] == dm
    assert "Fin de bail 3" in pg.inner_text("#lots-bloc")
    # Une ligne invalide est refusée avec son motif.
    pg.click("#lots-nouvelle")
    pg.fill("#lots-lignes tr >> nth=0 >> [data-k=nombre]", "0")
    pg.dispatch_event("#lots-lignes tr >> nth=0 >> [data-k=nombre]", "change")
    pg.click("#lots-ok")
    assert "nombre de lots entier" in pg.inner_text("#lots-err")
    pg.click("#lots-annuler")
    # Groupe : somme des résidences et tableau par résidence.
    pg.evaluate("choisir('GROUPE'); allerA('administrer', 'residence')")
    assert "Par résidence" in pg.inner_text("#lots-bloc") and pg.locator("#lots-bloc tr[data-lots-d]").count() == 8
    assert not err


def test_typologies_et_motifs_modifiables(site):
    pg, err = ouvrir(site)
    pg.evaluate("allerA('administrer', 'residence')")
    pg.click("#lots-listes")
    pg.click("#lots-l-typ-plus")
    pg.fill("#lots-l-typ tr >> nth=-1 >> [data-k=code]", "DUPLEX")
    pg.dispatch_event("#lots-l-typ tr >> nth=-1 >> [data-k=code]", "change")
    pg.fill("#lots-l-typ tr >> nth=-1 >> [data-k=libelle]", "Duplex")
    pg.dispatch_event("#lots-l-typ tr >> nth=-1 >> [data-k=libelle]", "change")
    pg.click("#lots-l-mot-plus")
    pg.fill("#lots-l-mot tr >> nth=-1 >> [data-k=code]", "SINISTRE")
    pg.dispatch_event("#lots-l-mot tr >> nth=-1 >> [data-k=code]", "change")
    pg.fill("#lots-l-mot tr >> nth=-1 >> [data-k=libelle]", "Sinistre")
    pg.dispatch_event("#lots-l-mot tr >> nth=-1 >> [data-k=libelle]", "change")
    pg.click("#lots-l-ok")
    pg.wait_for_selector("#lots-listes-modale", state="detached")
    assert pg.evaluate("LOTS.typ.some(function (t) { return t.code === 'DUPLEX'; }) && LOTS.mot.some(function (m) { return m.code === 'SINISTRE'; })")
    pg.click("#lots-nouvelle")
    assert "Duplex" in pg.inner_text("#lots-lignes")
    pg.click("#lots-annuler")
    pg.reload()  # gardé dans le navigateur (démonstration locale)
    pg.wait_for_selector("#rub-haut")
    assert pg.evaluate("LOTS.typ.some(function (t) { return t.code === 'DUPLEX'; })") and not err


def test_accueil_et_saisies_suivent_la_reglette(site):
    pg, err = ouvrir(site, "GROUPE")
    assert not pg.is_visible("#j0-mois")
    pg.click("#reg-rac button:has-text('Dernier mois')")
    dm = pg.evaluate("D.meta.dernier_mois_importe")
    assert pg.evaluate("j0Periode()") == [dm]
    pg.click("#reg-rac button:has-text('12 derniers mois')")
    assert len(pg.evaluate("j0Periode()")) == 12
    pg.evaluate("allerA('saisies', 'saisies')")
    assert "12 / 12 mois" in pg.inner_text("table.j0-saisies") or "/ 12 mois" in pg.inner_text("table.j0-saisies")
    assert not err


AUDIT = r"""() => {
  const out = [], C = document.getElementById('contenu'), vis = e => e.offsetParent !== null;
  const lab = e => e.tagName.toLowerCase() + ' «' + (e.innerText || '').trim().slice(0, 40).replace(/\s+/g, ' ') + '»';
  const lignes = e => { const r = document.createRange(); r.selectNodeContents(e); const t = new Set(); Array.from(r.getClientRects()).forEach(x => { if (x.width > 1) t.add(Math.round(x.top)); }); return t.size; };
  C.querySelectorAll('td,th').forEach(e => { if (vis(e) && getComputedStyle(e).display !== 'table-cell') out.push('cellule hors tableau ' + lab(e)); });
  if (document.documentElement.scrollWidth > window.innerWidth + 1) out.push('page plus large que la fenêtre');
  C.querySelectorAll('*').forEach(e => { if (!vis(e) || e.children.length || !(e.innerText || '').trim() || e.closest('.rap-page') || e.closest('svg') || e.classList.contains('pt')) return;
    if (parseFloat(getComputedStyle(e).fontSize) < 12) out.push('texte < 12 px ' + lab(e)); });
  C.querySelectorAll('td').forEach(e => { const t = (e.innerText || '').trim(); if (vis(e) && /^[^\s@]+@[^\s@]+$/.test(t) && lignes(e) > 1) out.push('adresse coupée ' + t); });
  C.querySelectorAll('.btn, .btn-petit').forEach(e => { if (vis(e) && lignes(e) > 1) out.push('bouton sur deux lignes ' + lab(e)); });
  return out;
}"""


def test_finitions_visuelles_sur_toutes_les_pages(site):
    """Aucune page ne déborde, aucun texte sous 12 px (hors rapport imprimable), cellules et boutons intacts, à 1 180 px."""
    pg, err = ouvrir(site, "GROUPE")
    pg.set_viewport_size({"width": 1180, "height": 900})
    defauts = []
    for per in ("GROUPE", "DEMO-2004"):
        pg.evaluate(f"choisir('{per}')")
        for s, p in pg.evaluate("J0_RUBRIQUES.map(function (r) { return SOUS[r[0]].map(function (x) { return [r[0], x[0]]; }); }).flat()"):
            pg.evaluate(f"allerA('{s}', '{p}')")
            defauts += [f"{per} {p} : {d}" for d in pg.evaluate(AUDIT)]
    assert not defauts, defauts[:10]
    assert not err
