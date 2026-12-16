-- Suspended clients are read-only and their sites stop taking new signups
-- (migration suspended_clients_read_only). Always rolls back; the exception
-- message is the report and must show `0 failed`.
SET LOCAL statement_timeout = '30s';
DO $$
DECLARE
  u_a uuid := gen_random_uuid();   -- owner of org A
  u_b uuid := gen_random_uuid();   -- owner of org B (never suspended)
  u_p uuid := gen_random_uuid();   -- LevelUp staff
  org_a uuid; org_b uuid; ws_a text; ws_b text;
  key_a text := 'lu_test_' || repeat('a1', 24);
  key_b text := 'lu_test_' || repeat('b2', 24);
  b boolean; s text; j jsonb;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role) VALUES
    (u_a, 'a@t.l', 'authenticated', 'authenticated'), (u_b, 'b@t.l', 'authenticated', 'authenticated'),
    (u_p, 'p@t.l', 'authenticated', 'authenticated');
  INSERT INTO public.platform_admins (user_id) VALUES (u_p);
  INSERT INTO public.organizations (name, slug) VALUES ('Org A', 'zz-suspend-a') RETURNING id INTO org_a;
  INSERT INTO public.organizations (name, slug) VALUES ('Org B', 'zz-suspend-b') RETURNING id INTO org_b;
  INSERT INTO public.organization_members VALUES (org_a, u_a, 'owner'), (org_b, u_b, 'owner');
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_a, 'Site A', 'active') RETURNING id INTO ws_a;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_b, 'Site B', 'active') RETURNING id INTO ws_b;
  INSERT INTO public.site_api_keys (website_id, organization_id, name, prefix, key_hint, key_hash, scopes) VALUES
    (ws_a, org_a, 'A', 'lu_test_', 'a1a1', encode(extensions.digest(key_a, 'sha256'), 'hex'), ARRAY['payments:write']),
    (ws_b, org_b, 'B', 'lu_test_', 'b2b2', encode(extensions.digest(key_b, 'sha256'), 'hex'), ARRAY['payments:write']);

  -- Active: the owner can act, signups are open.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN private.has_org_role(org_a, 'editor') THEN 'ok' ELSE 'FAIL' END || ' active owner can edit');
  results := results || (CASE WHEN private.chat_role(org_a) = 'owner' THEN 'ok' ELSE 'FAIL' END || ' active owner can chat');
  results := results || (CASE WHEN (public.site_signups_open(key_a) ->> 'open')::boolean THEN 'ok' ELSE 'FAIL' END || ' active site takes signups');

  -- Suspended (as HQ > Clients > Suspend does).
  UPDATE public.organizations SET status = 'suspended' WHERE id = org_a;
  results := results || (CASE WHEN private.has_org_role(org_a, 'viewer') THEN 'ok' ELSE 'FAIL' END || ' suspended owner still reads');
  results := results || (CASE WHEN NOT private.has_org_role(org_a, 'editor') AND NOT private.has_org_role(org_a, 'owner') THEN 'ok' ELSE 'FAIL' END || ' suspended owner cannot edit');
  results := results || (CASE WHEN private.chat_role(org_a) IS NULL THEN 'ok' ELSE 'FAIL' END || ' suspended owner cannot chat');
  results := results || (CASE WHEN public.org_access_state(org_a) = 'suspended' THEN 'ok' ELSE 'FAIL' END || ' dashboard gate says suspended');
  BEGIN
    PERFORM private.engage_site(ws_a, 'editor');
    results := results || 'FAIL suspended owner changes the site'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || 'ok suspended owner cannot change the site'::text;
  END;
  BEGIN
    PERFORM private.assert_org_unlocked(org_a);
    results := results || 'FAIL suspended owner sends e-mail campaigns'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLERRM = 'organization suspended' THEN 'ok' ELSE 'FAIL' END || ' suspended owner cannot send e-mail campaigns');
  END;
  results := results || (CASE WHEN NOT (public.site_signups_open(key_a) ->> 'open')::boolean THEN 'ok' ELSE 'FAIL' END || ' suspended site closes signups');
  results := results || (CASE WHEN (public.site_signups_open(key_b) ->> 'open')::boolean THEN 'ok' ELSE 'FAIL' END || ' other client unaffected');

  -- Another client's owner is unaffected.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_b, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN private.has_org_role(org_b, 'editor') AND NOT private.has_org_role(org_a, 'viewer') THEN 'ok' ELSE 'FAIL' END || ' other owner keeps own access only');

  -- LevelUp staff (second factor) are never locked.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_p, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN private.has_org_role(org_a, 'editor') THEN 'ok' ELSE 'FAIL' END || ' staff can still act');
  BEGIN
    PERFORM private.assert_org_unlocked(org_a);
    results := results || 'ok staff not blocked by suspension'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || 'FAIL staff blocked by suspension'::text;
  END;

  -- A bad key is refused.
  BEGIN
    PERFORM public.site_signups_open('lu_test_' || repeat('ff', 24));
    results := results || 'FAIL unknown key answered'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || 'ok unknown key refused'::text;
  END;

  -- Reactivated: everything back.
  UPDATE public.organizations SET status = 'active' WHERE id = org_a;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN private.has_org_role(org_a, 'editor') AND private.chat_role(org_a) = 'owner'
    AND (public.site_signups_open(key_a) ->> 'open')::boolean THEN 'ok' ELSE 'FAIL' END || ' reactivated client back to normal');

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r LIKE 'FAIL%';
  RAISE EXCEPTION E'suspended_clients: % failed\n%', failed, array_to_string(results, E'\n');
END
$$;
