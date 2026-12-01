"""Lot 39 - référence Python du suivi des loyers (zenitude/loyers/calcul.py) sur des cas construits à la main."""
import pathlib
import sys

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE))
from zenitude.loyers import calcul as c  # noqa: E402

D = "TEST-1"


def hyp(i, **kw):
    h = {"id": i, "dossier": D, "libelle": "Bail", "type": "initial", "periodicite": "M", "terme": "echoir", "decalage": 0,
         "mois_depart": "2026-01", "taux_tva": "0", "archivee": False}
    h.update(kw)
    return h


def ligne(i, date, piece, compte, montant, tiers="", lettrage="", journal="HA"):
    return [f"{piece}-{i}", date, journal, piece, compte, "fictif", montant, tiers, lettrage, ""]


def modele(hyps, paliers, officiels, ecritures=None, couverts=None, dernier="2026-12", residences=None, parametres=None):
    mois = [f"2026-{m:02d}" for m in range(1, 13)]
    return c.Loyers(hyps, paliers, officiels, residences or {}, parametres or {}, {D: ecritures or []},
                    {D: couverts if couverts is not None else mois}, dernier)


def test_arrondis_et_douze_mois_exacts():
    assert c.div_arrondi(5, 2) == 3 and c.div_arrondi(-5, 2) == -3 and c.div_arrondi(4, 3) == 1
    assert c.avec_tva(1000000, "10") == 1100000 and c.avec_tva(333, "5.5") == 351
    L = modele([hyp(1)], [{"id": 1, "hypothese_id": 1, "mois_effet": "2026-03", "montant_annuel": 31000000}], [])
    assert L.charge(1, "2026-02") is None  # avant le premier montant : aucun loyer, pas zéro
    douze = [L.charge(1, c.mois_de(c.idx("2026-03") + k)) for k in range(12)]
    assert sum(douze) == 31000000 and max(douze) - min(douze) <= 1


def test_officiel_date_et_non_calculable():
    P = [{"id": 1, "hypothese_id": 1, "mois_effet": "2026-01", "montant_annuel": 1200000},
         {"id": 2, "hypothese_id": 2, "mois_effet": "2026-01", "montant_annuel": 2400000}]
    L = modele([hyp(1), hyp(2, type="tribunal")], P, [{"id": 1, "dossier": D, "hypothese_id": 1, "mois_effet": "2026-02"},
                                                      {"id": 2, "dossier": D, "hypothese_id": 2, "mois_effet": "2026-06"}])
    assert [L.attendu(D, m) for m in ("2026-01", "2026-02", "2026-05", "2026-06")] == [None, 100000, 100000, 200000]
    a = L.analyser(D, ["2026-01", "2026-02"])
    assert [x["cle"] for x in a["alertes"] if x["code"] == "L1"] == ["L1|TEST-1|2026-01"]


def test_echeances_trimestre_echu_tva_et_decalage():
    L = modele([hyp(1, periodicite="T", terme="echu", decalage=1, mois_depart="2025-10", taux_tva="10")],
               [{"id": 1, "hypothese_id": 1, "mois_effet": "2026-01", "montant_annuel": 1200000}],
               [{"id": 1, "dossier": D, "hypothese_id": 1, "mois_effet": "2025-10"}])
    # trimestre janvier-mars, échu (avril) + 1 mois de décalage : dû en mai ; octobre-décembre 2025 sans loyer : rien en février
    assert L.echeances_dues(D, "2026-02") == []
    e = L.echeances_dues(D, "2026-05")
    assert [(x["debut"], x["fin"], x["ht"], x["ttc"]) for x in e] == [("2026-01", "2026-03", 300000, 330000)]
    assert L.echeances_dues(D, "2026-04") == []


def test_payes_par_lettrage_tiers_et_retard_premier_du_premier_paye():
    H = [hyp(1)]
    P = [{"id": 1, "hypothese_id": 1, "mois_effet": "2026-01", "montant_annuel": 1200000}]
    O = [{"id": 1, "dossier": D, "hypothese_id": 1, "mois_effet": "2026-01"}]
    E = []
    for i, m in enumerate(("01", "02", "03", "04")):
        E += [ligne(1, f"2026-{m}-28", f"HA{i}", "6132", -100000), ligne(2, f"2026-{m}-28", f"HA{i}", "401", 100000, "COPRO", f"L{i}")]
    E += [ligne(1, "2026-02-10", "BQ1", "401", -100000, "COPRO", "L0", "BQ"), ligne(2, "2026-02-10", "BQ1", "512", 100000, journal="BQ"),
          ligne(1, "2026-03-10", "BQ2", "401", -50000, "AUTRE", "", "BQ"), ligne(2, "2026-03-10", "BQ2", "512", 50000, journal="BQ"),
          ligne(1, "2026-03-15", "BQ3", "401", -9000, "FOU9", "LX", "BQ"), ligne(2, "2026-03-15", "BQ3", "512", 9000, journal="BQ")]
    L = modele(H, P, O, E, dernier="2026-04")
    assert L.paye(D, "2026-02") == 100000 and L.paye(D, "2026-03") == 0  # non lettré et tiers non déclaré : pas un loyer
    assert L.comptabilise(D, "2026-03") == 100000 and L.paye(D, "2026-05") is None
    L2 = modele(H, P, O, E, dernier="2026-04", residences={D: {"tiers_bailleurs": ["AUTRE"]}})
    assert L2.paye(D, "2026-03") == 50000
    a = L2.analyser(D, ["2026-01", "2026-02", "2026-03", "2026-04"])
    assert [(x["du"], x["paye"], x["reste"], x["en_retard"]) for x in a["echeances"]] == [
        ("2026-01", 100000, 0, False), ("2026-02", 50000, 50000, True), ("2026-03", 0, 100000, True), ("2026-04", 0, 100000, False)]
    assert (a["reste"], a["retard"]) == (250000, 150000)
    assert [x["cle"] for x in a["alertes"]] == ["L3|TEST-1|2026-02|2026-02", "L3|TEST-1|2026-03|2026-03"]


def test_ecart_comptabilise_sur_periode_du_bail_et_seuils():
    H = [hyp(1, periodicite="T", mois_depart="2026-01")]
    P = [{"id": 1, "hypothese_id": 1, "mois_effet": "2026-01", "montant_annuel": 1200000}]
    O = [{"id": 1, "dossier": D, "hypothese_id": 1, "mois_effet": "2026-01"}]
    E = [ligne(1, "2026-01-05", "HA1", "6132", -300000), ligne(2, "2026-01-05", "HA1", "401", 300000, "C", "L1"),
         ligne(1, "2026-04-05", "HA2", "6132", -310000), ligne(2, "2026-04-05", "HA2", "401", 310000, "C", "L2")]
    L = modele(H, P, O, E, dernier="2026-06", parametres={"seuil_pct": "1", "seuil_montant": 5000})
    a = L.analyser(D, [f"2026-{m:02d}" for m in range(1, 7)])
    l2 = [x for x in a["alertes"] if x["code"] == "L2"]
    assert [(x["debut"], x["fin"], x["ecart"]) for x in l2] == [("2026-04", "2026-06", 10000)]  # 1er trimestre : égal
    L = modele(H, P, O, E, dernier="2026-06", parametres={"seuil_pct": "5", "seuil_montant": 5000})
    assert not [x for x in L.analyser(D, [f"2026-{m:02d}" for m in range(1, 7)])["alertes"] if x["code"] == "L2"]


def test_amorce_sql_identique_a_la_reference():
    texte = (RACINE / "scripts" / "donnees_test.sql").read_text(encoding="utf-8")
    assert c.sql_demo() in texte, "scripts/donnees_test.sql : reprendre zenitude.loyers.calcul.sql_demo()"
