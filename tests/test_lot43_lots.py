"""Lot 43 : calcul de référence des lots (zenitude/lots/calcul.py)."""
from zenitude.lots import calcul as c

TYP = ["T1", "T2", "STUDIO"]
MOT = {"TRAVAUX": ["ferme", "hors_gestion"], "FIN_BAIL": ["hors_gestion"]}


def sit(mois, *lignes):
    return {"dossier": "D1", "mois_effet": mois, "lignes": [{"typologie": t, "statut": s, "motif": m, "nombre": n} for t, s, m, n in lignes]}


def test_serie_mensuelle_et_non_renseigne():
    S = [sit("2026-01", ("T1", "gestion", None, 10), ("T2", "gestion", None, 5)),
         sit("2026-03", ("T1", "gestion", None, 8), ("T1", "ferme", "TRAVAUX", 2), ("T2", "gestion", None, 5), ("T2", "hors_gestion", "FIN_BAIL", 1))]
    r = c.serie(S, ["2025-12", "2026-01", "2026-02", "2026-03", "2026-04"])
    assert r["2025-12"] is None  # jamais 0 lot avant la première situation
    assert (r["2026-02"]["total"], r["2026-02"]["gestion"]) == (15, 15)
    e = r["2026-04"]
    assert (e["total"], e["gestion"], e["ferme"], e["hors_gestion"]) == (16, 13, 2, 1)
    assert e["typologies"]["T1"] == {"gestion": 8, "ferme": 2, "hors_gestion": 0}
    assert e["motifs"] == {"ferme|TRAVAUX": 2, "hors_gestion|FIN_BAIL": 1} and e["mois_effet"] == "2026-03"
    assert c.capacite(e, "2026-04") == 13 * 30 and c.capacite(None, "2026-04") is None


def test_controles():
    ok = sit("2026-01", ("T1", "gestion", None, 10), ("T1", "ferme", "TRAVAUX", 2))
    assert c.controler(ok, TYP, MOT) == []
    assert any("motif" in e for e in c.controler(sit("2026-01", ("T1", "gestion", "TRAVAUX", 1)), TYP, MOT))
    assert any("motif" in e for e in c.controler(sit("2026-01", ("T1", "ferme", "FIN_BAIL", 1)), TYP, MOT))  # non prévu pour « fermé »
    assert any("typologie" in e for e in c.controler(sit("2026-01", ("T9", "gestion", None, 1)), TYP, MOT))
    assert any("nombre" in e for e in c.controler(sit("2026-01", ("T1", "gestion", None, 0)), TYP, MOT))
    assert any("nombre" in e for e in c.controler(sit("2026-01", ("T1", "gestion", None, 1.5)), TYP, MOT))
    assert any("double" in e or "même" in e for e in c.controler(sit("2026-01", ("T1", "gestion", None, 1), ("T1", "gestion", None, 2)), TYP, MOT))
    assert any("Mois" in e for e in c.controler(sit("2026-13", ("T1", "gestion", None, 1)), TYP, MOT))


def test_cumul_de_residences():
    a = c.serie([sit("2026-01", ("T1", "gestion", None, 10))], ["2025-12", "2026-01"])
    b = c.serie([sit("2025-12", ("T1", "gestion", None, 4), ("T1", "ferme", "TRAVAUX", 1))], ["2025-12", "2026-01"])
    t = c.cumuler([a, b])
    assert t["2025-12"] == {"total": 5, "gestion": 4, "ferme": 1, "hors_gestion": 0, "renseignees": 1, "non_renseignees": 1}
    assert t["2026-01"]["total"] == 15 and t["2026-01"]["renseignees"] == 2


def test_demonstration_coherente_avec_la_capacite_des_kpi():
    import csv
    import pathlib
    dispo = {}
    with open(pathlib.Path(__file__).parent.parent / "interface" / "demo" / "mesures.csv", encoding="utf-8") as f:
        for r in csv.DictReader(f, delimiter=";"):
            if r["mesure"] == "LN_DISPONIBLES":
                dispo[(r["dossier"], r["mois"])] = float(r["valeur"])
    demo = c.donnees_demo()
    typ = [t[0] for t in c.TYPOLOGIES_DEPART]
    mot = {m[0]: m[2] for m in c.MOTIFS_DEPART}
    assert all(c.controler(s, typ, mot) == [] for s in demo)
    for (d, m), v in dispo.items():
        e = c.etat_mois([s for s in demo if s["dossier"] == d], m)
        # La capacité des KPI de démonstration est constante : seuls les mois de travaux de DEMO-2004 s'en écartent.
        if d == "DEMO-2004" and "2026-03" <= m < "2026-07":
            assert c.capacite(e, m) < v
        else:
            assert c.capacite(e, m) == v, (d, m)
