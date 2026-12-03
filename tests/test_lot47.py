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
    # Services aux seniors : ligne « Services seniors » (lot 48), plus dans l'hébergement
    ("70610009", "CONDUITE VEHICULE PERSONNEL - SENIOR", "SRV_SEN"), ("70612001", "PROMENADE ANIMAUX - SENIOR", "SRV_SEN"),
    ("70613001", "ENTRETIEN/TRAVAUX MENAGER - SENIOR", "SRV_SEN"), ("70614001", "FRAIS DE DOSSIER - SENIOR", "SRV_SEN"),
    ("70630003", "AIDE AUX GESTES DE LA VIE QUOTIDIENNE - SENIOR", "SRV_SEN"), ("70630006", "TELEASSISTANCE/VISIO - SENIOR", "SRV_SEN"),
    ("70650003", "LAVAGE-SECHAGE LINGE - SENIOR", "SRV_SEN"), ("70640002", "PARKING - SENIOR", "SRV_SEN"),
    # Annexes ; restauration découpée hôtelière / seniors (lot 48)
    ("70610003", "SPA", "CA_SPA"), ("70613", "SUPPLEMENT MENAGE", "CA_MEN"), ("7064", "DIVERS GARAGE", "CA_PARK"),
    ("70110004", "PETIT DEJEUNER - SENIOR", "REST_SEN"), ("70130005", "RESTAURATION SALARIE - SENIOR", "REST_SEN"),
    ("70111", "PETIT DEJEUNER ENFANT", "REST_HOT"), ("7011", "Produits finis (ou groupe) A", "REST_HOT"),
    ("70130004", "Ventes de solide", "REST_HOT"), ("7064", "DIVERS GARAGE", "CA_PARK"),
]


def test_classement_tourisme_seniors():
    for compte, libelle, attendu in CAS:
        assert f(compte, L, libelle) == attendu, (compte, libelle)


def test_hebergement_senior_sans_libelle():
    """Le numéro suffit pour l'hébergement senior (export sans libellé de compte)."""
    assert f("70611", L) == "LG_SEN" and f("70611001", L) == "LG_SEN" and f("7061", L) == "CT_SEJ"


def test_totaux_ca_inchanges():
    """CA restauration = hôtelière + seniors ; services seniors dans les annexes ; CA = hébergement + annexes + restauration."""
    D = {l[0]: l for l in L}
    assert D["CA_REST"][2] == ("+", "REST_HOT", "REST_SEN") and "SRV_SEN" in D["CA_ANN"][2]
    assert D["CA"][2] == ("+", "CA_HEB", "CA_ANN", "CA_REST")
