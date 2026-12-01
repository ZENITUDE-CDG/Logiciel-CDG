-- Migration 023 : import Excel des loyers (lot 40, décision 0032). Rejouable ; s'ajoute à la migration 022.
--
-- loyers_importer(p jsonb) applique en une seule transaction ce que la page a contrôlé dans le fichier :
--   p.hypotheses : [{cle, id (hypothèse existante ou null), modifier (bool), dossier, libelle, type, periodicite, terme,
--                    decalage, mois_depart, taux_tva}]
--   p.paliers    : [{cle_hyp, mois_effet, montant_annuel (centimes), motif}]   (ajout, ou remplacement du même mois)
--   p.officiels  : [{cle_hyp, dossier, mois_effet, motif}]                       (ajout, ou remplacement du même mois)
-- Elle s'exécute avec les droits de la personne connectée (SECURITY INVOKER) : les règles par ligne de la migration 022
-- s'appliquent (saisie sur son parc ; loyer officiel réservé aux personnes habilitées). Une seule ligne refusée annule
-- tout l'import. Rien n'est supprimé. Le journal est écrit par les déclencheurs de la migration 022.

CREATE OR REPLACE FUNCTION loyers_importer(p jsonb) RETURNS jsonb
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE h jsonb; q jsonb; o jsonb; ids jsonb := '{}'::jsonb; nid bigint; n_h int := 0; n_p int := 0; n_o int := 0;
BEGIN
  IF role_courant() IS NULL THEN
    RAISE EXCEPTION 'Accès refusé.' USING ERRCODE = 'insufficient_privilege';
  END IF;
  IF jsonb_typeof(p) <> 'object' OR octet_length(p::text) > 5000000 THEN
    RAISE EXCEPTION 'Import : contenu invalide ou trop volumineux.' USING ERRCODE = 'check_violation';
  END IF;
  FOR h IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'hypotheses', '[]'::jsonb)) LOOP
    IF nullif(h ->> 'id', '') IS NOT NULL THEN
      nid := (h ->> 'id')::bigint;
      IF coalesce((h ->> 'modifier')::boolean, false) THEN
        UPDATE loyers_hypotheses SET libelle = h ->> 'libelle', type = h ->> 'type', periodicite = h ->> 'periodicite',
               terme = h ->> 'terme', decalage = (h ->> 'decalage')::int, mois_depart = h ->> 'mois_depart',
               taux_tva = (h ->> 'taux_tva')::numeric
         WHERE id = nid AND dossier = h ->> 'dossier';
        IF NOT FOUND THEN
          RAISE EXCEPTION 'Hypothèse « % » : modification refusée (droits ou hypothèse supprimée).', h ->> 'libelle' USING ERRCODE = 'insufficient_privilege';
        END IF;
        n_h := n_h + 1;
      ELSIF NOT EXISTS (SELECT 1 FROM loyers_hypotheses WHERE id = nid AND dossier = h ->> 'dossier') THEN
        RAISE EXCEPTION 'Hypothèse « % » introuvable.', h ->> 'libelle' USING ERRCODE = 'no_data_found';
      END IF;
    ELSE
      INSERT INTO loyers_hypotheses (dossier, libelle, type, periodicite, terme, decalage, mois_depart, taux_tva, commentaire)
      VALUES (h ->> 'dossier', h ->> 'libelle', h ->> 'type', h ->> 'periodicite', h ->> 'terme', (h ->> 'decalage')::int,
              h ->> 'mois_depart', (h ->> 'taux_tva')::numeric, 'Import Excel')
      RETURNING id INTO nid;
      n_h := n_h + 1;
    END IF;
    ids := ids || jsonb_build_object(h ->> 'cle', nid);
  END LOOP;
  FOR q IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'paliers', '[]'::jsonb)) LOOP
    IF NOT ids ? (q ->> 'cle_hyp') THEN
      RAISE EXCEPTION 'Montant daté sans hypothèse (%).', q ->> 'cle_hyp' USING ERRCODE = 'check_violation';
    END IF;
    INSERT INTO loyers_paliers (hypothese_id, mois_effet, montant_annuel, motif)
    VALUES ((ids ->> (q ->> 'cle_hyp'))::bigint, q ->> 'mois_effet', (q ->> 'montant_annuel')::bigint, coalesce(q ->> 'motif', ''))
    ON CONFLICT (hypothese_id, mois_effet) DO UPDATE SET montant_annuel = EXCLUDED.montant_annuel, motif = EXCLUDED.motif;
    n_p := n_p + 1;
  END LOOP;
  FOR o IN SELECT * FROM jsonb_array_elements(coalesce(p -> 'officiels', '[]'::jsonb)) LOOP
    IF NOT ids ? (o ->> 'cle_hyp') THEN
      RAISE EXCEPTION 'Loyer officiel sans hypothèse (%).', o ->> 'cle_hyp' USING ERRCODE = 'check_violation';
    END IF;
    IF NOT negocie_loyers() THEN
      RAISE EXCEPTION 'Seule une personne habilitée change le loyer officiel.' USING ERRCODE = 'insufficient_privilege';
    END IF;
    INSERT INTO loyers_officiel (dossier, hypothese_id, mois_effet, motif)
    VALUES (o ->> 'dossier', (ids ->> (o ->> 'cle_hyp'))::bigint, o ->> 'mois_effet', coalesce(nullif(o ->> 'motif', ''), 'Import Excel'))
    ON CONFLICT (dossier, mois_effet) DO UPDATE SET hypothese_id = EXCLUDED.hypothese_id, motif = EXCLUDED.motif;
    n_o := n_o + 1;
  END LOOP;
  RETURN jsonb_build_object('hypotheses', n_h, 'paliers', n_p, 'officiels', n_o);
END
$$;

REVOKE ALL ON FUNCTION loyers_importer(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION loyers_importer(jsonb) TO authenticated;
