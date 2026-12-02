"""Lots des résidences (lot 43, décision 0035, règles docs/lots.md).

Une *situation* décrit tout le parc de lots d'une résidence à partir d'un mois (mois d'effet), jusqu'à la
situation suivante. Chaque ligne : typologie, statut (en gestion, fermé, hors gestion), motif (fermé ou hors
gestion seulement) et nombre de lots. Total = en gestion + fermés + hors gestion.

La page refait exactement ce calcul (lotsSerie, lotsControler) ; tests/test_lot43_page.py compare les deux.
Invariant 1 : avant la première situation, la résidence est « non renseignée » (None), jamais 0 lot.
"""
import calendar

STATUTS = ("gestion", "ferme", "hors_gestion")
LIBELLES_STATUTS = {"gestion": "En gestion", "ferme": "Fermé", "hors_gestion": "Hors gestion"}
MAX_NOMBRE = 100000
MAX_LIGNES = 200

TYPOLOGIES_DEPART = [("CHAMBRE", "Chambre", 1), ("STUDIO", "Studio", 2), ("T1", "T1", 3), ("T2", "T2", 4),
                     ("T3", "T3", 5), ("T4P", "T4 et plus", 6)]
MOTIFS_DEPART = [("TRAVAUX", "Travaux", ["ferme", "hors_gestion"], 1), ("FIN_BAIL", "Fin de bail", ["ferme", "hors_gestion"], 2)]


def _mois_valide(m):
    return isinstance(m, str) and len(m) == 7 and m[4] == "-" and m[:4].isdigit() and m[5:].isdigit() and 1 <= int(m[5:]) <= 12


def controler(situation, typologies, motifs):
    """Erreurs d'une situation (liste de textes, vide si valide). typologies : codes actifs ;
    motifs : {code: [statuts autorisés]} des motifs actifs."""
    err = []
    if not _mois_valide(situation.get("mois_effet")):
        err.append("Mois d’effet invalide (AAAA-MM).")
    lignes = situation.get("lignes")
    if not isinstance(lignes, list):
        return err + ["Lignes absentes."]
    if len(lignes) > MAX_LIGNES:
        err.append(f"Au plus {MAX_LIGNES} lignes.")
    vus = set()
    for i, l in enumerate(lignes, 1):
        t, s, m, n = l.get("typologie"), l.get("statut"), l.get("motif") or None, l.get("nombre")
        if t not in typologies:
            err.append(f"Ligne {i} : typologie inconnue ou inactive ({t}).")
        if s not in STATUTS:
            err.append(f"Ligne {i} : statut inconnu ({s}).")
        if m is not None:
            if s == "gestion":
                err.append(f"Ligne {i} : pas de motif pour des lots en gestion.")
            elif m not in motifs or s not in motifs[m]:
                err.append(f"Ligne {i} : motif inconnu ou non prévu pour ce statut ({m}).")
        if not isinstance(n, int) or isinstance(n, bool) or not 1 <= n <= MAX_NOMBRE:
            err.append(f"Ligne {i} : nombre de lots entier entre 1 et {MAX_NOMBRE}.")
        cle = (t, s, m)
        if cle in vus:
            err.append(f"Ligne {i} : même typologie, statut et motif qu’une ligne précédente.")
        vus.add(cle)
    return err


def situation_du_mois(situations, mois):
    """Situation en vigueur pour un mois (la plus récente dont le mois d'effet est <= mois), ou None."""
    retenue = None
    for s in sorted(situations, key=lambda x: x["mois_effet"]):
        if s["mois_effet"] <= mois:
            retenue = s
    return retenue


def etat_mois(situations, mois):
    """Nombre de lots du mois : total, par statut, par typologie et statut, par motif. None si non renseigné."""
    s = situation_du_mois(situations, mois)
    if s is None:
        return None
    r = {"mois_effet": s["mois_effet"], "total": 0, "gestion": 0, "ferme": 0, "hors_gestion": 0, "typologies": {}, "motifs": {}}
    for l in s["lignes"]:
        n, st = l["nombre"], l["statut"]
        r["total"] += n
        r[st] += n
        t = r["typologies"].setdefault(l["typologie"], {"gestion": 0, "ferme": 0, "hors_gestion": 0})
        t[st] += n
        if l.get("motif"):
            k = st + "|" + l["motif"]
            r["motifs"][k] = r["motifs"].get(k, 0) + n
    return r


def serie(situations, mois):
    """{mois: etat_mois} pour une liste de mois."""
    return {m: etat_mois(situations, m) for m in mois}


def jours(mois):
    return calendar.monthrange(int(mois[:4]), int(mois[5:]))[1]


def capacite(etat, mois):
    """Lots en gestion x jours du mois (lots-nuits disponibles théoriques), None si non renseigné."""
    return None if etat is None else etat["gestion"] * jours(mois)


def cumuler(series):
    """Somme de plusieurs résidences, mois par mois. Un mois où une résidence n'est pas renseignée reste
    calculé sur les autres et compte la résidence dans « non_renseignees » (jamais 0 lot)."""
    out = {}
    for s in series:
        for m, e in s.items():
            o = out.setdefault(m, {"total": 0, "gestion": 0, "ferme": 0, "hors_gestion": 0, "renseignees": 0, "non_renseignees": 0})
            if e is None:
                o["non_renseignees"] += 1
                continue
            o["renseignees"] += 1
            for k in ("total", "gestion", "ferme", "hors_gestion"):
                o[k] += e[k]
    return out


def donnees_demo():
    """Situations fictives des huit résidences de démonstration : capacité = LN_DISPONIBLES / jours du jeu de
    démonstration ; une fermeture pour travaux et un lot sorti en fin de bail pour illustrer."""
    def sit(dossier, mois, lignes, commentaire=""):
        return {"dossier": dossier, "mois_effet": mois, "commentaire": commentaire,
                "lignes": [{"typologie": t, "statut": s, "motif": m, "nombre": n} for t, s, m, n in lignes]}
    return [
        sit("DEMO-2001", "2025-10", [("STUDIO", "gestion", None, 48), ("T1", "gestion", None, 24)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2002", "2025-10", [("CHAMBRE", "gestion", None, 58)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2003", "2025-10", [("T1", "gestion", None, 40), ("T2", "gestion", None, 24), ("T2", "hors_gestion", "FIN_BAIL", 2)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2004", "2025-10", [("T1", "gestion", None, 50), ("T2", "gestion", None, 30)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2004", "2026-03", [("T1", "gestion", None, 44), ("T1", "ferme", "TRAVAUX", 6), ("T2", "gestion", None, 30)], "Rénovation de 6 T1 (fictif)"),
        sit("DEMO-2004", "2026-07", [("T1", "gestion", None, 50), ("T2", "gestion", None, 30)], "Fin des travaux (fictif)"),
        sit("DEMO-2005", "2025-10", [("T1", "gestion", None, 35), ("T2", "gestion", None, 20)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2006", "2025-10", [("STUDIO", "gestion", None, 140)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2007", "2025-10", [("STUDIO", "gestion", None, 110)], "Situation d’ouverture (fictif)"),
        sit("DEMO-2008", "2025-10", [("T1", "gestion", None, 46), ("CHAMBRE", "gestion", None, 20)], "Situation d’ouverture (fictif)"),
    ]
