-- Dona's brain level per website (20261220100000_dona_levels.sql).
-- Runs in a transaction that always rolls back: synthetic orgs only.
DO $t$
DECLARE
  u_e uuid := gen_random_uuid();  -- owner, Essential
  u_ev uuid := gen_random_uuid(); -- viewer, Essential
  u_p uuid := gen_random_uuid();  -- owner, Pro
  u_m uuid := gen_random_uuid();  -- owner, Premium
  u_f uuid := gen_random_uuid();  -- owner, Free
  org_e uuid; org_p uuid; org_m uuid; org_f uuid;
  ws_e text; ws_p text; ws_m text; ws_f text;
  j jsonb;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role) VALUES
    (u_e, 'e@t.l', 'authenticated', 'authenticated'), (u_ev, 'ev@t.l', 'authenticated', 'authenticated'),
    (u_p, 'p@t.l', 'authenticated', 'authenticated'), (u_m, 'm@t.l', 'authenticated', 'authenticated'),
    (u_f, 'f@t.l', 'authenticated', 'authenticated');
  INSERT INTO public.organizations (name, slug) VALUES ('E', 'zz-lvl-e') RETURNING id INTO org_e;
  INSERT INTO public.organizations (name, slug) VALUES ('P', 'zz-lvl-p') RETURNING id INTO org_p;
  INSERT INTO public.organizations (name, slug) VALUES ('M', 'zz-lvl-m') RETURNING id INTO org_m;
  INSERT INTO public.organizations (name, slug) VALUES ('F', 'zz-lvl-f') RETURNING id INTO org_f;
  INSERT INTO public.organization_members VALUES
    (org_e, u_e, 'owner'), (org_e, u_ev, 'viewer'), (org_p, u_p, 'owner'), (org_m, u_m, 'owner'), (org_f, u_f, 'owner');
  INSERT INTO public.organization_billing (organization_id, plan_key) VALUES
    (org_e, 'starter'), (org_p, 'pro'), (org_m, 'business'), (org_f, 'free');
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_e, 'E', 'active') RETURNING id INTO ws_e;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_p, 'P', 'active') RETURNING id INTO ws_p;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_m, 'M', 'active') RETURNING id INTO ws_m;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_f, 'F', 'active') RETURNING id INTO ws_f;

  results := results || (CASE WHEN (SELECT (limits ->> 'dona_level_max')::int FROM public.plans WHERE key = 'free') = 0
      AND (SELECT (limits ->> 'dona_level_max')::int FROM public.plans WHERE key = 'starter') = 1
      AND (SELECT (limits ->> 'dona_level_max')::int FROM public.plans WHERE key = 'pro') = 2
      AND (SELECT (limits ->> 'dona_level_max')::int FROM public.plans WHERE key = 'business') = 3
    THEN 'ok' ELSE 'FAIL' END || ' plan maximum: Free 0, Essential 1, Pro 2, Premium 3');
  results := results || (CASE WHEN private.dona_level(ws_e) = 'fast' THEN 'ok' ELSE 'FAIL' END || ' no settings yet: fast');
  results := results || (CASE WHEN NOT has_function_privilege('anon', 'public.dona_set_level(text,text)', 'execute')
    THEN 'ok' ELSE 'FAIL' END || ' visitors (anon) cannot change a level');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- Essential owner
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_e, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  j := public.dona_set_level(ws_e, 'fast');
  results := results || (CASE WHEN j ->> 'level' = 'fast' AND (j ->> 'level_max')::int = 1 AND j #>> '{settings,ai_level}' = 'fast'
    THEN 'ok' ELSE 'FAIL' END || ' Essential: fast saved, maximum 1');
  BEGIN
    PERFORM public.dona_set_level(ws_e, 'balanced');
    results := results || 'FAIL Essential got balanced'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT402' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' Essential: balanced refused (plan)');
  END;
  BEGIN
    PERFORM public.dona_set_level(ws_e, 'ultra');
    results := results || 'FAIL unknown level accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' unknown level refused');
  END;

  -- Essential viewer
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_ev, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.dona_set_level(ws_e, 'fast');
    results := results || 'FAIL viewer changed the level'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' viewer refused');
  END;
  j := public.dona_get_settings(ws_e);
  results := results || (CASE WHEN j ->> 'level' = 'fast' THEN 'ok' ELSE 'FAIL' END || ' viewer reads the level');

  -- Pro owner
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_p, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  j := public.dona_set_level(ws_p, 'balanced');
  results := results || (CASE WHEN j ->> 'level' = 'balanced' AND (j ->> 'level_max')::int = 2 THEN 'ok' ELSE 'FAIL' END || ' Pro: balanced saved');
  BEGIN
    PERFORM public.dona_set_level(ws_p, 'expert');
    results := results || 'FAIL Pro got expert'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT402' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' Pro: expert refused (plan)');
  END;
  BEGIN
    PERFORM public.dona_set_level(ws_m, 'fast');
    results := results || 'FAIL another client changed site M'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' another client refused');
  END;

  -- Premium owner
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_m, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  j := public.dona_set_level(ws_m, 'expert');
  results := results || (CASE WHEN j ->> 'level' = 'expert' AND (j ->> 'level_max')::int = 3 THEN 'ok' ELSE 'FAIL' END || ' Premium: expert saved');

  -- Free owner
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_f, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.dona_set_level(ws_f, 'fast');
    results := results || 'FAIL Free got a level'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT402' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' Free: no level (Dona not included)');
  END;

  -- Not signed in
  PERFORM set_config('request.jwt.claims', '{}', true);
  BEGIN
    PERFORM public.dona_set_level(ws_m, 'fast');
    results := results || 'FAIL anonymous call changed a level'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' not signed in refused');
  END;

  EXECUTE 'RESET ROLE';

  -- Downgrade: Premium -> Pro -> Essential lowers the level on its own, the choice is kept.
  UPDATE public.organization_billing SET plan_key = 'pro' WHERE organization_id = org_m;
  results := results || (CASE WHEN private.dona_level(ws_m) = 'balanced' THEN 'ok' ELSE 'FAIL' END || ' downgrade to Pro: expert becomes balanced');
  UPDATE public.organization_billing SET plan_key = 'starter' WHERE organization_id = org_m;
  results := results || (CASE WHEN private.dona_level(ws_m) = 'fast'
      AND (SELECT ai_level FROM public.dona_settings WHERE website_id = ws_m) = 'expert'
    THEN 'ok' ELSE 'FAIL' END || ' downgrade to Essential: fast, choice kept for later');
  UPDATE public.organization_billing SET plan_key = 'business' WHERE organization_id = org_m;
  results := results || (CASE WHEN private.dona_level(ws_m) = 'expert' THEN 'ok' ELSE 'FAIL' END || ' back to Premium: expert again');

  -- Custom allowance on a Free site: fast only.
  INSERT INTO private.dona_allowance (website_id, conversations_month) VALUES (ws_f, 50);
  results := results || (CASE WHEN private.dona_level_max(ws_f) = 1 AND private.dona_level(ws_f) = 'fast'
    THEN 'ok' ELSE 'FAIL' END || ' custom allowance without plan level: fast');

  -- Suspended client: read-only.
  UPDATE public.organizations SET status = 'suspended' WHERE id = org_p;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_p, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.dona_set_level(ws_p, 'fast');
    results := results || 'FAIL suspended client changed the level'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' suspended client refused');
  END;
  EXECUTE 'RESET ROLE';

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'dona_levels: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
