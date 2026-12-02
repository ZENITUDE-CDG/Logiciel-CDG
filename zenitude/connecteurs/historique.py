"""Exercices, historique et dernier mois arrêté par société (lot 44, décision 0036).

Trois fonctions pures, appelées avant le moteur (interface/source_pennylane.py) et par le générateur du site :

- fusionner : ajoute l'historique repris par FEC aux écritures de la source principale (Pennylane ou
  démonstration). La source principale est prioritaire : une ligne FEC datée dans un exercice qui a déjà des
  écritures de la source principale est écartée (comptée). Les à-nouveaux d'un exercice dont l'exercice
  précédent, contigu, est chargé sont écartés : sinon les soldes de bilan seraient comptés deux fois
  (mouvements de l'exercice précédent + à-nouveaux qui les reprennent).
- rangs : rang de chaque exercice connu (N-3, N-2, N-1, N, N+1...) autour de l'exercice de référence ; un
  exercice suivant absent est ajouté en projection (douze mois après la fin de N), marqué comme tel : il sert
  seulement à prolonger la frise (lissages sur l'exercice suivant), jamais à calculer un résultat.
- dernier_mois_auto : dernier mois arrêté d'une société sans clôture saisie : le dernier mois complet (avant le
  mois en cours) qui a des écritures. Les mois suivants restent visibles, en projection.
"""
import calendar
from datetime import date, timedelta

ORIGINES = ("pennylane", "fec", "demonstration", "projection")


def _d(x):
    return x if isinstance(x, date) else date.fromisoformat(str(x)[:10])


def _mois(x):
    return str(x)[:7]


def _contient(e, jour):
    return _d(e["debut"]) <= jour <= _d(e["fin"])


def ajouter_mois(m, n):
    a, k = int(m[:4]), int(m[5:7]) - 1 + n
    a += k // 12
    return f"{a:04d}-{k % 12 + 1:02d}"


def fusionner(principales, exercices, historiques):
    """principales : lignes ecritures.csv (dicts) ; exercices : {dossier: [ {debut, fin, cloture, origine} ]} ;
    historiques : [{dossier, debut, fin, lignes, ref}] (lignes déjà au format ecritures.csv).

    Renvoie (lignes, exercices complétés, rapport {dossier: {...}}). Ne modifie pas les arguments.
    """
    exos = {d: [dict(e) for e in l] for d, l in exercices.items()}
    rapport = {}
    par_dossier = {}
    for l in principales:
        par_dossier.setdefault(l["dossier"], []).append(l)
    sortie = []
    dossiers = sorted(set(par_dossier) | {h["dossier"] for h in historiques})
    for d in dossiers:
        lignes = list(par_dossier.get(d, []))
        liste = exos.setdefault(d, [])
        r = rapport.setdefault(d, {"fec_reprises": 0, "fec_ecartees": 0, "an_ecartees": 0, "fec": []})
        # Périodes déjà couvertes par la source principale : exercices qui contiennent au moins une de ses lignes
        jours = sorted({_d(l["date"]) for l in lignes})
        couverts = [e for e in liste if any(_contient(e, j) for j in jours)]
        for h in sorted((h for h in historiques if h["dossier"] == d), key=lambda x: str(x["debut"])):
            deb, fin = _d(h["debut"]), _d(h["fin"])
            gardees = [l for l in h["lignes"] if not any(_contient(e, _d(l["date"])) for e in couverts)]
            r["fec_ecartees"] += len(h["lignes"]) - len(gardees)
            r["fec_reprises"] += len(gardees)
            r["fec"].append({"ref": h.get("ref"), "debut": deb.isoformat(), "fin": fin.isoformat(),
                             "reprises": len(gardees), "ecartees": len(h["lignes"]) - len(gardees)})
            lignes += gardees
            meme = next((e for e in liste if _d(e["debut"]) == deb and _d(e["fin"]) == fin), None)
            if meme is not None and meme not in couverts and gardees:
                # Exercice déjà déclaré (Pennylane, démonstration) mais sans écriture : ses données viennent du FEC
                meme.update(origine="fec", cloture=True)
            if meme is None:
                if any(_d(e["debut"]) <= fin and deb <= _d(e["fin"]) for e in liste):
                    # Chevauchement avec un exercice déjà connu (Pennylane) : celui de Pennylane fait foi
                    r.setdefault("exercices_chevauchants", []).append(f"{deb.isoformat()}/{fin.isoformat()}")
                else:
                    liste.append({"debut": deb.isoformat(), "fin": fin.isoformat(), "cloture": True, "origine": "fec"})
        liste.sort(key=lambda e: str(e["debut"]))
        # À-nouveaux d'un exercice dont le précédent, contigu, a des écritures chargées : écartés
        avec = [e for e in liste if any(_contient(e, _d(l["date"])) for l in lignes)]
        a_ecarter = []
        for i, e in enumerate(avec):
            prec = next((p for p in avec if _d(p["fin"]) + timedelta(days=1) == _d(e["debut"])), None)
            if prec is not None:
                a_ecarter.append(e)
        if a_ecarter:
            avant = len(lignes)
            lignes = [l for l in lignes if not (l["journal"] == "AN" and any(_contient(e, _d(l["date"])) for e in a_ecarter))]
            r["an_ecartees"] = avant - len(lignes)
        sortie += lignes
    return sortie, exos, rapport


def _apres(e, mois):
    """Exercice qui suit e, de `mois` mois (fin de mois)."""
    deb = _d(e["fin"]) + timedelta(days=1)
    fm = ajouter_mois(deb.isoformat()[:7], mois - 1)
    fin = date(int(fm[:4]), int(fm[5:]), calendar.monthrange(int(fm[:4]), int(fm[5:]))[1])
    return {"debut": deb.isoformat(), "fin": fin.isoformat(), "cloture": False, "origine": "projection"}


def rangs(liste, reference):
    """Exercices classés autour de l'exercice de référence (dates [debut, fin] de l'exercice N).

    liste : [{debut, fin, cloture, origine}] ; renvoie la liste triée avec « rang » ; ajoute N+1 en projection
    s'il n'existe pas (douze mois, quelle que soit la durée de N). Sans référence connue : N = le plus récent commencé.
    """
    exos = sorted(({**e, "debut": str(e["debut"])[:10], "fin": str(e["fin"])[:10]} for e in liste), key=lambda e: e["debut"])
    if not exos:
        return []
    ref = None
    if reference:
        ref = next((i for i, e in enumerate(exos) if e["debut"] == str(reference[0])[:10]), None)
        if ref is None:
            ref = next((i for i, e in enumerate(exos) if _contient(e, _d(reference[0]))), None)
    if ref is None:
        ref = len(exos) - 1
    if ref == len(exos) - 1:
        exos.append(_apres(exos[ref], 12))
    for i, e in enumerate(exos):
        k = i - ref
        e["rang"] = "N" if k == 0 else f"N{k:+d}"
    return exos


def dernier_mois_auto(mois_avec_ecritures, aujourdhui):
    """Dernier mois complet (strictement avant le mois du jour) qui a des écritures ; None s'il n'y en a pas."""
    courant = aujourdhui.isoformat()[:7]
    passes = [m for m in mois_avec_ecritures if m < courant]
    return max(passes) if passes else None
