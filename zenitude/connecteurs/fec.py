"""Lecture d'un fichier des écritures comptables (FEC), lot 44 (décision 0035).

Le FEC est le format normalisé (article A.47 A-1 du livre des procédures fiscales) que tout logiciel comptable
sait exporter, Pennylane compris. Il sert à reprendre l'historique d'une société AVANT son arrivée dans Pennylane
(exercices antérieurs). Le module est un connecteur : il traduit le fichier en lignes au format de
`ecritures.csv`, il ne calcule rien.

Règles :
- 18 colonnes officielles, en-têtes lus par leur nom (ordre libre, casse ignorée) ; séparateur tabulation,
  barre verticale ou point-virgule ; encodage UTF-8 (BOM accepté) ou Windows-1252 ;
- montants en Decimal, virgule décimale, espaces de milliers acceptés ; variante « Montant + Sens » acceptée ;
- une ligne illisible n'est jamais devinée : elle est rejetée avec son numéro et son motif ;
- à-nouveaux (journal AN, RAN, ANO ou libellé de journal « à nouveaux ») : journal normalisé « AN », comme la
  démonstration et le module de trésorerie ;
- le rapport ne contient aucun montant (invariant 8), sauf `totaux`, réservé à l'affichage dans la page.
"""
import re
import unicodedata
from datetime import date
from decimal import Decimal, InvalidOperation

COLONNES = ["JournalCode", "JournalLib", "EcritureNum", "EcritureDate", "CompteNum", "CompteLib", "CompAuxNum",
            "CompAuxLib", "PieceRef", "PieceDate", "EcritureLib", "Debit", "Credit", "EcritureLet", "DateLet",
            "ValidDate", "Montantdevise", "Idevise"]
OBLIGATOIRES = ["JournalCode", "EcritureNum", "EcritureDate", "CompteNum"]
JOURNAUX_AN = ("AN", "RAN", "ANO", "ANX", "NOUV")
MAX_ERREURS = 20


class ErreurFec(Exception):
    pass


def _ident(texte):
    """Identifiant conforme à l'invariant 11 ([A-Z0-9_-])."""
    return re.sub(r"[^A-Z0-9_-]", "_", str(texte or "").strip().upper())


def _sans_accent(t):
    return "".join(c for c in unicodedata.normalize("NFD", str(t)) if unicodedata.category(c) != "Mn")


def decoder(octets):
    """Texte du fichier : UTF-8 (avec ou sans BOM), sinon Windows-1252."""
    if octets.startswith(b"\xef\xbb\xbf"):
        octets = octets[3:]
    try:
        return octets.decode("utf-8")
    except UnicodeDecodeError:
        return octets.decode("cp1252", errors="replace")


def _separateur(entete):
    for s in ("\t", "|", ";"):
        if s in entete:
            return s
    raise ErreurFec("séparateur introuvable : tabulation, barre verticale ou point-virgule attendu")


def lire_date(v):
    t = str(v or "").strip()
    try:
        if re.fullmatch(r"\d{8}", t):
            return date(int(t[:4]), int(t[4:6]), int(t[6:8]))
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", t[:10]):
            return date.fromisoformat(t[:10])
        m = re.fullmatch(r"(\d{2})/(\d{2})/(\d{4})", t)
        if m:
            return date(int(m.group(3)), int(m.group(2)), int(m.group(1)))
    except ValueError:
        return None
    return None


def lire_montant(v):
    """Decimal, ou None si illisible. Vide = 0 (colonne Débit ou Crédit non remplie)."""
    t = str(v or "").strip().replace(" ", "").replace(" ", "").replace(" ", "")
    if t in ("", "-"):
        return Decimal("0")
    if "," in t:
        t = t.replace(".", "").replace(",", ".")
    try:
        return Decimal(t)
    except InvalidOperation:
        return None


def _texte_montant(x):
    return "" if x == 0 else f"{x.quantize(Decimal('0.01'))}"


def est_a_nouveau(code, libelle):
    c = _ident(code)
    lib = _sans_accent(str(libelle or "")).upper().replace("-", " ")
    return c in JOURNAUX_AN or "NOUVEAU" in lib


def proposer_exercice(nom_fichier, premiere, derniere, debut_an=None):
    """Dates d'exercice proposées : fin lue dans le nom normalisé (SIRENFECAAAAMMJJ), sinon fin du mois de la
    dernière écriture ; début = date des à-nouveaux, sinon premier jour du mois de la première écriture.
    À confirmer par l'administrateur (jamais imposées)."""
    fin = None
    m = re.search(r"FEC(\d{8})", str(nom_fichier or "").upper())
    if m:
        fin = lire_date(m.group(1))
    if fin is None and derniere:
        import calendar
        fin = date(derniere.year, derniere.month, calendar.monthrange(derniere.year, derniere.month)[1])
    debut = debut_an or (date(premiere.year, premiere.month, 1) if premiere else None)
    return debut, fin


def lire(octets, nom_fichier=""):
    """Lit un FEC. Renvoie (lignes, rapport).

    lignes : dicts {date, journal, journal_lib, piece, compte, compte_lib, libelle, debit, credit, tiers,
    lettrage, an} (montants en Decimal). rapport : nombres et contrôles, plus `totaux` (affichage seulement).
    """
    texte = decoder(octets) if isinstance(octets, (bytes, bytearray)) else str(octets)
    lignes_txt = [l for l in texte.replace("\r\n", "\n").replace("\r", "\n").split("\n")]
    while lignes_txt and not lignes_txt[-1].strip():
        lignes_txt.pop()
    if not lignes_txt:
        raise ErreurFec("fichier vide")
    sep = _separateur(lignes_txt[0])
    entetes = [h.strip().strip('"') for h in lignes_txt[0].split(sep)]
    index = {h.lower(): i for i, h in enumerate(entetes)}
    manquantes = [c for c in OBLIGATOIRES if c.lower() not in index]
    sens = "debit" in index and "credit" in index
    variante = "montant" in index and "sens" in index
    if not sens and not variante:
        manquantes.append("Debit et Credit (ou Montant et Sens)")
    if manquantes:
        raise ErreurFec("colonnes absentes : " + ", ".join(manquantes))

    def col(cells, nom):
        i = index.get(nom.lower())
        return cells[i].strip().strip('"') if i is not None and i < len(cells) else ""

    lignes, erreurs, rejetees = [], [], 0
    soldes = {}
    debit_t, credit_t = Decimal("0"), Decimal("0")
    for n, brut in enumerate(lignes_txt[1:], start=2):
        if not brut.strip():
            continue
        cells = brut.split(sep)
        motif = None
        jour = lire_date(col(cells, "EcritureDate"))
        compte = re.sub(r"\s", "", col(cells, "CompteNum")).upper()
        if jour is None:
            motif = "date d'écriture illisible"
        elif not compte:
            motif = "numéro de compte absent"
        if sens:
            d, c = lire_montant(col(cells, "Debit")), lire_montant(col(cells, "Credit"))
        else:
            m, s = lire_montant(col(cells, "Montant")), col(cells, "Sens").upper()
            d = c = None
            if m is not None and s in ("D", "+1", "1"):
                d, c = m, Decimal("0")
            elif m is not None and s in ("C", "-1"):
                d, c = Decimal("0"), m
        if motif is None and (d is None or c is None):
            motif = "montant illisible"
        if motif:
            rejetees += 1
            if len(erreurs) < MAX_ERREURS:
                erreurs.append({"ligne": n, "motif": motif})
            continue
        code, jlib = col(cells, "JournalCode"), col(cells, "JournalLib")
        an = est_a_nouveau(code, jlib)
        num = col(cells, "EcritureNum") or col(cells, "PieceRef")
        cle = (_ident(code), num)
        soldes[cle] = soldes.get(cle, Decimal("0")) + d - c
        debit_t += d
        credit_t += c
        lignes.append({"date": jour, "journal": "AN" if an else _ident(code), "journal_lib": jlib,
                       "piece": _ident(num) or f"FEC{n}", "compte": compte, "compte_lib": col(cells, "CompteLib"),
                       "libelle": (col(cells, "EcritureLib") or jlib).replace(";", ","),
                       "debit": d, "credit": c, "tiers": _ident(col(cells, "CompAuxNum")),
                       "lettrage": _ident(col(cells, "EcritureLet")), "an": an})
    if not lignes:
        raise ErreurFec("aucune ligne lisible" + (f" ({rejetees} rejetée(s))" if rejetees else ""))
    dates = [l["date"] for l in lignes]
    premiere, derniere = min(dates), max(dates)
    an_dates = [l["date"] for l in lignes if l["an"]]
    debut, fin = proposer_exercice(nom_fichier, premiere, derniere, min(an_dates) if an_dates else None)
    desequilibrees = sorted(k[1] for k, v in soldes.items() if v != 0)
    rapport = {
        "lignes": len(lignes), "lignes_rejetees": rejetees, "erreurs": erreurs,
        "ecritures": len(soldes), "ecritures_desequilibrees": len(desequilibrees),
        "exemples_desequilibrees": desequilibrees[:5],
        "equilibre": debit_t == credit_t,
        "premiere_date": premiere.isoformat(), "derniere_date": derniere.isoformat(),
        "comptes": len({l["compte"] for l in lignes}),
        "lignes_a_nouveaux": len(an_dates),
        "exercice_propose": [debut.isoformat() if debut else None, fin.isoformat() if fin else None],
        "totaux": {"debit": f"{debit_t.quantize(Decimal('0.01'))}", "credit": f"{credit_t.quantize(Decimal('0.01'))}"},
    }
    return lignes, rapport


def vers_ecritures(lignes, dossier, debut, fin):
    """Lignes au format de ecritures.csv pour l'exercice [debut, fin]. Renvoie (lignes, nombre hors exercice).
    Lettrage préfixé « F » : jamais confondu avec un groupe de lettrage Pennylane (« L... »)."""
    exo = f"{debut.isoformat()}/{fin.isoformat()}"
    out, hors = [], 0
    for l in lignes:
        if not (debut <= l["date"] <= fin):
            hors += 1
            continue
        compte = l["compte"]
        tiers = l["tiers"] or (_ident(compte) if compte.startswith(("40", "41")) else "")
        out.append({"dossier": dossier, "exercice": exo, "date": l["date"].isoformat(), "journal": l["journal"],
                    "piece": l["piece"], "compte": compte, "libelle": l["libelle"],
                    "debit": _texte_montant(l["debit"]), "credit": _texte_montant(l["credit"]),
                    "tiers": tiers, "lettrage": ("F" + l["lettrage"]) if l["lettrage"] else "", "echeance": ""})
    return out, hors
