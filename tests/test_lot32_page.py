"""Lot 32 dans un vrai navigateur (données fictives) : éditeur de prompt structuré et bibliothèque commune.

- promptAssembler, promptControler et promptRemplacer donnent exactement ce que donne zenitude/socle/prompt.py ;
- création d'un prompt par l'écran, enregistrement dans la bibliothèque, nouvelle version à la modification ;
- utilisation d'un modèle : champ à compléter obligatoire, copie avec la référence d'utilisation, historique,
  réutilisation ; paquet préparé avec le prompt complété (MISSION.md) ;
- conversion d'une mission en texte libre, duplication ; droits en ligne (auteur ou administrateur).
Ignorés si Playwright n'est pas installé.
"""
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
from zenitude.socle import prompt as P  # noqa: E402


@pytest.fixture(scope="module")
def site(tmp_path_factory):
    dossier = tmp_path_factory.mktemp("site32")
    demo = dossier / "demo"
    generer_demo.main(str(demo))
    donnees = generer_site.construire(str(demo))
    complet = dossier / "complet.html"
    generer_site.ecrire(str(complet), donnees)
    with playwright.sync_playwright() as p:
        try:
            nav = p.chromium.launch()
        except Exception as ex:  # navigateur non installé
            pytest.skip(f"Chromium indisponible : {ex}")
        yield {"nav": nav, "complet": complet, "donnees": donnees}
        nav.close()


def ouvrir(site, perimetre="GROUPE"):
    ctx = site["nav"].new_context(viewport={"width": 1500, "height": 1000}, accept_downloads=True, permissions=["clipboard-read", "clipboard-write"])
    pg = ctx.new_page()
    erreurs = []
    pg.on("pageerror", lambda x: erreurs.append(str(x)))
    pg.on("dialog", lambda x: x.accept())
    pg.goto(site["complet"].as_uri())
    pg.evaluate("sessionStorage.setItem('zen-utilisateur', JSON.stringify({ mail: 'demo@exemple.invalid', nom: 'Démo', ini: 'D' })); localStorage.clear()")
    pg.reload()
    pg.wait_for_selector("#ecran-choix.visible")
    pg.click(f"#ecran-choix [data-p='{perimetre}']")
    pg.wait_for_selector("#rub-haut")
    return pg, erreurs


def cas():
    vide = P.vide()
    complet = P.vide()
    for s in P.SECTIONS:
        complet["sections"][s["code"]] = s.get("defaut") or s["exemple"]
    usage = {"source": "fichiers", "sections": dict(complet["sections"], CONTEXTE="", HYPOTHESES="Aucune 😀 accentuée"), "usage": ["CONTEXTE", "TEMPORALITE"]}
    faux = {"source": "inconnue", "sections": dict(vide["sections"], REGLES="Voir {{budget}} {{ perimetre }}", FORMAT="Court", DONNEES="grand livre", INVENTE="x",
                                                    METHODE="é" * (P.LONGUEUR_SECTION + 1), PERIMETRE="Une seule résidence"), "usage": ["ZZZ"]}
    return [vide, complet, usage, faux]


def test_page_identique_a_la_reference_python(site):
    pg, erreurs = ouvrir(site)
    assert pg.evaluate("promptDef()") == P.definition()
    v = {"perimetre": "Groupe (fictif)", "nb_residences": "8", "residences": "A, B", "periode": "mars 2026", "debut": "", "fin": "2026-03"}
    for p in cas():
        for a in (True, False):
            assert pg.evaluate("(x) => promptAssembler(x[0], x[1], x[2])", [p, v, a]) == P.assembler(p, v, a)
        assert pg.evaluate("(x) => promptAssembler(x)", p) == P.assembler(p)
        for mode in ("modele", "usage"):
            assert pg.evaluate("(x) => promptControler(x[0], x[1])", [p, mode]) == P.controler(p, mode)
    assert pg.evaluate("(x) => promptTextePrompt('T', 'corps', 'paquet', 'C1', 2, 'PR-1')") == P.texte_prompt("T", "corps", "paquet", "C1", 2, "PR-1")
    assert pg.evaluate("promptDepuisTexteLibre(' a ', 'b')") == P.depuis_texte_libre(" a ", "b")
    assert erreurs == []
    pg.close()


def test_creer_enregistrer_modifier(site):
    pg, erreurs = ouvrir(site)
    pg.evaluate("allerA('rapports', 'prompt')")
    pg.wait_for_selector("#pr-apercu")
    assert "« Contexte » est obligatoire." in pg.inner_text("#pr-qualite")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('obligatoire')")
    pg.fill("#pr-titre", "Analyse mensuelle (fictif)")
    pg.fill("#pr-code", "analyse-mensuelle")
    pg.fill("#pr-cat", "Analyse")
    for code in ("ROLE", "FINALITE", "DONNEES", "LIVRABLE"):
        pg.click(f"[data-pr-ex='{code}']")
    pg.fill("#pr-t-CONTEXTE", "Préparer le comité de direction (fictif).")
    pg.check("[data-pr-usage='CONTEXTE']")
    pg.click("#pr-t-REGLES")
    pg.click("[data-pr-var='auteur']")
    assert pg.input_value("#pr-t-REGLES") == "{{auteur}}"
    ap = pg.inner_text("#pr-apercu")
    assert ap.startswith("# Analyse mensuelle (fictif)\n\nJe joins un paquet")
    assert ap.index("### Ton rôle") < ap.index("### Contexte") < ap.index("### Objectif") < ap.index("### Données fournies") < ap.index("### Livrable attendu")
    assert "demo@exemple.invalid" in ap and "Groupe Zenitude (8 résidence(s))" in ap  # variables remplacées dans l'aperçu
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('Enregistré')")
    m = pg.evaluate("missionsListe().find(function (x) { return x.code === 'ANALYSE-MENSUELLE'; })")
    assert m["format"] == "structure" and m["version"] == 1 and m["structure"]["usage"] == ["CONTEXTE"] and m["auteur"] == "demo@exemple.invalid"
    assert m["consignes"] == P.assembler(m["structure"])  # prompt assemblé gardé tel quel pour MISSION.md
    pg.fill("#pr-t-HYPOTHESES", "Aucune.")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('v2')")
    pg.evaluate("allerA('rapports', 'missions')")
    pg.wait_for_selector("text=Analyse mensuelle (fictif)")
    pg.click(f"[data-mi-versions='{m['id']}']")
    assert "Structuré" in pg.inner_text("#contenu") and "v1" in pg.inner_text("#contenu")
    assert erreurs == []
    pg.close()


def test_utiliser_copier_historique_et_paquet(site):
    pg, erreurs = ouvrir(site)
    pg.evaluate("allerA('rapports', 'missions')")
    pg.click("[data-mi-utiliser='demo-2']")
    pg.wait_for_selector("#pr-t-CONTEXTE")
    assert pg.query_selector("#pr-t-ROLE") is None  # champs du modèle figés
    pg.click("#pr-copier")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('Contexte')")  # champ à compléter obligatoire
    pg.fill("#pr-t-CONTEXTE", "Comité de direction de décembre (fictif).")
    pg.click("#pr-copier")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('LOCAL-PR-000001')")
    t = pg.evaluate("navigator.clipboard.readText()")
    assert t.startswith("# Exemple : écarts d’EBITDA\n\n- Prompt : ECARTS-EBITDA, version 1 ; référence d’utilisation : LOCAL-PR-000001\n\n")
    assert "### Contexte\nComité de direction de décembre (fictif)." in t and "{{" not in t and "[À compléter" not in t
    pg.evaluate("allerA('rapports', 'missions')")
    pg.wait_for_selector("text=LOCAL-PR-000001")
    pg.click("[data-pr-reprendre='LOCAL-PR-000001']")
    pg.wait_for_selector("#pr-t-CONTEXTE")
    assert pg.input_value("#pr-t-CONTEXTE") == "Comité de direction de décembre (fictif)."
    pg.click("#pr-paquet")
    pg.wait_for_selector("#soc-telecharger")
    assert "Mission complétée dans l’éditeur" in pg.inner_text("#contenu")
    with pg.expect_download() as dl:
        pg.click("#soc-telecharger")
    z = zipfile.ZipFile(dl.value.path())
    md = z.read("MISSION.md").decode("utf-8")
    assert "Référence d’utilisation du prompt : LOCAL-PR-000002" in md and "Comité de direction de décembre (fictif)." in md
    assert "{{" not in md and "Groupe Zenitude" in md
    u = pg.evaluate("promptUtilisations()[0]")
    assert u["paquet"] == "LOCAL-000001" and u["valeurs"] == {"CONTEXTE": "Comité de direction de décembre (fictif)."}
    assert erreurs == []
    pg.close()


def test_conversion_duplication_et_droits(site):
    pg, erreurs = ouvrir(site)
    pg.evaluate("allerA('rapports', 'missions')")
    pg.click("[data-mi-modifier='demo-1']")
    pg.click("#mi-convertir")
    pg.wait_for_selector("#pr-t-METHODE")
    assert pg.input_value("#pr-t-METHODE").startswith("Pour chaque résidence du paquet")
    pg.click("[data-pr-ex='ROLE']"); pg.click("[data-pr-ex='CONTEXTE']"); pg.click("[data-pr-ex='FINALITE']"); pg.click("[data-pr-ex='DONNEES']")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('v2')")
    assert pg.evaluate("missionsListe().find(function (x) { return x.id === 'demo-1'; }).format") == "structure"
    pg.evaluate("allerA('rapports', 'missions')")
    pg.click("[data-mi-dupliquer='demo-2']")
    pg.wait_for_selector("#pr-code")
    assert pg.input_value("#pr-code") == "ECARTS-EBITDA-COPIE" and pg.input_value("#pr-titre").startswith("Copie de")
    # En ligne : seuls l'auteur et les administrateurs modifient
    r = pg.evaluate("D.enLigne = { email: 'c@exemple.invalid', role: 'collaborateur' }; var r = [missionPeutModifier({ auteur: 'c@exemple.invalid' }), missionPeutModifier({ auteur: 'x@exemple.invalid' })]; "
                    "D.enLigne.role = 'administrateur'; r.push(missionPeutModifier({ auteur: 'x@exemple.invalid' })); D.enLigne = null; r")
    assert r == [True, False, True]
    assert erreurs == []
    pg.close()
