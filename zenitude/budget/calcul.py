"""Lot 41 - module Budget (décision 0033, règles docs/budget.md).

Référence Python des calculs que la page refait dans le navigateur (`interface/gabarit.html`, « Lot 41 :
module Budget », fonctions préfixées `bu`). `tests/test_lot41_page.py` compare les deux sur les mêmes cas.

Conventions
    Montants en centimes entiers, en sens naturel (charge positive, produit positif). Taux en points de base
    (1 pb = 0,01 %). Taux d'occupation en points de base (8 000 = 80 %). Prix moyen en centimes. ETP en centièmes.
    Arrondi : demi-centime loin de zéro, une seule fois par montant (mul_div).

Base de pré-remplissage
    Pour chaque mois budgété M, le réel retraité (vue ajustée : ajustements et lissages compris) du même mois un an
    plus tôt (M-12) s'il est importé, sinon deux ans plus tôt (M-24) : « réel N-1 complété du réel N ».

Hypothèses
    Trois niveaux : société, région ou groupe de résidences, groupe. Le niveau le plus fin l'emporte ; dans un
    niveau, l'hypothèse en vigueur au mois (mois d'effet le plus récent <= M). Statuts retenus : travail et
    validée (une hypothèse proposée n'entre pas dans le calcul tant que le contrôle de gestion ne l'a pas validée).
    Plusieurs groupes au même niveau : le plus petit groupe (le plus précis) l'emporte.
"""
from __future__ import annotations

STATUTS_RETENUS = ("travail", "validee")


def mul_div(a: int, b: int, c: int) -> int:
    """a × b ÷ c arrondi à l'entier, demi loin de zéro (entiers exacts)."""
    if c == 0:
        raise ZeroDivisionError("division par zéro")
    n = a * b
    if c < 0:
        n, c = -n, -c
    s = -1 if n < 0 else 1
    q, r = divmod(abs(n), c)
    if 2 * r >= c:
        q += 1
    return s * q


def mois_idx(m: str) -> int:
    return int(m[:4]) * 12 + int(m[5:7]) - 1


def mois_de(i: int) -> str:
    a, mo = divmod(i, 12)
    return f"{a:04d}-{mo + 1:02d}"


def mois_suivants(debut: str, n: int) -> list[str]:
    i = mois_idx(debut)
    return [mois_de(i + k) for k in range(n)]


def decaler(m: str, n: int) -> str:
    return mois_de(mois_idx(m) + n)


def taux_bp(valeur) -> int:
    """Pourcentage (texte ou nombre, virgule acceptée) en points de base, arrondi demi loin de zéro."""
    from decimal import ROUND_HALF_UP, Decimal
    d = Decimal(str(valeur).replace(",", ".").strip())
    return int((d * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def repartir(total: int, poids: list[int]) -> list[int]:
    """Répartit un total sur des poids entiers positifs (cumul arrondi : la somme redonne le total exact).
    Poids tous nuls : parts égales."""
    n = len(poids)
    if n == 0:
        return []
    p = [max(0, int(x)) for x in poids]
    if sum(p) == 0:
        p = [1] * n
    w, cum, prec, out = sum(p), 0, 0, []
    for x in p:
        cum += x
        v = mul_div(total, cum, w)
        out.append(v - prec)
        prec = v
    return out


# ------------------------------------------------------------------------------------------------ base N-1
def base_n1(compta: dict, couverts: set, mois_budget: list[str]) -> dict:
    """compta : {mois: {compte: centimes naturels}} (classes 6 et 7, vue ajustée).
    Renvoie {"source": [mois source ou None], "comptes": {compte: [centimes par mois budgété]}}."""
    source = []
    for m in mois_budget:
        a, b = decaler(m, -12), decaler(m, -24)
        source.append(a if a in couverts else b if b in couverts else None)
    comptes: dict[str, list[int]] = {}
    for k, s in enumerate(source):
        if s is None:
            continue
        for c, v in (compta.get(s) or {}).items():
            if c[:1] not in ("6", "7"):
                continue
            comptes.setdefault(c, [0] * len(mois_budget))[k] += v
    return {"source": source, "comptes": dict(sorted(comptes.items()))}


# ------------------------------------------------------------------------------------------------ hypothèses
def hypothese(hyps: list[dict], code: str, dossier: str, groupes: list[str], mois: str):
    """Hypothèse en vigueur pour un code, une société et un mois. groupes : groupes de la société, du plus
    précis (moins de résidences) au plus large. Renvoie le dictionnaire de l'hypothèse ou None."""
    def en_vigueur(cands):
        c = [h for h in cands if h["mois_effet"] <= mois]
        if not c:
            return None
        return max(c, key=lambda h: (h["mois_effet"], h.get("id", 0)))
    retenues = [h for h in hyps if h["code"] == code and h.get("statut", "validee") in STATUTS_RETENUS]
    x = en_vigueur([h for h in retenues if h["niveau"] == "societe" and h["cible"] == dossier])
    if x:
        return x
    for g in groupes:
        x = en_vigueur([h for h in retenues if h["niveau"] == "region" and h["cible"] == g])
        if x:
            return x
    return en_vigueur([h for h in retenues if h["niveau"] == "groupe"])


def taux_mensuels(hyps, codes: list[str], dossier: str, groupes: list[str], mois: list[str]) -> list[int]:
    """Taux (points de base) par mois : premier code de la liste qui a une hypothèse en vigueur, sinon 0."""
    out = []
    for m in mois:
        t = 0
        for code in codes:
            h = hypothese(hyps, code, dossier, groupes, m)
            if h is not None:
                t = taux_bp(h["valeur"])
                break
        out.append(t)
    return out


def codes_indexation(ligne: str, ancetres: list[str], produit: bool) -> list[str]:
    """Ordre de recherche du taux d'un compte : INFL_<ligne>, INFL_<ligne parente>…, puis le défaut."""
    pre = "INDEX_" if produit else "INFL_"
    return [pre + x for x in [ligne] + list(ancetres) if x] + (["INDEX_PRODUITS"] if produit else ["INFL_CHARGES"])


# ------------------------------------------------------------------------------------------------ modes de calcul
def reconduction(base: list[int], taux: list[int], saison: str = "n1", poids: list[int] | None = None) -> list[int]:
    """Réel N-1 du même mois × (1 + taux du mois). « lineaire » ou « perso » : total indexé réparti."""
    indexes = [mul_div(b, 10000 + t, 10000) for b, t in zip(base, taux)]
    if saison == "n1":
        return indexes
    if saison == "lineaire":
        return repartir(sum(indexes), [1] * len(base))
    return repartir(sum(indexes), list(poids or []) or [1] * len(base))


def ca_driver(unites: list[int], to_bp: list[int], pm: list[int]) -> list[int]:
    """CA hébergement = unités disponibles × occupation × prix moyen, par mois."""
    return [mul_div(u * t, p, 10000) for u, t, p in zip(unites, to_bp, pm)]


def vendues(unites: list[int], to_bp: list[int]) -> list[int]:
    """Unités vendues = unités disponibles × occupation, arrondies à l'unité."""
    return [mul_div(u, t, 10000) for u, t in zip(unites, to_bp)]


def cv_driver(base_total: int, volume_ref: int, volumes: list[int], taux: list[int]):
    """Charge variable = volume d'activité × coût unitaire N-1 (base ÷ volume N-1), indexé. None sans volume N-1."""
    if not volume_ref:
        return None
    return [mul_div(mul_div(base_total, v, volume_ref), 10000 + t, 10000) for v, t in zip(volumes, taux)]


def volume_prix(volumes: list[int], pu: int) -> list[int]:
    return [v * pu for v in volumes]


def masse_salariale(lignes: list[dict], mois: list[str], revalo: list[int], taux_defaut: int) -> dict:
    """Lignes RH (etp_centi, salaire en centimes par mois et par ETP, mois_debut/mois_fin facultatifs, taux de charges
    en points de base ou None pour l'hypothèse, comptes). Revalorisation (points de base) par mois.
    Renvoie {compte: [centimes par mois]} : salaires puis charges sociales sur les salaires arrondis."""
    out: dict[str, list[int]] = {}
    for x in lignes:
        tc = taux_defaut if x.get("taux_charges_bp") is None else int(x["taux_charges_bp"])
        cs, cc = x.get("compte_salaire") or "6411", x.get("compte_charges") or "645"
        for k, m in enumerate(mois):
            if (x.get("mois_debut") and m < x["mois_debut"]) or (x.get("mois_fin") and m > x["mois_fin"]):
                continue
            sal = mul_div(int(x["etp_centi"]) * int(x["salaire"]), 10000 + revalo[k], 1000000)
            out.setdefault(cs, [0] * len(mois))[k] += sal
            out.setdefault(cc, [0] * len(mois))[k] += mul_div(sal, tc, 10000)
    return out


# ------------------------------------------------------------------------------------------------ contrôles
def ecart_significatif(total: int, reference: int | None, seuil_eur: int, seuil_pct) -> bool:
    if reference is None:
        return False
    return abs(total - reference) > max(seuil_eur, mul_div(abs(reference), taux_bp(seuil_pct), 10000))


def coherence(cv_budget: int, cv_ref: int, vol_budget: int, vol_ref: int, seuil_pts) -> dict | None:
    """Charges variables qui évoluent bien plus vite que l'activité (écart d'évolution en points)."""
    if not cv_ref or not vol_ref:
        return None
    e_cv, e_vol = cv_budget / cv_ref - 1, vol_budget / vol_ref - 1
    return {"cv": e_cv, "volume": e_vol, "alerte": (e_cv - e_vol) * 100 > float(str(seuil_pts).replace(",", "."))}


def hors_historique(valeur: float, historique: list[float], tolerance_pct) -> bool:
    """Valeur hors de [min, max] de l'historique élargi de la tolérance (en % de la valeur bornée)."""
    if not historique:
        return False
    t = float(str(tolerance_pct).replace(",", ".")) / 100
    lo, hi = min(historique), max(historique)
    return valeur < lo - abs(lo) * t or valeur > hi + abs(hi) * t


def mediane(valeurs: list[float]):
    v = sorted(valeurs)
    n = len(v)
    if not n:
        return None
    return v[n // 2] if n % 2 else (v[n // 2 - 1] + v[n // 2]) / 2


def loin_de_la_mediane(valeur: float, autres: list[float], seuil_pct) -> dict | None:
    """Ratio d'une société comparé à la médiane des sociétés comparables (au moins 3 valeurs)."""
    if len(autres) < 3:
        return None
    med = mediane(autres)
    if not med:
        return None
    e = (valeur - med) / abs(med)
    return {"mediane": med, "ecart": e, "alerte": abs(e) * 100 > float(str(seuil_pct).replace(",", "."))}


def blocs_manquants(blocs: list[dict], blocs_presents: set) -> list[str]:
    """Blocs obligatoires sans aucune donnée (même règle que la fonction budget_blocs_manquants de la base)."""
    return [b["code"] for b in sorted(blocs, key=lambda b: (b.get("ordre", 0), b["code"])) if b.get("obligatoire") and b["code"] not in blocs_presents]
