-- Meta Pixel (20261225100000_meta_pixel.sql).
-- Runs in a transaction that always rolls back: synthetic accounts only.
DO $t$
DECLARE
  u_owner uuid := gen_random_uuid();   -- owner of org A
  u_editor uuid := gen_random_uuid();  -- editor of org A
  u_other uuid := gen_random_uuid();   -- owner of org B
  org_a uuid; org_b uuid;
  ws_a text; ws_b text;
  j jsonb;
  v text;
  n integer;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role, email_confirmed_at) VALUES
    (u_owner, 'mpo@t.l', 'authenticated', 'authenticated', now()),
    (u_editor, 'mpe@t.l', 'authenticated', 'authenticated', now()),
    (u_other, 'mpx@t.l', 'authenticated', 'authenticated', now());
  INSERT INTO public.organizations (name, slug) VALUES ('Zz Pixel A', 'zz-pixel-a') RETURNING id INTO org_a;
  INSERT INTO public.organizations (name, slug) VALUES ('Zz Pixel B', 'zz-pixel-b') RETURNING id INTO org_b;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_a, 'Pixel A', 'active') RETURNING id INTO ws_a;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_b, 'Pixel B', 'active') RETURNING id INTO ws_b;
  INSERT INTO public.organization_members VALUES (org_a, u_owner, 'owner'), (org_a, u_editor, 'editor'), (org_b, u_other, 'owner');
  INSERT INTO public.organization_billing (organization_id, plan_key) VALUES (org_a, 'starter'), (org_b, 'pro');

  results := results || (CASE WHEN (SELECT (limits ->> 'meta_pixel')::int FROM public.plans WHERE key = 'pro') = 1
      AND (SELECT (limits ->> 'meta_pixel')::int FROM public.plans WHERE key = 'business') = 1
      AND (SELECT (limits ->> 'meta_pixel')::int FROM public.plans WHERE key = 'starter') = 0
      AND (SELECT (limits ->> 'meta_pixel')::int FROM public.plans WHERE key = 'free') = 0
    THEN 'ok' ELSE 'FAIL' END || ' plans: Pro and Premium only');
  results := results || (CASE WHEN NOT has_function_privilege('anon', 'public.set_site_meta_pixel(text,text,boolean)', 'execute')
      AND NOT has_function_privilege('anon', 'public.meta_pixel_allowed(text)', 'execute')
      AND has_function_privilege('anon', 'public.get_site_meta_pixel(text)', 'execute')
      AND NOT has_table_privilege('anon', 'public.site_meta_pixels', 'select')
      AND NOT has_table_privilege('authenticated', 'public.site_meta_pixels', 'insert')
      AND NOT has_table_privilege('authenticated', 'public.site_meta_pixels', 'update')
      AND NOT has_table_privilege('authenticated', 'public.site_meta_pixels', 'delete')
    THEN 'ok' ELSE 'FAIL' END || ' grants: writes only through the function');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- Essential: locked.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_owner, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN public.meta_pixel_allowed(ws_a) = false THEN 'ok' ELSE 'FAIL' END || ' Essential: not allowed');
  BEGIN
    PERFORM public.set_site_meta_pixel(ws_a, '1234567890123');
    results := results || 'FAIL Essential saved a pixel'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT402' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' Essential: refused (plan)');
  END;

  -- Upgrade to Pro (as the database itself would after payment).
  EXECUTE 'RESET ROLE';
  UPDATE public.organization_billing SET plan_key = 'pro' WHERE organization_id = org_a;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_owner, 'aal', 'aal1', 'role', 'authenticated')::text, true);

  BEGIN
    PERFORM public.set_site_meta_pixel(ws_a, '12345<script>');
    results := results || 'FAIL bad pixel id accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' invalid ID refused');
  END;
  BEGIN
    PERFORM public.set_site_meta_pixel(ws_a, '123');
    results := results || 'FAIL short pixel id accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' too short refused');
  END;
  j := public.set_site_meta_pixel(ws_a, ' 1234567890123 ');
  results := results || (CASE WHEN j ->> 'pixel_id' = '1234567890123' AND (j ->> 'enabled')::boolean
    THEN 'ok' ELSE 'FAIL ' || coalesce(j::text, 'null') END || ' Pro owner saves (spaces trimmed)');
  results := results || (CASE WHEN public.get_site_meta_pixel(ws_a) = '1234567890123' THEN 'ok' ELSE 'FAIL' END || ' tag gets the ID');

  -- Editor cannot change it; reads it.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_editor, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.set_site_meta_pixel(ws_a, '9999999999');
    results := results || 'FAIL editor changed the pixel'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' editor cannot change');
  END;
  SELECT count(*) INTO n FROM public.site_meta_pixels WHERE website_id = ws_a;
  results := results || (CASE WHEN n = 1 THEN 'ok' ELSE 'FAIL ' || n END || ' editor reads it');

  -- Other client: no read, no write.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_other, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  SELECT count(*) INTO n FROM public.site_meta_pixels;
  results := results || (CASE WHEN n = 0 THEN 'ok' ELSE 'FAIL ' || n END || ' B sees no pixel of A');
  BEGIN
    PERFORM public.set_site_meta_pixel(ws_a, '9999999999');
    results := results || 'FAIL B changed A''s pixel'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' B cannot change A''s pixel');
  END;
  BEGIN
    PERFORM public.meta_pixel_allowed(ws_a);
    results := results || 'FAIL B read A''s plan'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' B cannot read A''s plan');
  END;

  -- Switch off, then on again.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_owner, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  PERFORM public.set_site_meta_pixel(ws_a, '1234567890123', false);
  results := results || (CASE WHEN public.get_site_meta_pixel(ws_a) IS NULL THEN 'ok' ELSE 'FAIL' END || ' switched off: tag gets nothing');
  PERFORM public.set_site_meta_pixel(ws_a, '1234567890123', true);

  -- Downgrade stops it, keeps the saved ID.
  EXECUTE 'RESET ROLE';
  UPDATE public.organization_billing SET plan_key = 'starter' WHERE organization_id = org_a;
  EXECUTE 'SET LOCAL ROLE anon';
  PERFORM set_config('request.jwt.claims', '{"role":"anon"}', true);
  results := results || (CASE WHEN public.get_site_meta_pixel(ws_a) IS NULL THEN 'ok' ELSE 'FAIL' END || ' downgrade: tag gets nothing');
  results := results || (CASE WHEN public.get_site_meta_pixel('bad id') IS NULL THEN 'ok' ELSE 'FAIL' END || ' bad website id: nothing');
  EXECUTE 'RESET ROLE';
  results := results || (CASE WHEN (SELECT pixel_id FROM public.site_meta_pixels WHERE website_id = ws_a) = '1234567890123'
    THEN 'ok' ELSE 'FAIL' END || ' downgrade keeps the saved ID');

  -- Suspended organization: nothing.
  UPDATE public.organization_billing SET plan_key = 'pro' WHERE organization_id = org_a;
  UPDATE public.organizations SET status = 'suspended' WHERE id = org_a;
  results := results || (CASE WHEN public.get_site_meta_pixel(ws_a) IS NULL THEN 'ok' ELSE 'FAIL' END || ' suspended client: tag gets nothing');

  -- Empty ID removes it.
  UPDATE public.organizations SET status = 'active' WHERE id = org_a;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_owner, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  PERFORM public.set_site_meta_pixel(ws_a, '');
  EXECUTE 'RESET ROLE';
  results := results || (CASE WHEN NOT EXISTS (SELECT 1 FROM public.site_meta_pixels WHERE website_id = ws_a)
    THEN 'ok' ELSE 'FAIL' END || ' empty ID removes the pixel');

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'meta_pixel: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
