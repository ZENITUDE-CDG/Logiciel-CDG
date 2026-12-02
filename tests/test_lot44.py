"""Lot 44 (décision 0035) : exercices, historique FEC, frise sans date figée, dernier mois arrêté par société.
Données fictives uniquement."""
import base64
import gzip
import json
import pathlib
import sys
from datetime import date

import pytest

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE / "tests"))
sys.path.insert(0, str(RACINE / "interface"))
sys.path.insert(0, str(RACINE))
import fec_fictif  # noqa: E402
import generer_demo  # noqa: E402
import generer_site  # noqa: E402
import publier_supabase as pub  # noqa: E402
import source_pennylane  # noqa: E402
from zenitude.connecteurs import fec, historique  # noqa: E402

D1, F1 = date(2023, 10, 1), date(2024, 9, 30)
D2, F2 = date(2024, 10, 1), date(2025, 9, 30)


# ------------------------------------------------------------------------------------------------ lecture du FEC

def test_lecture_fec_tabulation_bom_et_totaux():
    octets = fec_fictif.octets_fec(D1, F1)
    lignes, r = fec.lire(octets, "123456789FEC20240930.txt")
    assert r["lignes"] == len(lignes) == 2 + 12 * 10 and r["lignes_rejetees"] == 0
    assert r["equilibre"] and r["ecritures_desequilibrees"] == 0 and r["ecritures"] == 1 + 12 * 5
    assert r["exercice_propose"] == ["2023-10-01", "2024-09-30"] and r["lignes_a_nouveaux"] == 2
    assert r["premiere_date"] == "2023-10-01" and r["derniere_date"] == "2024-09-28"
    assert r["totaux"]["debit"] == r["totaux"]["credit"]
    an = [l for l in lignes if l["an"]]
    assert {l["journal"] for l in an} == {"AN"}  # « A-nouveaux » normalisé, comme la démonstration
    texte = json.dumps({k: v for k, v in r.items() if k != "totaux"})
    assert r["totaux"]["debit"].split(".")[0] not in texte  # aucun montant hors des totaux d'affichage


def test_variantes_pipe_windows_1252_montant_sens_et_rejets():
    texte = fec_fictif.texte_fec(D1, date(2023, 11, 30), sep="|").replace("Hébergement", "Hébergement été")
    lignes, r = fec.lire(texte.encode("cp1252"), "export.txt")
    assert r["equilibre"] and any("été" in l["libelle"] for l in lignes)
    assert r["exercice_propose"] == ["2023-10-01", "2023-11-30"]  # sans date dans le nom : fin du dernier mois
    entete = "JournalCode;EcritureNum;EcritureDate;CompteNum;Montant;Sens\n"
    corps = "VT;1;20240105;411000;120,50;D\nVT;1;20240105;706000;120,50;C\nVT;2;2024-13-01;706000;1;C\nVT;3;20240106;;1;C\n"
    lignes, r = fec.lire((entete + corps).encode(), "x.csv")
    assert r["lignes"] == 2 and r["lignes_rejetees"] == 2 and r["equilibre"]
    assert [e["motif"] for e in r["erreurs"]] == ["date d'écriture illisible", "numéro de compte absent"]
    with pytest.raises(fec.ErreurFec):
        fec.lire(b"JournalCode\tEcritureNum\n", "x")  # colonnes obligatoires absentes
    with pytest.raises(fec.ErreurFec):
        fec.lire(b"", "x")


def test_desequilibre_detecte_et_conversion_vers_ecritures():
    _, r = fec.lire(fec_fictif.octets_fec(D1, date(2023, 12, 31), desequilibre=100), "x")
    assert not r["equilibre"] and r["ecritures_desequilibrees"] == 1
    lignes, _ = fec.lire(fec_fictif.octets_fec(D1, F1), "x")
    ecr, hors = fec.vers_ecritures(lignes, "DEMO-2001", date(2023, 11, 1), F1)
    assert hors == 2 + 10 and all(e["exercice"] == "2023-11-01/2024-09-30" for e in ecr)
    assert all(e["lettrage"].startswith("F") for e in ecr if e["lettrage"])  # jamais confondu avec Pennylane
    assert any(e["tiers"] == "CLI001" for e in ecr) and all(":" not in e["piece"] for e in ecr)


# ------------------------------------------------------------------------------------------------ fusion et rangs

def _ligne(d, jour, journal="VT", compte="706", debit="", credit="1.00"):
    return {"dossier": d, "exercice": "", "date": jour, "journal": journal, "piece": "P1", "compte": compte,
            "libelle": "fictif", "debit": debit, "credit": credit, "tiers": "", "lettrage": "", "echeance": ""}


def test_fusion_pennylane_prioritaire_et_a_nouveaux():
    exos = {"X": [{"debut": "2025-01-01", "fin": "2025-12-31", "cloture": False, "origine": "pennylane"}]}
    principales = [_ligne("X", "2025-01-01", "AN", "512", "5.00", ""), _ligne("X", "2025-03-01")]
    hist = [{"dossier": "X", "debut": date(2024, 1, 1), "fin": date(2024, 12, 31), "ref": 7,
             "lignes": [_ligne("X", "2024-06-01"), _ligne("X", "2024-01-01", "AN")]},
            {"dossier": "X", "debut": date(2025, 1, 1), "fin": date(2025, 12, 31), "ref": 8,
             "lignes": [_ligne("X", "2025-02-01")]}]  # même exercice que Pennylane : écarté
    lignes, ex, r = historique.fusionner(principales, exos, hist)
    dates = sorted((l["date"], l["journal"]) for l in lignes)
    # AN de 2025 écartés (2024 repris juste avant) ; AN de 2024 gardés (rien avant) ; ligne FEC de 2025 écartée
    assert dates == [("2024-01-01", "AN"), ("2024-06-01", "VT"), ("2025-03-01", "VT")]
    assert r["X"]["fec_reprises"] == 2 and r["X"]["fec_ecartees"] == 1 and r["X"]["an_ecartees"] == 1
    assert [(e["debut"], e["origine"]) for e in ex["X"]] == [("2024-01-01", "fec"), ("2025-01-01", "pennylane")]
    assert exos["X"][0]["origine"] == "pennylane" and len(exos["X"]) == 1  # arguments non modifiés
    # Exercice FEC qui chevauche un exercice Pennylane aux dates différentes : celui de Pennylane fait foi
    _, ex2, r2 = historique.fusionner([], {"X": exos["X"]}, [{"dossier": "X", "debut": date(2024, 7, 1), "fin": date(2025, 6, 30), "lignes": []}])
    assert len(ex2["X"]) == 1 and r2["X"]["exercices_chevauchants"] == ["2024-07-01/2025-06-30"]


def test_rangs_autant_d_exercices_que_connus_et_projection():
    liste = [{"debut": f"{a}-10-01", "fin": f"{a + 1}-09-30", "cloture": a < 2025, "origine": "fec" if a < 2024 else "pennylane"}
             for a in range(2019, 2026)]
    r = historique.rangs(liste, (date(2025, 10, 1), date(2026, 9, 30)))
    assert [x["rang"] for x in r] == ["N-6", "N-5", "N-4", "N-3", "N-2", "N-1", "N", "N+1"]
    assert r[-1] == {"debut": "2026-10-01", "fin": "2027-09-30", "cloture": False, "origine": "projection", "rang": "N+1"}
    # Exercice court (neuf mois) puis projection de douze mois ; sans référence : le plus récent
    court = [{"debut": "2025-04-01", "fin": "2025-12-31", "cloture": False, "origine": "pennylane"}]
    assert [(x["rang"], x["fin"]) for x in historique.rangs(court, None)] == [("N", "2025-12-31"), ("N+1", "2026-12-31")]
    # Exercice suivant déjà ouvert : pas de projection ajoutée
    deux = liste[-2:]
    assert [x["origine"] for x in historique.rangs(deux, (date(2024, 10, 1), None))] == ["pennylane", "pennylane"]


def test_dernier_mois_automatique():
    ms = {"2026-09", "2026-10", "2026-11", "2026-12", "2027-01"}
    assert historique.dernier_mois_auto(ms, date(2026, 12, 2)) == "2026-11"  # décembre en cours : pas arrêté
    assert historique.dernier_mois_auto(ms, date(2027, 1, 15)) == "2026-12"
    assert historique.dernier_mois_auto({"2027-02"}, date(2026, 12, 2)) is None
    assert historique.ajouter_mois("2026-11", 3) == "2027-02" and historique.ajouter_mois("2026-01", -1) == "2025-12"


# ------------------------------------------------------------------------------------------------ site complet

@pytest.fixture(scope="module")
def site(tmp_path_factory):
    """Démonstration + historique FEC de deux exercices pour DEMO-2001 (octobre-septembre)."""
    base = tmp_path_factory.mktemp("l44")
    demo = base / "demo"
    generer_demo.main(str(demo))
    hist = []
    for i, (d, f) in enumerate(((D1, F1), (D2, F2))):
        lignes, _ = fec.lire(fec_fictif.octets_fec(d, f, graine=i), "x")
        ecr, _ = fec.vers_ecritures(lignes, "DEMO-2001", d, f)
        hist.append({"dossier": "DEMO-2001", "debut": d, "fin": f, "lignes": ecr, "ref": i + 1})
    source = base / "source"
    rapport = {}
    source_pennylane.assembler(str(demo), str(source), historiques=hist, rapport=rapport)
    return {"demo": str(demo), "source": str(source), "D": generer_site.construire(str(source)),
            "D0": generer_site.construire(str(demo)), "rapport": rapport}


def test_exercices_et_frise_avec_l_historique(site):
    D = site["D"]
    imp = {x["rang"]: x for x in D["imports"]["DEMO-2001"]}
    assert imp["N-2"]["origine"] == "fec" and imp["N-2"]["ecritures"] > 0 and imp["N-2"]["cloture"]
    # N-1 déclaré par la démonstration mais sans écriture, complété par le FEC (mêmes dates) : origine FEC
    assert imp["N-1"]["debut"] == "2024-10-01" and imp["N-1"]["ecritures"] > 0 and imp["N-1"]["origine"] == "fec"
    assert imp["N"]["debut"] == "2025-10-01" and imp["N+1"]["fin"] == "2027-09-30"
    assert D["calcul"]["mois"][0] == "2023-10" and D["calcul"]["mois"][-1] == "2027-12"
    # À-nouveaux : ceux de N-1 (FEC) et de N (démonstration) écartés, les exercices précédents étant repris
    r = site["rapport"]["DEMO-2001"]
    assert r["an_ecartees"] > 0 and r["fec_ecartees"] == 0
    # Les autres sociétés : soldes inconnus (None), jamais zéro, avant leur première écriture
    t = D["tresorerie"]["dossiers"]["DEMO-2002"]
    assert t["position"]["2024-01"] is None and t["position"]["2025-10"] is not None
    assert D["couverture"]["DEMO-2002"]["2024-01"]["compta"] is False


def test_historique_sans_effet_sur_les_autres_societes(site):
    D, D0 = site["D"], site["D0"]
    for d in ("DEMO-2002", "DEMO-2005"):
        a = {m: v for m, v in D["calcul"]["compta"][d].items()}
        assert a == D0["calcul"]["compta"][d]
    assert D["meta"]["dernier_mois_importe"] == D0["meta"]["dernier_mois_importe"] == "2026-10"


def test_dernier_mois_par_societe(tmp_path, monkeypatch):
    demo = tmp_path / "demo"
    generer_demo.main(str(demo))
    # Une société sans clôture saisie : dernier mois complet avec écritures, d'après la date du jour
    (demo / "arretes.csv").write_text("dossier;dernier_mois\nDEMO-2001;2026-08\n", encoding="utf-8")
    monkeypatch.setenv("ZENITUDE_AUJOURDHUI", "2026-12-02")
    D = generer_site.construire(str(demo))
    par = {r["dossier"]: r for r in D["residences"]}
    assert par["DEMO-2001"]["dernier_mois"] == "2026-08" and par["DEMO-2001"]["arrete"] == "saisi"
    assert par["DEMO-2002"]["dernier_mois"] == "2026-11" and par["DEMO-2002"]["arrete"] == "automatique"
    assert D["meta"]["dernier_mois_importe"] == "2026-11" and D["meta"]["annee"] == 2026
    imp = {x["rang"]: x for x in D["imports"]["DEMO-2001"]}
    assert imp["N"]["periode_importee"][1] <= "2026-08-31"  # écritures comptées jusqu'au mois arrêté de la société
    assert imp["N+1"]["periode_importee"] is None
    monkeypatch.setenv("ZENITUDE_AUJOURDHUI", "2027-02-10")
    assert generer_site.construire(str(demo))["meta"]["dernier_mois_importe"] == "2026-12"  # dernier mois écrit
    (demo / "arretes.csv").write_text("dossier;dernier_mois\nDEMO-2001;2026-13\n", encoding="utf-8")
    with pytest.raises(ValueError):
        generer_site.construire(str(demo))


# ------------------------------------------------------------------------------------------------ publication

def _morceaux(octets, taille=50):
    b = base64.b64encode(gzip.compress(octets)).decode()
    return [{"morceau": i, "donnees": b[k:k + taille]} for i, k in enumerate(range(0, len(b), taille))]


def test_lecture_des_historiques_deposes():
    octets = fec_fictif.octets_fec(D1, F1)
    mx = _morceaux(octets)
    depots = [{"id": 1, "residence_id": "RES-001", "exercice_debut": "2023-10-01", "exercice_fin": "2024-09-30", "nom_fichier": "f.txt", "morceaux": len(mx)},
              {"id": 2, "residence_id": "RES-REEL", "exercice_debut": "2023-10-01", "exercice_fin": "2024-09-30", "nom_fichier": "f.txt", "morceaux": 1},
              {"id": 3, "residence_id": "RES-002", "exercice_debut": "2023-10-01", "exercice_fin": "2024-09-30", "nom_fichier": "f.txt", "morceaux": len(mx) + 1}]
    residences = [{"id": "RES-001", "dossier_pennylane": "DEMO-2001", "fictif": True}, {"id": "RES-002", "dossier_pennylane": "DEMO-2002", "fictif": True},
                  {"id": "RES-REEL", "dossier_pennylane": "D-REEL", "fictif": False}]
    vus = []

    def envoyer(methode, url, cle, corps=None, prefer=None):
        chemin = url.split("/rest/v1/")[1]
        vus.append(chemin)
        if chemin.startswith("historique_fec?"):
            return depots
        if chemin.startswith("historique_fec_morceaux?fec_id=eq.1&"):
            return mx
        if chemin.startswith("historique_fec_morceaux?fec_id=eq.3&"):
            return mx  # un morceau manque : ignoré
        raise AssertionError(chemin)
    hist, avert = pub.lire_historiques("https://x.supabase.co", "cle", residences, envoyer)
    assert [h["dossier"] for h in hist] == ["DEMO-2001"] and hist[0]["debut"] == D1 and len(hist[0]["lignes"]) == 122
    assert any("réelle" in a for a in avert) and any("incomplet" in a for a in avert)
    assert not any("fec_id=eq.2" in v for v in vus)  # fichier d'une société réelle jamais lu


def test_calcul_avec_historique_publie_les_volumes(tmp_path):
    demo = tmp_path / "demo"
    generer_demo.main(str(demo))
    lignes, _ = fec.lire(fec_fictif.octets_fec(D2, F2), "x")
    ecr, _ = fec.vers_ecritures(lignes, "DEMO-2003", D2, F2)
    commun, par = pub.calculer(str(demo), historiques=[{"dossier": "DEMO-2003", "debut": D2, "fin": F2, "lignes": ecr, "ref": 5}])
    h = par["DEMO-2003"]["historique"]
    assert h["fec_reprises"] == len(ecr) and h["fec"][0]["ref"] == 5
    assert "historique" not in par["DEMO-2001"]
    assert "DEMO-2003" not in json.dumps(commun, ensure_ascii=False)
