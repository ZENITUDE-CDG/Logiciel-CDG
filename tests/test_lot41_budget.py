"""Lot 41 - référence Python des calculs du module Budget (zenitude/budget/calcul.py)."""
from zenitude.budget import calcul as c


def test_arrondis_et_repartition():
    assert c.mul_div(5, 1, 2) == 3 and c.mul_div(-5, 1, 2) == -3 and c.mul_div(7, 3, -2) == -11
    assert c.taux_bp("2,5") == 250 and c.taux_bp("-1.005") == -101 and c.taux_bp(3) == 300
    r = c.repartir(100001, [1, 2, 3, 0])
    assert sum(r) == 100001 and r[3] == 0
    assert c.repartir(1000, [0, 0, 0]) == [333, 334, 333]
    assert c.mois_suivants("2026-11", 3) == ["2026-11", "2026-12", "2027-01"]


def test_base_n1_complete_par_le_reel_n():
    compta = {"2025-10": {"706": 1000, "512": 5}, "2024-11": {"706": 700, "6152": 30}}
    b = c.base_n1(compta, {"2025-10", "2024-11"}, ["2026-10", "2026-11", "2026-12"])
    assert b["source"] == ["2025-10", "2024-11", None]  # M-12, sinon M-24, sinon rien
    assert b["comptes"] == {"6152": [0, 30, 0], "706": [1000, 700, 0]}  # classes 6 et 7 seulement


def test_hypotheses_niveau_le_plus_fin():
    H = [{"id": 1, "niveau": "groupe", "cible": "", "code": "INFL_CHARGES", "valeur": "2", "mois_effet": "2026-10", "statut": "validee"},
         {"id": 2, "niveau": "region", "cible": "REG-SUD", "code": "INFL_CHARGES", "valeur": "3", "mois_effet": "2027-01", "statut": "validee"},
         {"id": 3, "niveau": "societe", "cible": "D1", "code": "INFL_CHARGES", "valeur": "9", "mois_effet": "2026-10", "statut": "proposee"}]
    t = c.taux_mensuels(H, ["INFL_ENERGIE", "INFL_CHARGES"], "D1", ["REG-SUD"], ["2026-12", "2027-01"])
    assert t == [200, 300]  # la proposition n'entre pas ; la région l'emporte dès son effet


def test_modes_de_calcul():
    assert c.reconduction([1000, 2000], [250, 0]) == [1025, 2000]
    assert c.reconduction([1000, 2000], [0, 0], "lineaire") == [1500, 1500]
    assert c.ca_driver([100, 100], [8000, 5000], [5000, 6000]) == [400000, 300000]
    assert c.vendues([101], [3333]) == [34]
    assert c.cv_driver(1000, 0, [1], [0]) is None
    assert c.cv_driver(12000, 120, [10, 20], [0, 1000]) == [1000, 2200]
    ms = c.masse_salariale([{"etp_centi": 150, "salaire": 200000, "mois_debut": "2026-11", "taux_charges_bp": 4000}], ["2026-10", "2026-11"], [0, 200], 3000)
    assert ms == {"6411": [0, 306000], "645": [0, 122400]}


def test_controles():
    assert c.ecart_significatif(11000, 10000, 500, "5") and not c.ecart_significatif(10400, 10000, 500, "5")
    assert c.coherence(130, 100, 105, 100, 10)["alerte"]
    assert c.hors_historique(0.95, [0.6, 0.8], 5) and not c.hors_historique(0.82, [0.6, 0.8], 5)
    assert c.loin_de_la_mediane(0.6, [0.3, 0.35, 0.4], 30)["alerte"] and c.loin_de_la_mediane(0.6, [0.3], 30) is None
    assert c.blocs_manquants([{"code": "CA", "obligatoire": True, "ordre": 2}, {"code": "ACTIVITE", "obligatoire": True, "ordre": 1}], {"CA"}) == ["ACTIVITE"]
