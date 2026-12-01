"""Éditeur de prompt structuré (lot 32, décision 0024).

Un prompt structuré est une mission (lot 25) rédigée champ par champ : contexte, rôle, règles, périmètre,
période, données, hypothèses, méthode, contrôles, finalité, livrable, forme, destinataires, informations
manquantes, exemple. Le logiciel assemble ces champs dans un ordre fixe, toujours le même, pensé pour Claude :
deux personnes qui remplissent le même modèle obtiennent un prompt de même structure, donc des rendus comparables.

Référence Python de la page (interface/gabarit.html, fonctions promptAssembler et promptControler) :
tests/test_lot32_page.py vérifie que les deux produisent exactement le même texte et les mêmes contrôles.

Un prompt est un dictionnaire :
  {"source": "paquet" | "fichiers" | "connecteurs",
   "sections": {code: texte},              # textes du modèle (vides possibles)
   "usage": [code, ...]}                   # champs à compléter à chaque utilisation

Variables : {{perimetre}}, {{periode}}… sont remplacées à l'utilisation par le périmètre du ruban et la période
de la réglette. Aucune formule ni aucun code n'est interprété : une variable est un simple remplacement de texte.
"""
import re

from .paquet import FICHIERS

# --------------------------------------------------------------------------------------------------
# Définition partagée avec la page (publiée dans les données communes, clé « socle », sous-clé « prompt »)
# --------------------------------------------------------------------------------------------------

# Ordre de l'éditeur = ordre de la liste. « ordre » = place de la section dans le prompt assemblé.
# « bloc » regroupe les champs à l'écran : cadre, analyse, rendu.
SECTIONS = [
    {"code": "CONTEXTE", "bloc": "cadre", "ordre": 2, "obligatoire": True,
     "libelle": "Contexte", "titre_prompt": "Contexte",
     "question": "Pourquoi lance-t-on cette analyse ? Quelle situation, quelle décision faut-il éclairer ? (Le rôle de Claude se décrit dans « Mission ».)",
     "exemple": "La DAF prépare le comité de direction de décembre. L’EBITDA du groupe recule par rapport à N-1 : "
                "il faut en comprendre les causes, résidence par résidence."},
    {"code": "ROLE", "bloc": "cadre", "ordre": 1, "obligatoire": True,
     "libelle": "Mission : qui fait l’analyse", "titre_prompt": "Ton rôle",
     "question": "Qui est Claude pour cette analyse : quel métier, quelle expertise, pour quelle entreprise ?",
     "exemple": "Tu es contrôleur de gestion senior dans un groupe de résidences hôtelières et seniors. Tu maîtrises "
                "le plan comptable, le compte de résultat de gestion et les indicateurs hôteliers (TO, prix moyen, RevPAR)."},
    {"code": "REGLES", "bloc": "cadre", "ordre": 10, "obligatoire": False,
     "libelle": "Règles et directives", "titre_prompt": "Règles à respecter",
     "question": "Quelles limites respecter ? Que Claude ne doit-il jamais faire ?",
     "exemple": "N’invente aucun chiffre. Ne corrige pas les données : signale les anomalies. Ne compare pas des "
                "résidences d’activités différentes sans le dire. Aucun jugement sur les personnes."},
    {"code": "PERIMETRE", "bloc": "analyse", "ordre": 5, "obligatoire": True,
     "libelle": "Périmètre", "titre_prompt": "Périmètre",
     "question": "Sur quelle résidence ou quel groupe porte l’analyse ?",
     "exemple": "{{perimetre}} ({{nb_residences}} résidence(s)) : {{residences}}.",
     "defaut": "{{perimetre}} ({{nb_residences}} résidence(s)) : {{residences}}."},
    {"code": "TEMPORALITE", "bloc": "analyse", "ordre": 6, "obligatoire": True,
     "libelle": "Temporalité", "titre_prompt": "Période",
     "question": "Quelle période analyser, et par rapport à quoi la comparer ?",
     "exemple": "{{periode}}, comparée aux mêmes mois de l’année précédente (N-1).",
     "defaut": "{{periode}}, comparée aux mêmes mois de l’année précédente (N-1)."},
    {"code": "DONNEES", "bloc": "analyse", "ordre": 7, "obligatoire": True,
     "libelle": "Données", "titre_prompt": "Données fournies",
     "question": "Que va recevoir Claude pour analyser ? Quels fichiers, quelles colonnes utiliser ?",
     "exemple": "cr_gestion_periode.csv pour le compte de résultat de gestion et l’écart N-1 ; balance_mensuelle.csv "
                "pour le détail par compte ; kpi_mensuel.csv pour les indicateurs d’activité."},
    {"code": "HYPOTHESES", "bloc": "analyse", "ordre": 8, "obligatoire": False,
     "libelle": "Hypothèses", "titre_prompt": "Hypothèses à appliquer",
     "question": "Quelles informations hors des données faut-il prendre en compte (taux, indexations, événements, scénarios) ?",
     "exemple": "Indexation des loyers : +3,5 % au 1er janvier. Travaux d’avril à juin : 20 chambres fermées. "
                "Aucune autre hypothèse."},
    {"code": "METHODE", "bloc": "analyse", "ordre": 9, "obligatoire": False,
     "libelle": "Méthode", "titre_prompt": "Méthode",
     "question": "Quelles étapes Claude doit-il suivre, dans quel ordre ?",
     "exemple": "1. Calcule l’écart d’EBITDA par résidence. 2. Sépare l’effet volume de l’effet prix sur le CA. "
                "3. Détaille les charges par nature. 4. Classe les écarts du plus fort au plus faible."},
    {"code": "CONTROLES", "bloc": "analyse", "ordre": 11, "obligatoire": False,
     "libelle": "Contrôle des données", "titre_prompt": "Contrôles de cohérence",
     "question": "Comment Claude vérifie-t-il la cohérence des données et de ses propres calculs ?",
     "exemple": "Vérifie que la somme des résidences égale le total du groupe (groupe_cr_gestion.csv). Rapproche le "
                "CA du compte de résultat de la balance (comptes 7). Dis si les contrôles C01 à C10 faussent l’analyse."},
    {"code": "FINALITE", "bloc": "rendu", "ordre": 3, "obligatoire": True,
     "libelle": "Finalité", "titre_prompt": "Objectif : ce que j’attends",
     "question": "Quelle réponse attendez-vous une fois l’analyse faite ? À quelles questions Claude doit-il répondre ?",
     "exemple": "Identifier les cinq écarts qui expliquent le plus la baisse de l’EBITDA, dire s’ils sont durables ou "
                "ponctuels et proposer une action pour chacun."},
    {"code": "LIVRABLE", "bloc": "rendu", "ordre": 13, "obligatoire": True,
     "libelle": "Attendu livrable", "titre_prompt": "Livrable attendu",
     "question": "Que voulez-vous recevoir à la fin : quel document, quel plan, quels fichiers ?",
     "exemple": "Une note de deux pages : synthèse en cinq lignes, tableau des écarts (résidence, poste, montant, "
                "cause, action), puis détail par résidence. Un classeur Excel avec les calculs."},
    {"code": "DESTINATAIRES", "bloc": "rendu", "ordre": 4, "obligatoire": False,
     "libelle": "Destinataires", "titre_prompt": "Destinataires",
     "question": "Qui va lire le résultat ? Quel est son niveau, qu’attend-il ?",
     "exemple": "Comité de direction (DG, DAF, directeurs régionaux) : lecteurs pressés, qui veulent les conclusions "
                "d’abord et le détail en annexe."},
    {"code": "FORMAT", "bloc": "rendu", "ordre": 14, "obligatoire": False,
     "libelle": "Forme et ton", "titre_prompt": "Forme et ton",
     "question": "Langue, longueur, niveau de détail, unités, arrondis, ton.",
     "defaut": "Réponses synthétiques, courtes et simples. Montants arrondis, unités toujours indiquées.",
     "exemple": "Français, ton factuel. Montants en k€ arrondis à l’unité, pourcentages à une décimale. "
                "Phrases courtes, sigles expliqués."},
    {"code": "MANQUE", "bloc": "rendu", "ordre": 12, "obligatoire": False,
     "libelle": "Informations manquantes", "titre_prompt": "Si une information manque",
     "question": "Si une information manque ou si les données sont incohérentes, que doit faire Claude ?",
     "defaut": "Si une information indispensable manque, pose tes questions au début, avant de commencer. Une rubrique absente de ce prompt est un détail facultatif.",
     "exemple": "Avant de commencer, pose-moi au plus trois questions si un point bloque l’analyse. Sinon, avance "
                "avec une hypothèse prudente et liste-la à la fin."},
    {"code": "EXEMPLE", "bloc": "rendu", "ordre": 15, "obligatoire": False,
     "libelle": "Exemple de rendu", "titre_prompt": "Exemple de rendu",
     "question": "Avez-vous un exemple à imiter (plan, tableau, phrase type) ?",
     "exemple": "| Résidence | Poste | Écart | Cause | Action |"},
]

BLOCS = [["cadre", "Cadre de l’analyse"], ["analyse", "Analyse"], ["rendu", "Rendu attendu"]]

SOURCES = [
    ["paquet", "Paquet pour Claude (chiffres du logiciel)",
     "Les chiffres viennent du paquet Zenitude joint (fichier .zip) : lis d’abord LISEZ-MOI.md. Ce sont des chiffres "
     "réels, sans ajustement ni hypothèse ; une case vide signifie « non disponible », jamais zéro."],
    ["fichiers", "Fichiers joints à la conversation",
     "Les données sont dans les fichiers joints à ce message : n’utilise aucune autre source de chiffres."],
    ["connecteurs", "Connecteurs de Claude (SharePoint, Pennylane…)",
     "Lis les données avec les connecteurs disponibles, en lecture seule, sans rien créer ni modifier ; pour chaque "
     "chiffre, cite l’outil et le document d’où il vient."],
]

VARIABLES = [
    ["perimetre", "Périmètre choisi dans le ruban"],
    ["nb_residences", "Nombre de résidences du périmètre"],
    ["residences", "Noms des résidences du périmètre"],
    ["periode", "Période de la réglette, en toutes lettres"],
    ["debut", "Premier mois de la période (AAAA-MM)"],
    ["fin", "Dernier mois de la période (AAAA-MM)"],
    ["exercice", "Exercice de référence du ruban"],
    ["date", "Date du jour"],
    ["auteur", "Personne qui utilise le prompt"],
]

FIN_PROMPT = """### Avant de livrer
1. Vérifie que ta réponse atteint l’objectif et respecte le livrable, la forme et les destinataires décrits ci-dessus.
2. Applique les contrôles demandés ; signale tout écart ou toute incohérence au lieu de le corriger en silence.
3. Distingue ce qui est constaté, estimé et à confirmer, et liste à la fin les hypothèses que tu as prises."""

LONGUEUR_SECTION = 8000
LONGUEUR_PROMPT = 60000
COURT = 15
RE_VARIABLE = re.compile(r"\{\{\s*([A-Za-z_]+)\s*\}\}")
CODES = [s["code"] for s in SECTIONS]


def definition():
    """Définition publiée pour la page (données communes, socle.prompt)."""
    return {"sections": SECTIONS, "blocs": BLOCS, "sources": SOURCES, "variables": VARIABLES, "fin": FIN_PROMPT,
            "longueur_section": LONGUEUR_SECTION, "longueur_prompt": LONGUEUR_PROMPT, "court": COURT}


def vide():
    """Prompt neuf : périmètre et période pré-remplis avec leurs variables."""
    return {"source": "paquet", "sections": {s["code"]: s.get("defaut", "") for s in SECTIONS}, "usage": []}


def _texte(p, code):
    return str((p.get("sections") or {}).get(code) or "").strip()


def remplacer(texte, valeurs):
    """Remplace les variables connues et fournies ; laisse les autres telles quelles."""
    if not valeurs:
        return texte
    noms = {v[0] for v in VARIABLES}

    def f(m):
        n = m.group(1)
        return str(valeurs[n]) if n in noms and valeurs.get(n) not in (None, "") else m.group(0)
    return RE_VARIABLE.sub(f, texte)


def assembler(p, valeurs=None, a_completer=True):
    """Corps du prompt, sections dans l'ordre fixe (« ordre »). Section vide : omise, sauf si elle est à compléter
    à chaque utilisation et que a_completer est vrai (modèle copié tel quel) : elle porte alors « [À compléter : …] »."""
    usage = set(p.get("usage") or [])
    source = next((s for s in SOURCES if s[0] == p.get("source")), SOURCES[0])
    blocs = []
    for s in sorted(SECTIONS, key=lambda x: x["ordre"]):
        t = _texte(p, s["code"])
        if not t:
            if a_completer and s["code"] in usage:
                t = "[À compléter : " + s["question"] + "]"
            elif s["code"] != "DONNEES":
                continue
        if s["code"] == "DONNEES":
            t = source[2] + ("\n\n" + t if t else "")
        blocs.append("### " + s["titre_prompt"] + "\n" + remplacer(t, valeurs))
    blocs.append(FIN_PROMPT)
    return "\n\n".join(blocs) + "\n"


def controler(p, mode="modele"):
    """Contrôles du prompt. mode « modele » (enregistrement dans la bibliothèque) ou « usage » (avant copie).
    Renvoie {"erreurs": [...], "conseils": [...], "remplies": n, "total": n}. Une erreur bloque, un conseil non."""
    erreurs, conseils = [], []
    usage = set(p.get("usage") or [])
    noms = {v[0] for v in VARIABLES}
    if p.get("source") not in [s[0] for s in SOURCES]:
        erreurs.append("Source des données inconnue.")
    inconnus = [c for c in (p.get("sections") or {}) if c not in CODES] + [c for c in usage if c not in CODES]
    if inconnus:
        erreurs.append("Champ inconnu : " + ", ".join(sorted(set(inconnus))) + ".")
    remplies = 0
    for s in SECTIONS:
        t = _texte(p, s["code"])
        if t:
            remplies += 1
        # Modèle : un champ obligatoire est rempli, sauf s'il est à compléter à chaque utilisation.
        # Utilisation : seuls les champs à compléter sont contrôlés (le modèle a été accepté à l'enregistrement,
        # ou c'est une mission en texte libre du lot 25).
        if s["obligatoire"] and not t and (mode == "usage") == (s["code"] in usage):
            erreurs.append("« " + s["libelle"] + " » est obligatoire.")
        if len(t) > LONGUEUR_SECTION:
            erreurs.append("« " + s["libelle"] + " » dépasse " + f"{LONGUEUR_SECTION:,}".replace(",", " ") + " caractères.")
        mauvaises = sorted({m.group(1) for m in RE_VARIABLE.finditer(t) if m.group(1) not in noms})
        if mauvaises:
            erreurs.append("« " + s["libelle"] + " » : variable inconnue " + ", ".join("{{" + v + "}}" for v in mauvaises) + ".")
        if t and len(t) < COURT and not RE_VARIABLE.search(t):
            conseils.append("« " + s["libelle"] + " » : réponse très courte, précisez.")
    if len(assembler(p)) > LONGUEUR_PROMPT:
        erreurs.append("Le prompt dépasse " + f"{LONGUEUR_PROMPT:,}".replace(",", " ") + " caractères.")
    vide_ = lambda c: not _texte(p, c) and (mode == "usage" or c not in usage)  # noqa: E731
    if vide_("HYPOTHESES"):
        conseils.append("Hypothèses vides : écrivez « Aucune » si Claude ne doit en prendre aucune, sinon il en prendra seul.")
    if vide_("CONTROLES"):
        conseils.append("Sans contrôle de cohérence, Claude ne vérifie pas ses chiffres (exemple : somme des résidences = total du groupe).")
    if vide_("FORMAT"):
        conseils.append("Forme et ton vides : précisez la longueur, les unités et les arrondis.")
    if vide_("MANQUE"):
        conseils.append("Dites à Claude s’il doit poser ses questions avant de commencer ou avancer avec une hypothèse prudente.")
    d = _texte(p, "DONNEES")
    if p.get("source") == "paquet" and d and not any(f["nom"] in d for f in FICHIERS):
        conseils.append("Données : citez les fichiers du paquet à utiliser (exemple : cr_gestion_periode.csv).")
    if mode == "modele":
        for code, var in (("PERIMETRE", "perimetre"), ("TEMPORALITE", "periode")):
            t = _texte(p, code)
            if t and code not in usage and "{{" + var + "}}" not in t.replace(" ", ""):
                lib = next(s["libelle"] for s in SECTIONS if s["code"] == code)
                conseils.append("« " + lib + " » figé : utilisez {{" + var + "}} ou cochez « à compléter à chaque utilisation » pour réutiliser le modèle.")
    return {"erreurs": erreurs, "conseils": conseils, "remplies": remplies, "total": len(SECTIONS)}


def texte_prompt(titre, corps, source="paquet", code=None, version=None, reference=None):
    """Texte copié pour Claude : titre, code et version du modèle, référence d'utilisation, règles communes du
    paquet (lot 25) si les données viennent du paquet, puis le corps assemblé."""
    from .paquet import ENTETE_MISSION
    t = "# " + titre + "\n\n"
    meta = []
    if code:
        meta.append("Prompt : " + code + ", version " + str(version or 1))
    if reference:
        meta.append("référence d’utilisation : " + reference)
    if meta:
        t += "- " + " ; ".join(meta) + "\n\n"
    if source == "paquet":
        t += ENTETE_MISSION + "\n\n"
    return t + corps


def depuis_texte_libre(consignes, livrables=""):
    """Conversion d'une mission en texte libre (lot 25) : consignes dans « Méthode », livrables dans « Attendu livrable »."""
    p = vide()
    p["sections"]["METHODE"] = str(consignes or "").strip()
    p["sections"]["LIVRABLE"] = str(livrables or "").strip()
    return p
