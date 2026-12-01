"""Lot 32 : référence Python de l'éditeur de prompt (zenitude/socle/prompt.py) - structure, assemblage, contrôles."""
import pathlib
import sys

RACINE = pathlib.Path(__file__).parent.parent
sys.path.insert(0, str(RACINE))
from zenitude import socle  # noqa: E402
from zenitude.socle import prompt as P  # noqa: E402

DEMANDES = ["CONTEXTE", "ROLE", "REGLES", "PERIMETRE", "TEMPORALITE", "DONNEES", "HYPOTHESES", "CONTROLES", "FINALITE",
            "LIVRABLE", "DESTINATAIRES"]


def complet():
    p = P.vide()
    for s in P.SECTIONS:
        p["sections"][s["code"]] = s.get("defaut") or s["exemple"]
    return p


def test_structure():
    codes = [s["code"] for s in P.SECTIONS]
    assert set(DEMANDES) <= set(codes) and len(codes) == len(set(codes)) == 15  # 11 demandées + 4 ajoutées
    assert sorted(s["ordre"] for s in P.SECTIONS) == list(range(1, 16))
    assert {s["bloc"] for s in P.SECTIONS} == {b[0] for b in P.BLOCS}
    assert [s["code"] for s in P.SECTIONS if s["obligatoire"]] == ["CONTEXTE", "ROLE", "PERIMETRE", "TEMPORALITE", "DONNEES", "FINALITE", "LIVRABLE"]
    for s in P.SECTIONS:  # chaque exemple n'utilise que des variables connues et passe les contrôles de longueur
        assert not [m for m in P.RE_VARIABLE.findall(s["exemple"]) if m not in [v[0] for v in P.VARIABLES]]
    assert socle.definition()["prompt"] == P.definition()  # publié avec la définition du paquet


def test_assemblage_ordre_fixe_et_omissions():
    p = complet()
    t = P.assembler(p)
    titres = [l[4:] for l in t.split("\n") if l.startswith("### ")]
    assert titres == [s["titre_prompt"] for s in sorted(P.SECTIONS, key=lambda s: s["ordre"])] + ["Avant de livrer"]
    assert titres[0] == "Ton rôle" and t.endswith(P.FIN_PROMPT + "\n")
    p["sections"]["EXEMPLE"] = "  "
    p["sections"]["HYPOTHESES"] = ""
    t = P.assembler(p)
    assert "### Exemple de rendu" not in t and "### Hypothèses à appliquer" not in t
    # Données : la phrase de la source est toujours en tête, même sans texte
    p["sections"]["DONNEES"] = ""
    p["source"] = "connecteurs"
    assert "### Données fournies\n" + P.SOURCES[2][2] + "\n\n### " in P.assembler(p)


def test_champs_a_completer_et_variables():
    p = complet()
    p["sections"]["CONTEXTE"] = ""
    p["usage"] = ["CONTEXTE"]
    q = next(s["question"] for s in P.SECTIONS if s["code"] == "CONTEXTE")
    assert "### Contexte\n[À compléter : " + q + "]" in P.assembler(p)
    assert "### Contexte" not in P.assembler(p, a_completer=False)
    v = {"perimetre": "Groupe (fictif)", "nb_residences": "8", "residences": "A, B", "periode": "octobre 2025 à septembre 2026"}
    t = P.assembler(p, v)
    assert "Groupe (fictif) (8 résidence(s)) : A, B." in t and "octobre 2025 à septembre 2026, comparée" in t
    assert P.remplacer("{{periode}} {{ inconnue }} {{debut}}", {"periode": "x", "debut": ""}) == "x {{ inconnue }} {{debut}}"
    assert P.remplacer("{{perimetre}}", None) == "{{perimetre}}"


def test_controles():
    c = P.controler(P.vide())  # périmètre, période, forme et informations manquantes pré-remplis
    assert c["remplies"] == 4 and c["total"] == 15 and len(c["erreurs"]) == 5
    c = P.controler(complet())
    assert c["erreurs"] == [] and c["conseils"] == [] and c["remplies"] == 15
    p = complet()
    p["sections"]["CONTEXTE"] = ""
    p["usage"] = ["CONTEXTE"]
    assert P.controler(p)["erreurs"] == []  # modèle : champ obligatoire laissé à l'utilisation
    assert P.controler(p, "usage")["erreurs"] == ["« Contexte » est obligatoire."]
    p["sections"]["REGLES"] = "Voir {{budget}} et {{auteur}}."
    p["sections"]["FORMAT"] = "Court."
    p["sections"]["PERIMETRE"] = "Le Belvédère (fictif) seulement"
    p["sections"]["DONNEES"] = "Le grand livre."
    p["sections"]["HYPOTHESES"] = "x" * (P.LONGUEUR_SECTION + 1)
    p["source"] = "autre"
    c = P.controler(p)
    assert "« Règles et directives » : variable inconnue {{budget}}." in c["erreurs"]
    assert "« Hypothèses » dépasse 8 000 caractères." in c["erreurs"] and "Source des données inconnue." in c["erreurs"]
    assert "« Forme et ton » : réponse très courte, précisez." in c["conseils"]
    assert any(x.startswith("« Périmètre » figé") for x in c["conseils"])
    p["source"] = "paquet"
    assert "Données : citez les fichiers du paquet à utiliser (exemple : cr_gestion_periode.csv)." in P.controler(p)["conseils"]
    p["sections"]["INVENTE"] = "x"
    assert "Champ inconnu : INVENTE." in P.controler(p)["erreurs"]


def test_texte_copie_et_mission():
    corps = P.assembler(complet())
    t = P.texte_prompt("Écarts", corps, "paquet", "ECARTS", 3, "PR-000007")
    assert t.startswith("# Écarts\n\n- Prompt : ECARTS, version 3 ; référence d’utilisation : PR-000007\n\n" + socle.ENTETE_MISSION + "\n\n### Ton rôle")
    assert P.texte_prompt("Brouillon", corps, "fichiers") == "# Brouillon\n\n" + corps
    m = {"titre": "T", "code": "C1", "version": 1, "consignes": "Période : {{periode}}.", "livrables": "Note_{{fin}}.md"}
    md = socle.texte_mission(m, "PQ-000001", "e" * 64, {"periode": "mars 2026", "fin": "2026-03"})
    assert "Période : mars 2026." in md and md.endswith("Note_2026-03.md\n")
    assert "{{periode}}" in socle.texte_mission(m)  # sans valeurs : texte inchangé (lot 25)


def test_conversion_texte_libre():
    p = P.depuis_texte_libre("1. Lire le paquet.\n", "Note.md ")
    assert p["sections"]["METHODE"] == "1. Lire le paquet." and p["sections"]["LIVRABLE"] == "Note.md" and p["source"] == "paquet"
