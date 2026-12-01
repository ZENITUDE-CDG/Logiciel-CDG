"""Lots 32 et 33 en ligne (base simulée, données fictives) : bibliothèque commune de prompts (migration 021),
journal des utilisations, migration absente ; rapport d'activité pour un directeur de site en lecture seule.
Ignorés si Playwright n'est pas installé."""
import pathlib
import sys

import pytest

playwright = pytest.importorskip("playwright.sync_api")

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE))
from test_lot18b_page import demarrer, site  # noqa: E402,F401
from zenitude.socle import prompt as P  # noqa: E402


def tables32():
    s = P.vide()
    s["sections"].update({"ROLE": "Tu es contrôleur de gestion (fictif).", "CONTEXTE": "", "FINALITE": "Expliquer l’EBITDA (fictif).",
                          "DONNEES": "cr_gestion_periode.csv", "LIVRABLE": "Une note d’une page (fictif)."})
    s["usage"] = ["CONTEXTE"]
    m = {"id": 7, "code": "AUTRE-AUTEUR", "categorie": "Analyse", "titre": "Prompt d’un collègue", "description": "", "consignes": P.assembler(s), "livrables": "",
         "actif": True, "version": 3, "format": "structure", "structure": s, "cree_par": "autre@exemple.invalid", "modifie_par": "autre@exemple.invalid", "modifie_le": "2026-11-30T10:00:00Z"}
    return {"missions_claude": [m], "missions_versions": [], "paquets_claude": [], "prompts_utilisations": []}


def test_bibliotheque_en_ligne(site):
    pg, erreurs = demarrer(site, role="collaborateur", tables_en_plus=tables32())
    assert pg.evaluate("D.lot32") is True
    pg.evaluate("choisir('GROUPE'); allerA('rapports', 'prompts')")
    pg.wait_for_selector("text=Prompt d’un collègue")
    assert pg.query_selector("[data-mi-modifier='7']") is None and pg.query_selector("[data-mi-utiliser='7']")  # pas l'auteur : utilise, ne modifie pas
    pg.click("[data-mi-utiliser='7']")
    pg.fill("#pr-t-CONTEXTE", "Comité de direction (fictif).")
    pg.click("#pr-copier")
    pg.wait_for_function("tablesTest.prompts_utilisations.length === 1")
    u = pg.evaluate("tablesTest.prompts_utilisations[0]")
    assert u["mission_id"] == 7 and u["mission_code"] == "AUTRE-AUTEUR" and u["mission_version"] == 3 and u["valeurs"] == {"CONTEXTE": "Comité de direction (fictif)."}
    assert u["paquet"] is None and u["du"] <= u["au"] and len(u["dossiers"]) > 1
    # Création par un collaborateur : format et structure envoyés, prompt assemblé dans les consignes
    pg.click("#pr-biblio")
    pg.click("#pr-nouveau")
    pg.fill("#pr-titre", "Mon prompt (fictif)")
    pg.fill("#pr-code", "MON-PROMPT")
    for code in ("ROLE", "CONTEXTE", "FINALITE", "DONNEES", "LIVRABLE"):
        pg.click(f"[data-pr-ex='{code}']")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("tablesTest.missions_claude.length === 2")
    n = pg.evaluate("tablesTest.missions_claude[1]")
    assert n["format"] == "structure" and n["consignes"] == P.assembler(n["structure"]) and n["livrables"] == ""
    assert erreurs == []
    pg.close()


def test_migration_absente_et_rapport_directeur(site):
    pg, erreurs = demarrer(site, tables_en_plus=tables32())
    pg.evaluate("D.lot32 = false; choisir('GROUPE'); allerA('rapports', 'prompts')")
    pg.click("#pr-nouveau")
    for code in ("ROLE", "CONTEXTE", "FINALITE", "DONNEES", "LIVRABLE"):
        pg.click(f"[data-pr-ex='{code}']")
    pg.fill("#pr-titre", "Test")
    pg.fill("#pr-code", "TEST-MIG")
    pg.click("#pr-enregistrer")
    pg.wait_for_function("document.querySelector('#pr-etat').textContent.includes('migration 021')")
    assert len(pg.evaluate("tablesTest.missions_claude")) == 1
    pg.close()
    pg, erreurs = demarrer(site, role="lecture", tables_en_plus=tables32())
    pg.evaluate("choisir('GROUPE'); allerA('rapports', 'rapport_activite')")
    pg.wait_for_selector(".rap-page")
    t = pg.inner_text("#rap-doc")
    assert "TABLEAU DE BORD" in t.upper() and "réservés aux administrateurs" in t  # directeur en lecture seule : pas de DSN
    assert erreurs == []
    pg.close()
