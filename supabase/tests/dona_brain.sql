-- Dona's brain (levelup_dona_contexts / levelup_dona_rules): public read through
-- levelup_dona_brain() only, inactive rows hidden, no direct table access for anon.
-- Always ends with RAISE EXCEPTION: nothing is committed.
DO $$
DECLARE j jsonb; results text[] := '{}'; fails int := 0;
BEGIN
  j := public.levelup_dona_brain();
  results := results || (CASE WHEN j ? 'contexts' AND j ? 'rules' THEN 'PASS' ELSE 'FAIL' END || ' shape');
  results := results || (CASE WHEN j->'contexts' ? 'pricing' AND j->'contexts'->'pricing'->>'prompt_en' LIKE '%{what}%' THEN 'PASS' ELSE 'FAIL' END || ' pricing context seeded');
  results := results || (CASE WHEN jsonb_array_length(j->'rules') >= 3 THEN 'PASS' ELSE 'FAIL' END || ' rules seeded');
  UPDATE public.levelup_dona_rules SET active = false WHERE key = 'ask_first';
  results := results || (CASE WHEN NOT (public.levelup_dona_brain()->'rules') @> to_jsonb(array[(SELECT rule FROM public.levelup_dona_rules WHERE key = 'ask_first')]) THEN 'PASS' ELSE 'FAIL' END || ' inactive rule hidden');
  results := results || (CASE WHEN NOT has_table_privilege('anon', 'public.levelup_dona_rules', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.levelup_dona_contexts', 'SELECT') THEN 'PASS' ELSE 'FAIL' END || ' no anon table read');
  results := results || (CASE WHEN has_function_privilege('anon', 'public.levelup_dona_brain()', 'EXECUTE') THEN 'PASS' ELSE 'FAIL' END || ' anon can read the brain');
  SELECT count(*) INTO fails FROM unnest(results) r WHERE r LIKE 'FAIL%';
  RAISE EXCEPTION E'dona_brain: % failed\n%', fails, array_to_string(results, E'\n');
END $$;
