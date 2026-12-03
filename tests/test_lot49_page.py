"""Lot 49 dans un vrai navigateur (base simulée, données fictives) : pages affichées selon les droits du compte
(profil type, exceptions, domaines), bandeau « Consultation seule », page « Comptes et droits », comptes sans profil
inchangés, et page Administration (comptes, exceptions, profils types). Ignorés sans Playwright."""
import json
import re
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE))
from test_lot13_page import CLIENT_SIMULE  # noqa: E402
from test_lot18b_page import FONCTION_SIMULEE, site  # noqa: E402,F401

DOMAINES = ["ACTIVITE", "COMPTA", "ANALYSE", "TRESORERIE", "BUDGET", "LOYERS", "SOCIAL", "RAPPORTS", "REFERENTIELS"]
LIBELLES = {d: d.capitalize() for d in DOMAINES}
MIGRATION = (RACINE / "migrations" / "028_comptes_et_droits.sql").read_text(encoding="utf-8")
# Pages et domaines tels que la migration 028 les déclare (« ('page', 'Libellé', 'Rubrique', 'DOMAINE' ou NULL, ordre) »).
SEMIS = re.findall(r"\('([a-z0-9_]+)', '[^']*', '[^']*', (?:'([A-Z]+)'|NULL), \d+\)", MIGRATION)
PAGES_DOMAINES = {p: d for p, d in SEMIS if d}


def droits(niveaux, pages=None, **autres):
    d = {"email": "admin@exemple.invalid", "type_compte": "collaborateur", "code": "DS-001", "libelle": "Directeur de site",
         "profil_type": "DS", "profil_libelle": "Directeur de site", "perimetre_tous": False,
         "domaines": niveaux, "pages": pages or {}, "pages_domaines": PAGES_DOMAINES, "domaines_libelles": LIBELLES}
    d.update(autres)
    return d


DS = droits(dict({d: "consulter" for d in DOMAINES}, SOCIAL="aucun", BUDGET="modifier"), {"tr_banques": False})
RH = droits(dict({d: "aucun" for d in DOMAINES}, SOCIAL="modifier", BUDGET="modifier"), profil_type="RESP_RH_PAIE")
ANCIEN = droits({d: None for d in DOMAINES}, profil_type=None, profil_libelle=None, code=None, libelle="")


def demarrer(site, role, mes_droits):
    pg = site["nav"].new_page(viewport={"width": 1500, "height": 1000})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.goto(site["vide"].as_uri())
    pg.evaluate(CLIENT_SIMULE + FONCTION_SIMULEE)
    tables = {"donnees_communes": [{"id": "SITE", "contenu": site["commun"]}], "donnees_residences": site["lignes"],
              "groupes": [], "residence_groupe": [], "ajustements": [], "comptes_simules": []}
    pg.evaluate("(a) => { var c = avecFonction(clientSimule(a[0])); window.appelsRpc = [];"
                " c.rpc = function (n) { appelsRpc.push(n); return Promise.resolve(n === 'mes_droits' ? { data: a[2], error: null } : { data: null, error: { message: 'absente' } }); };"
                " return demarrerAvecClient(c, { email: 'admin@exemple.invalid', nom: 'Compte Fictif', role: a[1] }); }",
                [tables, role, mes_droits])
    pg.wait_for_selector("#ecran-choix.visible")
    pg.evaluate("choisir('GROUPE')")
    return pg, erreurs


def test_toutes_les_pages_du_menu_ont_un_domaine():
    gabarit = (RACINE / "interface" / "gabarit.html").read_text(encoding="utf-8")
    debut = gabarit.index("SOUS.accueil = ")
    bloc = gabarit[debut:gabarit.index("var J0_RUBRIQUES", debut)]
    pages = set(re.findall(r'\["([a-z0-9_]+)", "', bloc)) | {"ad_droits"}
    declarees = {p for p, _ in SEMIS}
    assert pages <= declarees, sorted(pages - declarees)
    assert len(PAGES_DOMAINES) >= 50


def pages_du_menu(pg, rubrique):
    return pg.evaluate(f"sousVisibles('{rubrique}').map(function (x) {{ return x[0]; }})")


def test_directeur_de_site(site):
    pg, erreurs = demarrer(site, "collaborateur", DS)
    assert pg.evaluate("appelsRpc").count("mes_droits") == 1 and "donnees_residences_lire" in pg.evaluate("appelsRpc")
    analyser, prevoir = pages_du_menu(pg, "analyser"), pages_du_menu(pg, "prevoir")
    assert "so_synthese" not in analyser and "an_constats" in analyser  # social : aucun accès
    assert "tr_banques" not in prevoir and "tr_position" in prevoir  # page fermée pour le compte
    pg.evaluate("allerA('prevoir', 'tr_banques')")
    assert pg.evaluate("etat.page") == "tr_position"  # renvoyé vers une page autorisée du même groupe
    pg.evaluate("allerA('analyser', 'so_synthese')")
    assert pg.evaluate("etat.page") != "so_synthese"
    pg.evaluate("allerA('piloter', 'synthese')")
    assert "Consultation seule." in pg.inner_text("#contenu")  # niveau « consulter »
    pg.evaluate("allerA('prevoir', 'bu_saisie')")
    assert "Consultation seule." not in pg.inner_text("#contenu")  # budget : modification
    pg.evaluate("allerA('administrer', 'ad_droits')")
    t = pg.inner_text("#contenu")
    assert "DS-001" in t and "Directeur de site" in t and "Aucun accès" in t and "Gérer les comptes" not in t
    assert erreurs == []
    pg.close()


def test_rh_et_paie_voit_le_social(site):
    pg, erreurs = demarrer(site, "collaborateur", RH)
    assert "so_synthese" in pages_du_menu(pg, "analyser")  # jusqu'ici réservé aux administrateurs
    assert pages_du_menu(pg, "piloter") == []  # ni activité, ni comptabilité, ni rapports
    pg.evaluate("allerA('piloter')")
    assert pg.evaluate("etat.page") == "accueil"  # rubrique sans page autorisée
    pg.evaluate("allerA('analyser', 'so_synthese')")
    assert pg.evaluate("etat.page") == "so_synthese"
    assert pg.evaluate("typeof rapPersonnelHtml") == "function" and pg.evaluate("aDroitExplicite('SOCIAL', 'modifier')") is True
    assert erreurs == []
    pg.close()


def test_tresorerie_ouverte_par_le_profil(site):
    comptable = droits({d: "consulter" for d in DOMAINES}, profil_type="RESP_COMPTABLE")
    pg, erreurs = demarrer(site, "collaborateur", comptable)
    pg.evaluate("allerA('prevoir', 'tr_banques')")
    t = pg.inner_text("#contenu")
    assert pg.evaluate("etat.page") == "tr_banques" and "Vue réservée aux administrateurs" not in t and "Consultation seule." in t
    assert erreurs == []
    pg.close()


def test_compte_sans_profil_inchange(site):
    pg, erreurs = demarrer(site, "collaborateur", ANCIEN)
    assert "so_synthese" not in pages_du_menu(pg, "analyser") and "tr_banques" not in pages_du_menu(pg, "prevoir")
    assert "an_constats" in pages_du_menu(pg, "analyser")
    pg.evaluate("allerA('piloter', 'synthese')")
    assert "Consultation seule." not in pg.inner_text("#contenu")
    assert erreurs == []
    pg.close()


def test_administrateur_voit_tout(site):
    pg, erreurs = demarrer(site, "administrateur", droits({d: "valider" for d in DOMAINES}, type_compte="administrateur", profil_type="CDG"))
    assert "so_synthese" in pages_du_menu(pg, "analyser") and "tr_banques" in pages_du_menu(pg, "prevoir")
    pg.evaluate("allerA('administrer', 'ad_droits')")
    assert pg.locator("a[href='administration.html']").count() == 1
    assert erreurs == []
    pg.close()


# ---------------------------------------------------------------------------------------- Administration
SUPABASE_SIMULE = CLIENT_SIMULE + """
window.supabase = { createClient: function () {
  var c = clientSimule(window.TABLES_ADMIN);
  c.rpc = function (n) { return Promise.resolve({ data: n === 'droits_effectifs' ? window.EFFECTIFS : null, error: null }); };
  c.auth = { getSession: function () { return Promise.resolve({ data: { session: { user: { email: 'admin1@exemple.invalid' } } } }); },
             signOut: function () { return Promise.resolve({}); } };
  return c; } };
"""


def tables_admin():
    types = [{"code": "CDG", "libelle": "Contrôle de gestion", "type_compte": "administrateur", "perimetre_tous": True, "description": "", "ordre": 1, "actif": True},
             {"code": "DS", "libelle": "Directeur de site", "type_compte": "collaborateur", "perimetre_tous": False, "description": "", "ordre": 2, "actif": True}]
    doms = [{"code": d, "libelle": LIBELLES[d], "description": "", "ordre": i} for i, d in enumerate(DOMAINES)]
    return {
        "profils": [{"email": "admin1@exemple.invalid", "nom": "Admin Un", "role": "administrateur", "actif": True, "profil_type": "CDG", "code": None, "libelle": "", "perimetre_tous": None},
                    {"email": "ds@exemple.invalid", "nom": "Dir Site", "role": "collaborateur", "actif": True, "profil_type": "DS", "code": "DS-001", "libelle": "Directeur de site Lyon", "perimetre_tous": None}],
        "residences": [{"id": "RES-001", "libelle": "Résidence fictive"}], "groupes": [], "residence_groupe": [], "parcs": [],
        "profils_types": types,
        "profils_types_domaines": [{"profil_type": "DS", "domaine": d, "niveau": "aucun" if d == "SOCIAL" else "consulter"} for d in DOMAINES],
        "profils_types_pages": [], "comptes_domaines": [{"email": "ds@exemple.invalid", "domaine": "BUDGET", "niveau": "modifier"}], "comptes_pages": [],
        "droits_domaines": doms, "droits_pages": [{"page": "tr_banques", "libelle": "Comptes bancaires", "rubrique": "Prévoir", "domaine": "TRESORERIE", "ordre": 1},
                                                  {"page": "accueil", "libelle": "Accueil", "rubrique": "Accueil", "domaine": None, "ordre": 0}],
        "droits_comptes_sociaux": [{"prefixe": "64", "libelle": "Charges de personnel"}], "droits_journal": []}


@pytest.fixture
def admin(site):
    pg = site["nav"].new_page(viewport={"width": 1500, "height": 1000})
    erreurs = []
    pg.on("pageerror", lambda e: erreurs.append(str(e)))
    pg.on("dialog", lambda d: d.accept())
    pg.route("**/fonts.googleapis.com/**", lambda r: r.abort())
    pg.route("**/fonts.gstatic.com/**", lambda r: r.abort())
    pg.route("**/supabase.min.js", lambda r: r.fulfill(status=200, content_type="application/javascript",
                                                       body="window.TABLES_ADMIN = " + json.dumps(tables_admin()) + "; window.EFFECTIFS = {};" + SUPABASE_SIMULE))
    pg.goto((RACINE / "administration.html").as_uri())
    pg.wait_for_selector("text=Créer un compte")
    yield pg, erreurs
    pg.close()


def ecritures(pg, table):
    return [q for q in pg.evaluate("journalBase") if q["table"] == table and q["op"] != "select"]


def test_admin_comptes_et_exceptions(admin):
    pg, erreurs = admin
    t = pg.inner_text("main")
    assert "Profil Directeur de site + 1 exception" in t and "DS-001" in t
    pg.fill("#u-email", "Nouveau.Compte@exemple.invalid")
    pg.fill("#u-nom", "Nouveau Compte")
    pg.fill("#u-code", "ds-002")
    pg.select_option("#u-prof", "DS")
    pg.click("text=Créer le compte")
    pg.wait_for_timeout(200)
    ins = ecritures(pg, "profils")[-1]
    assert ins["op"] == "insert" and ins["valeurs"]["email"] == "nouveau.compte@exemple.invalid"
    assert ins["valeurs"]["code"] == "DS-002" and ins["valeurs"]["profil_type"] == "DS" and ins["valeurs"]["role"] == "collaborateur"
    pg.click("button:has-text('Droits…')")
    pg.wait_for_selector("#editeur-compte")
    pg.select_option("[aria-label='Exception Social']", "consulter")
    pg.select_option("[aria-label='Exception Budget']", "")
    pg.select_option("[aria-label='Page Comptes bancaires']", "0")
    pg.click("text=Enregistrer les droits")
    pg.wait_for_timeout(300)
    dom = ecritures(pg, "comptes_domaines")
    assert any(q["op"] == "upsert" and q["valeurs"] == {"email": "ds@exemple.invalid", "domaine": "SOCIAL", "niveau": "consulter"} for q in dom)
    assert any(q["op"] == "delete" and ["domaine", "BUDGET"] in q["filtres"] for q in dom)
    assert any(q["op"] == "upsert" and q["valeurs"] == {"email": "ds@exemple.invalid", "page": "tr_banques", "visible": False} for q in ecritures(pg, "comptes_pages"))
    assert erreurs == []


def test_admin_garde_fou_et_profils(admin):
    pg, erreurs = admin
    pg.select_option("[aria-label='Profil de admin1@exemple.invalid']", "DS")
    assert "propres droits" in pg.inner_text(".message")
    assert ecritures(pg, "profils") == []  # rien n'est envoyé
    pg.click("button[role=tab]:has-text('Profils types')")
    pg.click("tr:has-text('Directeur de site') button:has-text('Dupliquer')")
    pg.fill("#pt-lib", "Directeur de site adjoint")
    pg.select_option("[aria-label='Niveau Loyers']", "modifier")
    pg.click("text=Créer le profil")
    pg.wait_for_timeout(300)
    ins = ecritures(pg, "profils_types")[-1]
    assert ins["op"] == "insert" and ins["valeurs"]["code"] == "DS_COPIE" and ins["valeurs"]["type_compte"] == "collaborateur"
    niv = ecritures(pg, "profils_types_domaines")[-1]["valeurs"]
    assert len(niv) == len(DOMAINES) and {"profil_type": "DS_COPIE", "domaine": "LOYERS", "niveau": "modifier"} in niv
    assert {"profil_type": "DS_COPIE", "domaine": "SOCIAL", "niveau": "aucun"} in niv
    pg.click("button[role=tab]:has-text('Pages et domaines')")
    pg.select_option("[aria-label='Domaine de la page Comptes bancaires']", "COMPTA")
    pg.wait_for_timeout(200)
    assert ecritures(pg, "droits_pages")[-1]["valeurs"] == {"domaine": "COMPTA"}
    pg.click("button[role=tab]:has-text('Journal des droits')")
    assert "Aucune modification" in pg.inner_text("main")
    assert erreurs == []
