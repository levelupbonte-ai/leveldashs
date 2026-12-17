-- "Je veux ce site" requests (20261224100000_site_requests.sql).
-- Runs in a transaction that always rolls back: synthetic accounts only.
DO $t$
DECLARE
  u_admin uuid := gen_random_uuid();  -- LevelUp staff
  u_a uuid := gen_random_uuid();      -- visitor A, confirmed
  u_b uuid := gen_random_uuid();      -- visitor B, confirmed
  u_n uuid := gen_random_uuid();      -- e-mail not confirmed
  id_a uuid; id_a2 uuid;
  j jsonb;
  n integer;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role, email_confirmed_at) VALUES
    (u_admin, 'sa@t.l', 'authenticated', 'authenticated', now()),
    (u_a, 'sra@t.l', 'authenticated', 'authenticated', now()),
    (u_b, 'srb@t.l', 'authenticated', 'authenticated', now()),
    (u_n, 'srn@t.l', 'authenticated', 'authenticated', null);
  INSERT INTO public.platform_admins (user_id) VALUES (u_admin);

  results := results || (CASE WHEN NOT has_function_privilege('anon', 'public.submit_site_request(text,text,text,text,text,text,text,text)', 'execute')
      AND NOT has_function_privilege('anon', 'public.admin_review_site_request(uuid,boolean,text)', 'execute')
      AND NOT has_table_privilege('anon', 'public.site_requests', 'select')
      AND NOT has_table_privilege('authenticated', 'public.site_requests', 'insert')
      AND NOT has_table_privilege('authenticated', 'public.site_requests', 'update')
    THEN 'ok' ELSE 'FAIL' END || ' grants: anon nothing, accounts cannot write the table');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- Unconfirmed e-mail cannot send.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_n, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.submit_site_request('travel', 'LevelFlight', 'showcase', 'rent', 'Biz N');
    results := results || 'FAIL unconfirmed e-mail sent a request'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' e-mail must be confirmed');
  END;

  -- A sends, then sends again for the same site: one pending row, updated.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  id_a := public.submit_site_request('travel', 'LevelFlight', 'showcase', 'rent', 'Biz A', '+15550001111', 'hello', 'en');
  id_a2 := public.submit_site_request('travel', 'LevelFlight', 'business', 'buy', 'Biz A');
  SELECT count(*) INTO n FROM public.site_requests;
  results := results || (CASE WHEN id_a = id_a2 AND n = 1
      AND (SELECT size || '/' || mode || '/' || status FROM public.site_requests WHERE id = id_a) = 'business/buy/pending'
    THEN 'ok' ELSE 'FAIL ' || n END || ' same site while pending: one request, updated');
  BEGIN
    PERFORM public.submit_site_request('Bad Slug!', 'X', 'showcase', 'rent', 'Biz A');
    results := results || 'FAIL bad slug accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' invalid site refused');
  END;
  BEGIN
    PERFORM public.submit_site_request('resto', 'Resto', 'showcase', 'lease', 'Biz A');
    results := results || 'FAIL bad mode accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' invalid mode refused');
  END;
  BEGIN
    PERFORM public.admin_review_site_request(id_a, true, 'x');
    results := results || 'FAIL account reviewed its own request'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' account cannot review');
  END;

  -- B cannot see A's request.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_b, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  SELECT count(*) INTO n FROM public.site_requests;
  results := results || (CASE WHEN n = 0 THEN 'ok' ELSE 'FAIL ' || n END || ' B sees no request of A');
  BEGIN
    UPDATE public.site_requests SET status = 'accepted' WHERE id = id_a;
    GET DIAGNOSTICS n = ROW_COUNT;
    results := results || (CASE WHEN n = 0 THEN 'ok' ELSE 'FAIL' END || ' B cannot change A''s request');
  EXCEPTION WHEN OTHERS THEN
    results := results || ('ok B cannot change A''s request (' || SQLSTATE || ')');
  END;

  -- Staff without aal2 cannot decide; with aal2 accepts once.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_review_site_request(id_a, true, 'ok');
    results := results || 'FAIL staff without aal2 decided'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' staff needs aal2');
  END;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  j := public.admin_list_site_requests();
  results := results || (CASE WHEN EXISTS (SELECT 1 FROM jsonb_array_elements(j) e WHERE (e ->> 'id')::uuid = id_a AND e ->> 'email' = 'sra@t.l')
    THEN 'ok' ELSE 'FAIL' END || ' staff lists the request with the e-mail');
  j := public.admin_review_site_request(id_a, true, 'We call you tomorrow.');
  results := results || (CASE WHEN j ->> 'status' = 'accepted' AND j ->> 'email' = 'sra@t.l' AND j ->> 'reply' = 'We call you tomorrow.'
      AND j ->> 'mode' = 'buy'
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' staff accepts, gets what the e-mail needs');
  BEGIN
    PERFORM public.admin_review_site_request(id_a, false);
    results := results || 'FAIL reviewed twice'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT409' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' a decision is final');
  END;

  -- A sees the answer; a new request for the same site is possible again.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN (SELECT status || ':' || reply FROM public.site_requests WHERE id = id_a) = 'accepted:We call you tomorrow.'
    THEN 'ok' ELSE 'FAIL' END || ' A reads the answer');
  id_a2 := public.submit_site_request('travel', 'LevelFlight', 'showcase', 'rent', 'Biz A');
  results := results || (CASE WHEN id_a2 <> id_a THEN 'ok' ELSE 'FAIL' END || ' after an answer, a new request is a new row');

  EXECUTE 'RESET ROLE';
  results := results || (CASE WHEN EXISTS (SELECT 1 FROM public.hq_audit_log WHERE action = 'site_request.accepted' AND target_id = id_a::text)
    THEN 'ok' ELSE 'FAIL' END || ' decision logged in HQ audit');

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'site_requests: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
