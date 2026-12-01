"""Lot 39 - Suivi des loyers versés aux copropriétaires (décision 0031, règles docs/loyers.md).

Référence Python des calculs que la page refait dans le navigateur (`interface/gabarit.html`, « Lot 39 :
loyers »). `tests/test_lot39_page.py` compare les deux sur les données de démonstration. Le suivi est global
par résidence, jamais par copropriétaire.

Loyers de référence (hypothèses)
    Une résidence peut avoir plusieurs hypothèses de loyer (bail initial, tribunal, négocié, budget...).
    Chacune a des paliers datés : montant annuel HT en vigueur à partir d'un mois. Pour un mois M, le palier
    en vigueur est celui dont le mois d'effet est le plus récent <= M. Avant le premier palier : aucun loyer.
    Charge du mois = montant annuel / 12 au centime, les arrondis étant répartis pour que douze mois consécutifs
    d'un même palier redonnent exactement le montant annuel : charge du k-ième mois depuis l'effet (k de 0 à 11,
    modulo 12) = arrondi(A x (k+1) / 12) - arrondi(A x k / 12), demi-centime loin de zéro.

Loyer officiel
    Choix daté : « à partir de tel mois, l'hypothèse officielle est X ». Un nouveau choix ne change pas les
    mois antérieurs. Loyer attendu d'un mois = charge de l'hypothèse officielle de ce mois. Pas d'hypothèse
    officielle, ou pas de palier à cette date : non calculable (jamais zéro).

Échéances de paiement (selon le bail)
    Périodicité mensuelle, trimestrielle, semestrielle ou annuelle (L = 1, 3, 6, 12 mois), à partir d'un mois
    de départ (les périodes commencent tous les L mois depuis ce mois). Terme à échoir : échéance au premier
    mois de la période ; terme échu : au mois qui suit la période. Décalage : nombre de mois ajoutés (retard
    contractuel de paiement). Montant HT = somme des charges des mois de la période (mois sans loyer exclus) ;
    montant TTC = HT x (1 + taux de TVA), arrondi au centime. Une échéance compte si l'hypothèse est
    officielle au premier mois de sa période.

Comptabilisé (classe 6) et payé (compte 5)
    Comptabilisé d'un mois = débit - crédit des comptes de charges de loyer (préfixes, par défaut 6132).
    Payé d'un mois = sortie de banque (crédit - débit des comptes de banque, par défaut 512) des pièces de
    banque qui règlent un loyer : pièce qui porte elle-même un compte de loyer, ou ligne fournisseur (40)
    lettrée avec une facture de loyer, ou ligne fournisseur d'un tiers déclaré bailleur de la résidence.
    Mois postérieur au dernier mois importé ou sans aucune écriture : non calculable.

Retards (premier dû, premier payé)
    Depuis le début du suivi de la résidence (premier mois importé, ou mois choisi) jusqu'à l'arrêté (dernier
    mois réalisé de la période), les paiements soldent les échéances dans l'ordre. Une échéance non soldée
    dont le mois est antérieur ou égal à l'arrêté moins le délai de tolérance est en retard.

Alertes (clé stable, statut et commentaire gardés par la base)
    L1|dossier|mois        : loyer officiel absent (premier mois réalisé de la période sans loyer attendu) ;
    L2|dossier|début|fin   : comptabilisé différent du loyer officiel sur une période du bail terminée ;
    L3|dossier|mois|début  : échéance en retard (reste à payer) ;
    L4|dossier|arrêté      : paiements supérieurs aux échéances dues (avance ou trop-payé).
    Tolérance = max(seuil en euros, seuil en % du montant attendu).
"""
from __future__ import annotations

PERIODES = {"M": 1, "T": 3, "S": 6, "A": 12}
TYPES = {
    "initial": "Loyer initial (bail)",
    "tribunal": "Loyer fixé par le tribunal",
    "negocie": "Loyer négocié",
    "budget": "Loyer budget",
    "autre": "Autre hypothèse",
}
PARAMETRES_DEFAUT = {
    "comptes_charges": ["6132"], "comptes_exclus": [], "comptes_banque": ["512"],
    "seuil_pct": "1", "seuil_montant": 5000, "delai_retard": 1, "tva_defaut": "0",
}
FOURNISSEURS = "40"


# ---------------------------------------------------------------------------------------------- outils
def idx(m):
    return int(m[:4]) * 12 + int(m[5:7]) - 1


def mois_de(i):
    return f"{i // 12:04d}-{i % 12 + 1:02d}"


def div_arrondi(n, d):
    """Division entière arrondie au plus proche, demi loin de zéro (identique à la page)."""
    s = -1 if n < 0 else 1
    q, r = divmod(abs(n), d)
    if 2 * r >= d:
        q += 1
    return s * q


def points(taux):
    """Taux en pourcentage (texte ou nombre, deux décimales) -> centièmes de point (20 -> 2000)."""
    return int(round(float(str(taux).replace(",", ".")) * 100))


def avec_tva(ht, taux):
    return ht + div_arrondi(ht * points(taux), 10000)


def tolerance(montant, P):
    return max(int(P["seuil_montant"]), div_arrondi(abs(montant) * points(P["seuil_pct"]), 10000))


def commence(c, prefixes):
    return any(c.startswith(p) for p in prefixes)


# ---------------------------------------------------------------------------------------------- modèle
class Loyers:
    """Données d'entrée (mêmes champs que les tables de la migration 022) :

    hypotheses : {id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, archivee}
    paliers    : {id, hypothese_id, mois_effet, montant_annuel (centimes)}
    officiels  : {id, dossier, hypothese_id, mois_effet}
    residences : {dossier: {comptes_charges (liste ou None), tiers_bailleurs (liste), debut_suivi}}
    parametres : voir PARAMETRES_DEFAUT
    ecritures  : {dossier: [[id, date, journal, piece, compte, libelle, montant (crédit - débit, centimes),
                  tiers, lettrage, echeance], ...]}
    couverts   : {dossier: [mois ayant au moins une écriture]}
    dernier    : dernier mois importé (au-delà : projection, jamais du réalisé)
    """

    def __init__(self, hypotheses, paliers, officiels, residences, parametres, ecritures, couverts, dernier):
        self.H = {h["id"]: h for h in hypotheses}
        self.pal = {}
        for p in sorted(paliers, key=lambda x: (x["mois_effet"], x["id"])):
            self.pal.setdefault(p["hypothese_id"], []).append(p)
        self.off = {}
        for o in sorted(officiels, key=lambda x: (x["mois_effet"], x["id"])):
            self.off.setdefault(o["dossier"], []).append(o)
        self.R = residences or {}
        self.P = dict(PARAMETRES_DEFAUT, **(parametres or {}))
        self.E = ecritures
        self.couv = {d: set(ms) for d, ms in couverts.items()}
        self.dernier = dernier
        self._paie = {}

    # --- loyers de référence
    def hyp_du_dossier(self, d):
        return sorted((h for h in self.H.values() if h["dossier"] == d), key=lambda h: h["id"])

    def palier(self, h_id, m):
        x = None
        for p in self.pal.get(h_id, []):
            if p["mois_effet"] <= m:
                x = p
        return x

    def charge(self, h_id, m):
        p = self.palier(h_id, m)
        if p is None:
            return None
        a, k = int(p["montant_annuel"]), (idx(m) - idx(p["mois_effet"])) % 12
        return div_arrondi(a * (k + 1), 12) - div_arrondi(a * k, 12)

    def officielle(self, d, m):
        x = None
        for o in self.off.get(d, []):
            if o["mois_effet"] <= m:
                x = o
        return x["hypothese_id"] if x and x["hypothese_id"] in self.H else None

    def attendu(self, d, m):
        h = self.officielle(d, m)
        return None if h is None else self.charge(h, m)

    def echeances_dues(self, d, m):
        """Échéances officielles dont le paiement est dû au mois m."""
        out, e = [], idx(m)
        for h in self.hyp_du_dossier(d):
            L = PERIODES[h["periodicite"]]
            s = e - int(h["decalage"]) - (L if h["terme"] == "echu" else 0)
            if (s - idx(h["mois_depart"])) % L:
                continue
            debut = mois_de(s)
            if self.officielle(d, debut) != h["id"]:
                continue
            vals = [self.charge(h["id"], mois_de(k)) for k in range(s, s + L)]
            vals = [v for v in vals if v is not None]
            if not vals:
                continue
            ht = sum(vals)
            out.append({"hyp": h["id"], "debut": debut, "fin": mois_de(s + L - 1), "du": m, "ht": ht,
                        "ttc": avec_tva(ht, h["taux_tva"])})
        return out

    # --- comptabilité
    def comptes(self, d):
        r = self.R.get(d) or {}
        return r.get("comptes_charges") or self.P["comptes_charges"]

    def est_loyer(self, d, c):
        return commence(c, self.comptes(d)) and not commence(c, self.P["comptes_exclus"])

    def realise(self, d, m):
        return m <= self.dernier and m in self.couv.get(d, set())

    def comptabilise(self, d, m):
        if not self.realise(d, m):
            return None
        return -sum(r[6] for r in self.E.get(d, []) if r[1][:7] == m and self.est_loyer(d, r[4]))

    def paiements(self, d):
        """{mois: [lignes de banque des pièces qui règlent un loyer]} (toutes dates)."""
        if d in self._paie:
            return self._paie[d]
        rows = self.E.get(d, [])
        pieces = {}
        for r in rows:
            pieces.setdefault(r[3], []).append(r)
        lettres = set()
        for lignes in pieces.values():
            if any(self.est_loyer(d, r[4]) for r in lignes):
                lettres |= {r[8] for r in lignes if r[4].startswith(FOURNISSEURS) and r[8]}
        tiers = set((self.R.get(d) or {}).get("tiers_bailleurs") or [])
        banque = self.P["comptes_banque"]
        out = {}
        for lignes in pieces.values():
            bq = [r for r in lignes if commence(r[4], banque)]
            if not bq:
                continue
            ok = any(self.est_loyer(d, r[4]) for r in lignes) or any(
                r[4].startswith(FOURNISSEURS) and ((r[8] and r[8] in lettres) or (r[7] and r[7] in tiers)) for r in lignes)
            if ok:
                for r in bq:
                    out.setdefault(r[1][:7], []).append(r)
        self._paie[d] = out
        return out

    def paye(self, d, m):
        if not self.realise(d, m):
            return None
        return sum(r[6] for r in self.paiements(d).get(m, []))

    def debut_suivi(self, d):
        r = (self.R.get(d) or {}).get("debut_suivi")
        if r:
            return r
        c = sorted(self.couv.get(d, set()))
        return c[0] if c else None

    # --- analyse d'une période
    def analyser(self, d, mois):
        P, D = self.P, self
        a_officiel = bool(self.off.get(d))
        lignes = []
        for m in mois:
            ech = self.echeances_dues(d, m)
            lignes.append({"mois": m, "officielle": self.officielle(d, m), "attendu": self.attendu(d, m),
                           "compta": self.comptabilise(d, m),
                           "echeances": sum(x["ttc"] for x in ech) if a_officiel else None,
                           "paye": self.paye(d, m), "realise": self.realise(d, m)})
        real = [m for m in mois if m <= self.dernier]
        T = real[-1] if real else None
        S = self.debut_suivi(d)
        res = {"dossier": d, "lignes": lignes, "arrete": T, "debut_suivi": S, "echeances": [], "paye_suivi": None,
               "du_suivi": None, "reste": None, "retard": None, "alertes": []}
        al = res["alertes"]
        # L1 : loyer officiel absent
        for x in lignes:
            if x["realise"] and x["attendu"] is None:
                al.append({"cle": f"L1|{d}|{x['mois']}", "code": "L1", "dossier": d, "debut": x["mois"], "fin": x["mois"],
                           "attendu": None, "constate": x["compta"], "ecart": None})
                break
        if T is None or S is None or S > T or not a_officiel:
            return res
        # Échéances et paiements du suivi, premier dû premier payé
        E, paye = [], 0
        for k in range(idx(S), idx(T) + 1):
            m = mois_de(k)
            E += D.echeances_dues(d, m)
            v = D.paye(d, m)
            if v is not None:
                paye += v
        reste_paye, lim, retard = paye, idx(T) - int(P["delai_retard"]), 0
        for x in E:
            pris = max(0, min(x["ttc"], reste_paye))
            reste_paye -= pris
            x["paye"], x["reste"] = pris, x["ttc"] - pris
            x["en_retard"] = idx(x["du"]) <= lim and x["reste"] > 0
            if x["en_retard"]:
                retard += x["reste"]
                if x["reste"] > tolerance(x["ttc"], P):
                    al.append({"cle": f"L3|{d}|{x['du']}|{x['debut']}", "code": "L3", "dossier": d, "debut": x["debut"],
                               "fin": x["fin"], "du": x["du"], "attendu": x["ttc"], "constate": x["paye"], "ecart": -x["reste"]})
        du = sum(x["ttc"] for x in E)
        res.update(echeances=E, paye_suivi=paye, du_suivi=du, reste=du - paye, retard=retard)
        ref = E[-1]["ttc"] if E else 0
        if paye - du > tolerance(ref, P):
            al.append({"cle": f"L4|{d}|{T}", "code": "L4", "dossier": d, "debut": S, "fin": T, "attendu": du,
                       "constate": paye, "ecart": paye - du})
        # L2 : comptabilisé et loyer officiel sur les périodes du bail terminées dans la période
        vus = set()
        for m in mois:
            if m > T or m < S:
                continue
            h_id = self.officielle(d, m)
            if h_id is None:
                continue
            h = self.H[h_id]
            L = PERIODES[h["periodicite"]]
            s = idx(m) - ((idx(m) - idx(h["mois_depart"])) % L)
            if (s, h_id) in vus:
                continue
            vus.add((s, h_id))
            debut, fin = mois_de(s), mois_de(s + L - 1)
            if fin > T or fin not in mois or debut < S or self.officielle(d, debut) != h_id:
                continue
            att, cpt, ok = 0, 0, True
            for k in range(s, s + L):
                a, c = self.attendu(d, mois_de(k)), self.comptabilise(d, mois_de(k))
                if a is None or c is None:
                    ok = False
                    break
                att += a
                cpt += c
            if ok and abs(cpt - att) > tolerance(att, P):
                al.append({"cle": f"L2|{d}|{debut}|{fin}", "code": "L2", "dossier": d, "debut": debut, "fin": fin,
                           "attendu": att, "constate": cpt, "ecart": cpt - att})
        al.sort(key=lambda a: a["cle"])
        return res


# ---------------------------------------------------------------------------------------------- démonstration
def donnees_demo():
    """Loyers fictifs des huit résidences de démonstration (page locale et base de test).

    DEMO-2001 : bail initial puis loyer négocié officiel à partir d'avril 2026 (négociation validée), et un loyer
    fixé par le tribunal non retenu ; DEMO-2002 : trimestriel à terme échu ; DEMO-2003 : négociation en cours ;
    DEMO-2007 : aucun loyer saisi (alerte « loyer officiel absent ») ; DEMO-2008 : loyer du tribunal officiel
    depuis janvier 2026 ; les autres : bail initial mensuel payé le mois suivant.
    """
    H, PAL, OFF, NEG = [], [], [], []
    base = {"periodicite": "M", "terme": "echoir", "decalage": 1, "mois_depart": "2025-10", "taux_tva": "0",
            "archivee": False, "commentaire": "fictif"}

    def hyp(d, typ, montants, **kw):
        h = dict(base, id=len(H) + 1, dossier=d, type=typ, libelle=TYPES[typ], **kw)
        H.append(h)
        for m, v in montants:
            PAL.append({"id": len(PAL) + 1, "hypothese_id": h["id"], "dossier": d, "mois_effet": m,
                        "montant_annuel": v * 100, "motif": "fictif", "negociation_id": None})
        return h["id"]

    def off(d, h, m):
        OFF.append({"id": len(OFF) + 1, "dossier": d, "hypothese_id": h, "mois_effet": m, "motif": "fictif"})

    h1 = hyp("DEMO-2001", "initial", [("2025-10", 330000)])
    hyp("DEMO-2001", "tribunal", [("2025-10", 310000)])
    h1n = hyp("DEMO-2001", "negocie", [("2026-04", 300000)])
    off("DEMO-2001", h1, "2025-10")
    off("DEMO-2001", h1n, "2026-04")
    PAL[-1]["negociation_id"] = 1
    NEG.append({"id": 1, "dossier": "DEMO-2001", "objet": "Baisse demandée aux copropriétaires (fictif)",
                "hypothese_id": h1n, "montant_annuel": 30000000, "mois_effet": "2026-04", "rendre_officielle": True,
                "statut": "validee", "commentaire": "fictif", "decision_commentaire": "Accord de l’assemblée (fictif)",
                "palier_id": PAL[-1]["id"]})
    off("DEMO-2002", hyp("DEMO-2002", "initial", [("2025-10", 200000)], periodicite="T", terme="echu", decalage=0), "2025-10")
    h3 = hyp("DEMO-2003", "initial", [("2025-10", 235000)])
    off("DEMO-2003", h3, "2025-10")
    NEG.append({"id": 2, "dossier": "DEMO-2003", "objet": "Renégociation à l’échéance du bail (fictif)",
                "hypothese_id": None, "montant_annuel": 22300000, "mois_effet": "2027-01", "rendre_officielle": True,
                "statut": "en_cours", "commentaire": "fictif", "decision_commentaire": "", "palier_id": None})
    off("DEMO-2004", hyp("DEMO-2004", "initial", [("2025-10", 265000)]), "2025-10")
    off("DEMO-2005", hyp("DEMO-2005", "initial", [("2025-10", 206000)]), "2025-10")
    hyp("DEMO-2005", "budget", [("2025-10", 210000)])
    off("DEMO-2006", hyp("DEMO-2006", "initial", [("2025-10", 160000), ("2026-10", 163200)]), "2025-10")
    h8 = hyp("DEMO-2008", "initial", [("2025-10", 226000)])
    h8t = hyp("DEMO-2008", "tribunal", [("2026-01", 215000)])
    off("DEMO-2008", h8, "2025-10")
    off("DEMO-2008", h8t, "2026-01")
    return {"hypotheses": H, "paliers": PAL, "officiels": OFF, "negociations": NEG, "residences": {},
            "parametres": dict(PARAMETRES_DEFAUT)}


def _sql_texte(v):
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


def sql_demo():
    """Insertions SQL des loyers fictifs (scripts/donnees_test.sql en reprend le texte, vérifié par un test)."""
    x = donnees_demo()
    L = ["-- Lot 39 : loyers fictifs des résidences de démonstration (zenitude/loyers/calcul.py, sql_demo).",
         "DELETE FROM loyers_negociations WHERE dossier LIKE 'DEMO-%';",
         "DELETE FROM loyers_officiel WHERE dossier LIKE 'DEMO-%';",
         "DELETE FROM loyers_hypotheses WHERE dossier LIKE 'DEMO-%';"]
    for h in x["hypotheses"]:
        L.append("INSERT INTO loyers_hypotheses (id, dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire) "
                 f"OVERRIDING SYSTEM VALUE VALUES ({h['id'] + 900000}, {_sql_texte(h['dossier'])}, {_sql_texte(h['libelle'])}, "
                 f"{_sql_texte(h['type'])}, {_sql_texte(h['periodicite'])}, {_sql_texte(h['terme'])}, {h['decalage']}, "
                 f"{_sql_texte(h['mois_depart'])}, {h['taux_tva']}, 'fictif');")
    for p in x["paliers"]:
        L.append("INSERT INTO loyers_paliers (id, hypothese_id, mois_effet, montant_annuel, motif) OVERRIDING SYSTEM VALUE "
                 f"VALUES ({p['id'] + 900000}, {p['hypothese_id'] + 900000}, {_sql_texte(p['mois_effet'])}, {p['montant_annuel']}, 'fictif');")
    for o in x["officiels"]:
        L.append("INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif) "
                 f"VALUES ({_sql_texte(o['dossier'])}, {o['hypothese_id'] + 900000}, {_sql_texte(o['mois_effet'])}, 'fictif');")
    L.append("SELECT set_config('zen.loyers_validation', '1', false);")
    for n in x["negociations"]:
        hid = "NULL" if n["hypothese_id"] is None else n["hypothese_id"] + 900000
        pid = "NULL" if n["palier_id"] is None else n["palier_id"] + 900000
        L.append("INSERT INTO loyers_negociations (dossier, objet, hypothese_id, montant_annuel, mois_effet, rendre_officielle, statut, "
                 "commentaire, decision_commentaire, palier_id) "
                 f"VALUES ({_sql_texte(n['dossier'])}, {_sql_texte(n['objet'])}, {hid}, {n['montant_annuel']}, "
                 f"{_sql_texte(n['mois_effet'])}, {_sql_texte(n['rendre_officielle'])}, {_sql_texte(n['statut'])}, 'fictif', "
                 f"{_sql_texte(n['decision_commentaire'])}, {pid});")
    L.append("SELECT set_config('zen.loyers_validation', '', false);")
    for t in ("loyers_hypotheses", "loyers_paliers"):
        L.append(f"SELECT setval(pg_get_serial_sequence('{t}', 'id'), greatest((SELECT max(id) FROM {t}), 1));")
    return "\n".join(L) + "\n"
