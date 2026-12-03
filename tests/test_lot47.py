"""Lot 47 : classement des comptes de CA du plan comptable Pennylane du groupe (tourisme / seniors).

Comptes et libellés relevés dans Pennylane (décembre 2026, sociétés Bourgoin-Jallieu, Bordeaux, Annecy) ;
aucun montant repris.
"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent.parent / "interface"))
import generer_site  # noqa: E402

L = generer_site.LIGNES_EBITDA
f = generer_site._ligne_du_compte

CAS = [
    # Hébergement tourisme
    ("7061", "HEBERGEMENT", "CT_SEJ"), ("70610001", "NO SHOW", "CT_SEJ"), ("70610004", "HEBERGEMENT UE", "CT_SEJ"),
    ("70615001", "FRAIS ANNULATION", "CT_SEJ"), ("7062", "LONG SEJOUR", "LG_SEJ"), ("70621", "LONG SEJOUR ETUDIANT", "LG_ETU"),
    # Hébergement senior
    ("70611", "HEBERGEMENT - SENIOR", "LG_SEN"), ("70611001", "HEBERGEMENT CS - SENIOR", "LG_SEN"),
    ("70630009", "HONORAIRE DOSSIERS - SENIOR", "LG_SEN"),
    # Services aux seniors : CA divers (plus dans l'hébergement)
    ("70610009", "CONDUITE VEHICULE PERSONNEL - SENIOR", "CA_DIV"), ("70612001", "PROMENADE ANIMAUX - SENIOR", "CA_DIV"),
    ("70613001", "ENTRETIEN/TRAVAUX MENAGER - SENIOR", "CA_DIV"), ("70614001", "FRAIS DE DOSSIER - SENIOR", "CA_DIV"),
    ("70630003", "AIDE AUX GESTES DE LA VIE QUOTIDIENNE - SENIOR", "CA_DIV"), ("70630006", "TELEASSISTANCE/VISIO - SENIOR", "CA_DIV"),
    ("70650003", "LAVAGE-SECHAGE LINGE - SENIOR", "CA_DIV"), ("70640002", "PARKING - SENIOR", "CA_PARK"),
    # Annexes et restauration inchangées
    ("70610003", "SPA", "CA_SPA"), ("70613", "SUPPLEMENT MENAGE", "CA_MEN"), ("7064", "DIVERS GARAGE", "CA_PARK"),
    ("70110004", "PETIT DEJEUNER - SENIOR", "CA_REST"), ("70130005", "RESTAURATION SALARIE - SENIOR", "CA_REST"),
    ("70111", "PETIT DEJEUNER ENFANT", "CA_REST"),
]


def test_classement_tourisme_seniors():
    for compte, libelle, attendu in CAS:
        assert f(compte, L, libelle) == attendu, (compte, libelle)


def test_hebergement_senior_sans_libelle():
    """Le numéro suffit pour l'hébergement senior (export sans libellé de compte)."""
    assert f("70611", L) == "LG_SEN" and f("70611001", L) == "LG_SEN" and f("7061", L) == "CT_SEJ"
