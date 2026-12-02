"""FEC fictifs pour les tests du lot 44 (données synthétiques, marquées « fictif »)."""
import calendar
import random
from datetime import date

ENTETE = ["JournalCode", "JournalLib", "EcritureNum", "EcritureDate", "CompteNum", "CompteLib", "CompAuxNum",
          "CompAuxLib", "PieceRef", "PieceDate", "EcritureLib", "Debit", "Credit", "EcritureLet", "DateLet",
          "ValidDate", "Montantdevise", "Idevise"]


def _montant(c):
    """Centimes -> texte FEC (virgule décimale, vide si nul)."""
    return "" if not c else f"{c // 100},{c % 100:02d}"


def mois(debut, fin):
    d = date(debut.year, debut.month, 1)
    while d <= fin:
        yield d
        d = date(d.year + (d.month == 12), d.month % 12 + 1, 1)


def lignes_fec(debut, fin, graine=1, a_nouveaux=True, desequilibre=0):
    """Écritures équilibrées d'un exercice : à-nouveaux, ventes, charges, banque. Montants en centimes."""
    rng = random.Random(graine)
    out, n = [], 0

    def ecriture(j, jlib, jour, lignes, lib):
        nonlocal n
        n += 1
        num = f"{j}{n:05d}"
        for compte, aux, d, c, let in lignes:
            out.append([j, jlib, num, jour.strftime("%Y%m%d"), compte, f"Compte {compte}", aux, "Tiers fictif" if aux else "",
                        num, jour.strftime("%Y%m%d"), lib, _montant(d), _montant(c), let, "", jour.strftime("%Y%m%d"), "", ""])
    if a_nouveaux:
        ecriture("AN", "A-nouveaux", debut, [("512000", "", 500000, 0, ""), ("101000", "", 0, 500000, "")], "Ouverture (fictif)")
    for m in mois(debut, fin):
        jour = date(m.year, m.month, min(28, calendar.monthrange(m.year, m.month)[1]))
        ca = rng.randint(800000, 1200000)
        ecriture("VT", "Ventes", jour, [("411000", "CLI001", ca, 0, "AA"), ("706100", "", 0, ca, "")], "Hébergement (fictif)")
        ecriture("BQ", "Banque", jour, [("512000", "", ca, 0, ""), ("411000", "CLI001", 0, ca, "AA")], "Encaissement (fictif)")
        for compte, part in (("641100", 30), ("606100", 5), ("613200", 17)):
            ch = ca * part // 100
            ecriture("HA", "Achats", jour, [(compte, "", ch, 0, ""), ("401000", "FOU001", 0, ch, "")], f"Charge {compte} (fictif)")
    if desequilibre:
        out[-1][11] = _montant(int(out[-1][11].replace(",", "")) + desequilibre) if out[-1][11] else out[-1][11]
        out[-1][12] = _montant(int(out[-1][12].replace(",", "")) + desequilibre) if out[-1][12] else out[-1][12]
    return out


def texte_fec(debut, fin, sep="\t", **kw):
    return "\n".join(sep.join(l) for l in [ENTETE] + lignes_fec(debut, fin, **kw)) + "\n"


def octets_fec(debut, fin, encodage="utf-8-sig", **kw):
    return texte_fec(debut, fin, **kw).encode(encodage)
