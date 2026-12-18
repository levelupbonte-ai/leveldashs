-- Site rental (20261221100000_site_rentals.sql, sizes from 20261222100000).
-- Runs in a transaction that always rolls back: synthetic orgs only.
DO $t$
DECLARE
  u_admin uuid := gen_random_uuid();  -- LevelUp staff (aal2)
  u_r uuid := gen_random_uuid();      -- owner, renter on Essential
  u_rv uuid := gen_random_uuid();     -- viewer, renter
  u_o uuid := gen_random_uuid();      -- owner, other client
  org_r uuid; org_o uuid; ws_r text; ws_o text;
  j jsonb;
  results text[] := '{}';
  failed integer;
  i integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role) VALUES
    (u_admin, 'a@t.l', 'authenticated', 'authenticated'), (u_r, 'r@t.l', 'authenticated', 'authenticated'),
    (u_rv, 'rv@t.l', 'authenticated', 'authenticated'), (u_o, 'o@t.l', 'authenticated', 'authenticated');
  INSERT INTO public.platform_admins (user_id) VALUES (u_admin);
  INSERT INTO public.organizations (name, slug) VALUES ('R', 'zz-rent-r') RETURNING id INTO org_r;
  INSERT INTO public.organizations (name, slug) VALUES ('O', 'zz-rent-o') RETURNING id INTO org_o;
  INSERT INTO public.organization_members VALUES (org_r, u_r, 'owner'), (org_r, u_rv, 'viewer'), (org_o, u_o, 'owner');
  INSERT INTO public.organization_billing (organization_id, plan_key) VALUES (org_r, 'starter'), (org_o, 'starter');
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_r, 'R', 'active') RETURNING id INTO ws_r;
  INSERT INTO public.websites (organization_id, name, status) VALUES (org_o, 'O', 'active') RETURNING id INTO ws_o;

  results := results || (CASE WHEN private.dona_monthly_limit(ws_r) = 100 AND private.dona_level_max(ws_r) = 1
    THEN 'ok' ELSE 'FAIL' END || ' Essential without rental: Dona 100, fast');
  results := results || (CASE WHEN NOT has_function_privilege('anon', 'public.rental_status(uuid)', 'execute')
      AND NOT has_function_privilege('anon', 'public.admin_set_rental(uuid,date,text,integer,integer,integer,integer)', 'execute')
      AND NOT has_table_privilege('anon', 'public.organization_rentals', 'select')
      AND NOT has_table_privilege('authenticated', 'public.organization_rentals', 'insert')
    THEN 'ok' ELSE 'FAIL' END || ' grants: anon nothing, members cannot write the table');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- A client cannot put itself in or out of rental.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_r, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_set_rental(org_r, current_date, 'showcase');
    results := results || 'FAIL client set its own rental'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' client cannot set a rental');
  END;
  results := results || (CASE WHEN public.rental_status(org_r) IS NULL THEN 'ok' ELSE 'FAIL' END || ' not renting: status is null');

  -- Staff without the second factor.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal1', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_set_rental(org_r, current_date, 'showcase');
    results := results || 'FAIL staff without aal2 set a rental'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' staff needs aal2');
  END;

  -- Staff starts the rental 3 months ago.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_set_rental(org_r, current_date, 'showcase', null, null, 12, 24);
    results := results || 'FAIL min above months to own accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' minimum cannot exceed months to own');
  END;
  -- Explicit 24 months / 12 minimum at 20 $ (the defaults are 15 / 0 since
  -- 20261226100000_three_products_offer.sql, tested in rental_offer.sql).
  j := public.admin_set_rental(org_r, (current_date - interval '3 months')::date, 'showcase', null, 2000, 24, 12);
  results := results || (CASE WHEN (j ->> 'months_to_own')::int = 24 AND (j ->> 'min_months')::int = 12
      AND (j ->> 'setup_fee')::int = 14900 AND (j ->> 'monthly_amount')::int = 2000
      AND (j ->> 'current_month')::int = 4 AND (j ->> 'months_paid')::int = 0
      AND (j ->> 'renting')::boolean AND NOT (j ->> 'owned')::boolean AND NOT (j ->> 'can_leave')::boolean
      AND (j ->> 'buyout_amount')::int = 24 * 2000
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' Vitrine: 24 months, 12 minimum, 149 $ + 20 $, month 4');

  EXECUTE 'RESET ROLE';
  -- (read as the test owner: the audit log is only readable by staff with a verified second factor)
  results := results || (CASE WHEN EXISTS (SELECT 1 FROM public.hq_audit_log WHERE action = 'billing.rental_set' AND target_id = org_r::text)
    THEN 'ok' ELSE 'FAIL' END || ' logged in HQ audit');
  results := results || (CASE WHEN private.dona_monthly_limit(ws_r) = 100 AND private.dona_level_max(ws_r) = 1
      AND private.dona_monthly_limit(ws_o) = 100
    THEN 'ok' ELSE 'FAIL' END || ' renting on Essential: Dona included like any Essential client (100)');

  -- The renter can turn Dona on (Essential includes it).
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_r, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.dona_save_settings(ws_r, true, 'Dona', 'blue', 'right', null, null, null);
    results := results || 'ok renter on Essential can turn Dona on'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || ('FAIL renter on Essential could not turn Dona on: ' || SQLSTATE);
  END;
  j := public.rental_status(org_r);
  results := results || (CASE WHEN (j ->> 'current_month')::int = 4 THEN 'ok' ELSE 'FAIL' END || ' owner reads the rental');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_rv, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  results := results || (CASE WHEN public.rental_status(org_r) IS NOT NULL THEN 'ok' ELSE 'FAIL' END || ' viewer reads the rental');
  results := results || (CASE WHEN (SELECT count(*) FROM public.organization_rentals) = 0 THEN 'ok' ELSE 'FAIL' END || ' members cannot read the table directly');
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_o, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.rental_status(org_r);
    results := results || 'FAIL another client read the rental'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT404' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' another client cannot read it');
  END;
  EXECUTE 'RESET ROLE';

  -- Pro opens Dona while renting.
  UPDATE public.organization_billing SET plan_key = 'pro' WHERE organization_id = org_r;
  results := results || (CASE WHEN private.dona_monthly_limit(ws_r) = 500 AND private.dona_level_max(ws_r) = 2
    THEN 'ok' ELSE 'FAIL' END || ' renting on Pro: Dona 500, balanced');
  UPDATE public.organization_billing SET plan_key = 'starter' WHERE organization_id = org_r;

  -- A LevelUp allowance still wins.
  INSERT INTO private.dona_allowance (website_id, conversations_month) VALUES (ws_r, 30);
  results := results || (CASE WHEN private.dona_monthly_limit(ws_r) = 30 AND private.dona_level_max(ws_r) = 1
    THEN 'ok' ELSE 'FAIL' END || ' LevelUp allowance still applies while renting');
  DELETE FROM private.dona_allowance WHERE website_id = ws_r;

  -- 12 paid months: may leave; the same month paid twice counts once.
  FOR i IN 1..12 LOOP
    INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, status, paid_at, rental_month)
    VALUES (org_r, 'Location du site, mois ' || i || ' sur 24', 'subscription', 3900, 'usd', 'paid', now(), i);
  END LOOP;
  INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, status, rental_month)
  VALUES (org_r, 'Location du site, mois 12 sur 24', 'subscription', 3900, 'usd', 'due', 12);
  BEGIN
    INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, status, paid_at, rental_month)
    VALUES (org_r, 'double', 'subscription', 3900, 'usd', 'paid', now(), 12);
    results := results || 'FAIL a month was paid twice'::text;
  EXCEPTION WHEN unique_violation THEN
    results := results || 'ok a month cannot be paid twice'::text;
  END;
  j := private.rental_json(org_r);
  results := results || (CASE WHEN (j ->> 'months_paid')::int = 12 AND (j ->> 'can_leave')::boolean
      AND (j ->> 'buyout_amount')::int = 12 * 2000 AND (j ->> 'renting')::boolean
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' 12 paid: may leave, buyout = 12 months left');

  -- 24 paid months: the site is theirs, Dona opens on Essential.
  FOR i IN 13..24 LOOP
    INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, status, paid_at, rental_month)
    VALUES (org_r, 'Location du site, mois ' || i || ' sur 24', 'subscription', 3900, 'usd', 'paid', now(), i);
  END LOOP;
  j := private.rental_json(org_r);
  results := results || (CASE WHEN (j ->> 'owned')::boolean AND NOT (j ->> 'renting')::boolean
      AND (j ->> 'buyout_amount')::int = 0 AND private.dona_monthly_limit(ws_r) = 100
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' 24 paid: site theirs, Essential Dona back (100)');
  DELETE FROM public.billing_charges WHERE organization_id = org_r AND rental_month > 12;

  -- Buyout: staff ends the rental as owned.
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_end_rental(org_r, 'gift');
    results := results || 'FAIL unknown end reason accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' unknown end reason refused');
  END;
  j := public.admin_end_rental(org_r, 'owned');
  results := results || (CASE WHEN (j ->> 'owned')::boolean AND j ->> 'end_reason' = 'owned' AND NOT (j ->> 'renting')::boolean
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' buyout: owned');
  BEGIN
    PERFORM public.admin_end_rental(org_r, 'left');
    results := results || 'FAIL ended twice'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT404' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' cannot end twice');
  END;
  BEGIN
    PERFORM public.admin_set_rental(org_r, current_date, 'showcase');
    results := results || 'FAIL ended rental restarted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' an ended rental is not restarted by mistake');
  END;
  EXECUTE 'RESET ROLE';
  results := results || (CASE WHEN private.dona_monthly_limit(ws_r) = 100 THEN 'ok' ELSE 'FAIL' END || ' after buyout: Essential Dona (100)');

  -- Client left before the end: not renting any more, not owned.
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  PERFORM public.admin_set_rental(org_o, current_date, 'showcase');
  j := public.admin_end_rental(org_o, 'left');
  results := results || (CASE WHEN NOT (j ->> 'owned')::boolean AND j ->> 'end_reason' = 'left' AND NOT (j ->> 'renting')::boolean
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' left early: not owned');
  EXECUTE 'RESET ROLE';

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'site_rentals: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
