-- "Today" for one website (migration site_today). Always rolls back; the
-- exception message is the report and must show `0 failed`.
SET LOCAL statement_timeout = '30s';
DO $$
DECLARE
  u_a uuid := gen_random_uuid();   -- owner of org A
  u_v uuid := gen_random_uuid();   -- viewer of org A
  u_b uuid := gen_random_uuid();   -- owner of org B
  org_a uuid; org_b uuid; ws_a text; ws_b text; c1 uuid; c2 uuid; conv uuid;
  d_a date := (now() at time zone 'America/Los_Angeles')::date;   -- site A's day
  j jsonb; s text;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role) VALUES
    (u_a, 'a@t.l', 'authenticated', 'authenticated'), (u_v, 'v@t.l', 'authenticated', 'authenticated'),
    (u_b, 'b@t.l', 'authenticated', 'authenticated');
  INSERT INTO public.organizations (name, slug) VALUES ('Org A', 'zz-today-a') RETURNING id INTO org_a;
  INSERT INTO public.organizations (name, slug) VALUES ('Org B', 'zz-today-b') RETURNING id INTO org_b;
  INSERT INTO public.organization_members VALUES (org_a, u_a, 'owner'), (org_a, u_v, 'viewer'), (org_b, u_b, 'owner');
  INSERT INTO public.websites (organization_id, name, status, settings)
    VALUES (org_a, 'Site A', 'active', '{"timezone": "America/Los_Angeles"}') RETURNING id INTO ws_a;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_b, 'Site B', 'active') RETURNING id INTO ws_b;

  -- Site A's day: 3 appointments (one cancelled), one to confirm tomorrow.
  INSERT INTO public.appointments (website_id, organization_id, ticket_code, customer_name, service_name, appointment_date, appointment_time, status) VALUES
    (ws_a, org_a, 'ZT-1', 'Late Client', 'Cut', d_a, '15:30', 'confirmed'),
    (ws_a, org_a, 'ZT-2', 'Early Client', 'Beard', d_a, '09:00', 'pending'),
    (ws_a, org_a, 'ZT-3', 'Gone Client', 'Cut', d_a, '11:00', 'cancelled'),
    (ws_a, org_a, 'ZT-4', 'Tomorrow Client', 'Cut', d_a + 1, '10:00', 'pending'),
    (ws_b, org_b, 'ZT-5', 'B Client', 'Cut', d_a, '10:00', 'confirmed');
  INSERT INTO public.form_submissions (website_id, organization_id, form_type, ticket_code, name, status) VALUES
    (ws_a, org_a, 'contact', 'ZF-1', 'One', 'new'),
    (ws_a, org_a, 'quote', 'ZF-2', 'Two', 'new'),
    (ws_a, org_a, 'contact', 'ZF-3', 'Done', 'closed'),
    (ws_a, org_a, 'contact', 'ZF-4', 'Spam', 'spam');
  INSERT INTO public.waitlist_entries (website_id, organization_id, ticket_code, customer_name, position, status) VALUES
    (ws_a, org_a, 'ZW-1', 'Waiting', 1, 'waiting'), (ws_a, org_a, 'ZW-2', 'Served', 2, 'served');
  -- Two members: one waits for an answer, one was answered.
  INSERT INTO public.portal_customers (website_id, organization_id, email, source) VALUES (ws_a, org_a, 'm1@t.l', 'invite') RETURNING id INTO c1;
  INSERT INTO public.portal_customers (website_id, organization_id, email, source) VALUES (ws_a, org_a, 'm2@t.l', 'invite') RETURNING id INTO c2;
  INSERT INTO public.portal_messages (website_id, organization_id, customer_id, sender, body, created_at) VALUES
    (ws_a, org_a, c1, 'owner', 'Hello', now() - interval '2 hours'),
    (ws_a, org_a, c1, 'customer', 'Question?', now() - interval '1 hour'),
    (ws_a, org_a, c2, 'customer', 'Thanks', now() - interval '3 hours'),
    (ws_a, org_a, c2, 'owner', 'Welcome', now() - interval '2 hours');
  INSERT INTO public.site_payments (website_id, organization_id, provider, livemode, provider_event_id, provider_session_id, status, amount, currency, occurred_at, paid_at) VALUES
    (ws_a, org_a, 'other', true, 'zz_ev_1', 'zz_s_1', 'paid', 2500, 'usd', now(), now()),
    (ws_a, org_a, 'other', false, 'zz_ev_2', 'zz_s_2', 'paid', 9900, 'usd', now(), now()),
    (ws_a, org_a, 'other', true, 'zz_ev_3', 'zz_s_3', 'paid', 1000, 'usd', now() - interval '7 days 1 minute', now() - interval '7 days 1 minute');
  INSERT INTO public.chat_conversations (organization_id, website_id, kind) VALUES (org_a, ws_a, 'visitor') RETURNING id INTO conv;
  INSERT INTO private.dona_conversations (conversation_id, website_id, visitor_hash, turns) VALUES
    (conv, ws_a, repeat('ab', 32), 4);

  -- Owner of A.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  j := public.site_today(ws_a);
  results := results || (CASE WHEN j ->> 'timezone' = 'America/Los_Angeles' AND (j ->> 'date')::date = d_a THEN 'ok' ELSE 'FAIL' END || ' day follows the site time zone');
  results := results || (CASE WHEN jsonb_array_length(j -> 'agenda') = 2 THEN 'ok' ELSE 'FAIL' END || ' agenda: today only, cancelled left out');
  results := results || (CASE WHEN j -> 'agenda' -> 0 ->> 'customer_name' = 'Early Client' THEN 'ok' ELSE 'FAIL' END || ' agenda: earliest first');
  results := results || (CASE WHEN (j #>> '{todo,requests,new}')::int = 2 AND jsonb_array_length(j #> '{todo,requests,by_type}') = 2 THEN 'ok' ELSE 'FAIL' END || ' new requests counted by type, spam and closed left out');
  results := results || (CASE WHEN (j #>> '{todo,bookings_to_confirm,count}')::int = 2 AND (j #>> '{todo,bookings_to_confirm,next_date}')::date = d_a THEN 'ok' ELSE 'FAIL' END || ' bookings to confirm, next one first');
  results := results || (CASE WHEN (j #>> '{todo,waitlist,waiting}')::int = 1 THEN 'ok' ELSE 'FAIL' END || ' walk-ins waiting');
  results := results || (CASE WHEN (j #>> '{todo,member_messages,waiting}')::int = 1 THEN 'ok' ELSE 'FAIL' END || ' members waiting for an answer: last message theirs only');
  results := results || (CASE WHEN (j #>> '{numbers,paid_today,0,amount}')::bigint = 2500 THEN 'ok' ELSE 'FAIL' END || ' paid today: live payments only');
  results := results || (CASE WHEN (j #>> '{numbers,paid_same_time_last_week,0,amount}')::bigint = 1000 THEN 'ok' ELSE 'FAIL' END || ' same time last week');
  results := results || (CASE WHEN (j #>> '{numbers,bookings_today}')::int = 2 AND (j #>> '{numbers,waitlist_served_today}')::int = 1 THEN 'ok' ELSE 'FAIL' END || ' day in numbers');
  results := results || (CASE WHEN (j #>> '{dona,conversations}')::int = 1 AND (j #>> '{dona,turns}')::int = 4 THEN 'ok' ELSE 'FAIL' END || ' Dona today');
  results := results || (CASE WHEN NOT (j::text LIKE '%B Client%') THEN 'ok' ELSE 'FAIL' END || ' nothing from another client');

  -- Viewer of A: same day, but no member messages (member inbox needs an editor).
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_v, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  j := public.site_today(ws_a);
  results := results || (CASE WHEN jsonb_array_length(j -> 'agenda') = 2 AND j #> '{todo,member_messages}' = 'null'::jsonb THEN 'ok' ELSE 'FAIL' END || ' viewer: agenda yes, member messages no');

  -- Owner of B: refused on A; own site uses the default zone.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_b, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.site_today(ws_a);
    results := results || 'FAIL another client reads site A'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL' END || ' another client is refused');
  END;
  BEGIN
    PERFORM private.site_today_dona(ws_a, now() - interval '1 day', now() + interval '1 day');
    s := (private.site_today_dona(ws_a, now() - interval '1 day', now() + interval '1 day'))::text;
    results := results || (CASE WHEN s IS NULL THEN 'ok' ELSE 'FAIL' END || ' Dona counters hidden from another client');
  END;
  j := public.site_today(ws_b);
  results := results || (CASE WHEN j ->> 'timezone' = 'America/Toronto' AND jsonb_array_length(j -> 'agenda') <= 1 THEN 'ok' ELSE 'FAIL' END || ' default zone America/Toronto');

  -- Not signed in.
  PERFORM set_config('request.jwt.claims', '{}', true);
  BEGIN
    PERFORM public.site_today(ws_a);
    results := results || 'FAIL anonymous call answered'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || 'ok anonymous call refused'::text;
  END;

  -- A bad time zone falls back; a suspended client still reads its day, without the member inbox.
  EXECUTE 'RESET ROLE';
  UPDATE public.websites SET settings = '{"timezone": "Mars/Olympus"}' WHERE id = ws_a;
  UPDATE public.organizations SET status = 'suspended' WHERE id = org_a;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_a, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  EXECUTE 'SET LOCAL ROLE authenticated';
  j := public.site_today(ws_a);
  results := results || (CASE WHEN j ->> 'timezone' = 'America/Toronto' THEN 'ok' ELSE 'FAIL' END || ' unknown time zone falls back');
  results := results || (CASE WHEN j #> '{todo,member_messages}' = 'null'::jsonb THEN 'ok' ELSE 'FAIL' END || ' suspended: reads the day, no member inbox');
  EXECUTE 'RESET ROLE';

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r LIKE 'FAIL%';
  RAISE EXCEPTION E'site_today: % failed\n%', failed, array_to_string(results, E'\n');
END
$$;
