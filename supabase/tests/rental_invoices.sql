-- Site rental, part 2 (20261222100000_rental_sizes_invoices.sql, prices of
-- 20261225100000_three_products_offer.sql): sizes and invoices.
-- Runs in a transaction that always rolls back: synthetic orgs only.
DO $t$
DECLARE
  u_admin uuid := gen_random_uuid();
  u_r uuid := gen_random_uuid();
  org_r uuid; org_c uuid; org_p uuid;
  j jsonb; c1 jsonb; c2 jsonb;
  v_due date;
  results text[] := '{}';
  failed integer;
BEGIN
  INSERT INTO auth.users (id, email, aud, role) VALUES
    (u_admin, 'a@t.l', 'authenticated', 'authenticated'), (u_r, 'r@t.l', 'authenticated', 'authenticated');
  INSERT INTO public.platform_admins (user_id) VALUES (u_admin);
  INSERT INTO public.organizations (name, slug) VALUES ('R', 'zz-inv-r') RETURNING id INTO org_r;
  INSERT INTO public.organizations (name, slug) VALUES ('C', 'zz-inv-c') RETURNING id INTO org_c;
  INSERT INTO public.organizations (name, slug) VALUES ('P', 'zz-inv-p') RETURNING id INTO org_p;
  INSERT INTO public.organization_members VALUES (org_r, u_r, 'owner');
  INSERT INTO public.organization_billing (organization_id, plan_key, custom_price, next_due_date) VALUES
    (org_r, 'starter', null, null), (org_c, 'starter', null, null), (org_p, 'pro', 7900, current_date);

  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);

  -- Sizes.
  j := public.admin_set_rental(org_r, current_date, 'showcase');
  results := results || (CASE WHEN j ->> 'size' = 'showcase' AND (j ->> 'setup_fee')::int = 14900
      AND (j ->> 'monthly_amount')::int = 4500 AND (j ->> 'plan_price')::int = 4900
      AND (j ->> 'monthly_total')::int = 9400 AND (j ->> 'months_to_own')::int = 15 AND (j ->> 'min_months')::int = 0
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' Simple: 149 $ + 45 $ x 15, total 94 $/month with Essential (optional)');
  j := public.admin_set_rental(org_r, current_date, 'business');
  results := results || (CASE WHEN (j ->> 'setup_fee')::int = 14900 AND (j ->> 'monthly_amount')::int = 8500
      AND (j ->> 'monthly_total')::int = 13400
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' Business: 149 $ + 85 $, total 134 $/month with Essential');
  BEGIN
    PERFORM public.admin_set_rental(org_c, current_date, 'custom');
    results := results || 'FAIL custom without a quote accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' Sur mesure needs a quote');
  END;
  j := public.admin_set_rental(org_c, current_date, 'custom', 59900, 6500);
  results := results || (CASE WHEN (j ->> 'setup_fee')::int = 59900 AND (j ->> 'monthly_amount')::int = 6500
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' Sur mesure: quoted amounts kept');
  BEGIN
    PERFORM public.admin_set_rental(org_c, current_date, 'huge');
    results := results || 'FAIL unknown size accepted'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = '22023' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' unknown size refused');
  END;
  j := public.admin_set_rental(org_r, current_date, 'showcase', null, 2500);
  results := results || (CASE WHEN (j ->> 'setup_fee')::int = 14900 AND (j ->> 'monthly_amount')::int = 2500
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' a size price can be set by hand per client');
  j := public.admin_set_rental(org_r, current_date, 'showcase');

  -- Month 1: setup + plan + rent, one invoice.
  c1 := public.admin_create_rental_charge(org_r);
  results := results || (CASE WHEN (c1 ->> 'rental_month')::int = 1 AND (c1 ->> 'amount')::int = 14900 + 4900 + 4500
      AND jsonb_array_length(c1 -> 'lines') = 3
      AND c1 -> 'lines' -> 0 ->> 'label' LIKE 'Mise en ligne%'
      AND c1 -> 'lines' -> 1 ->> 'label' = 'Abonnement Essential : dashboard et hébergement'
      AND c1 -> 'lines' -> 2 ->> 'label' = 'Location du site Vitrine, mois 1 sur 15'
      AND c1 ->> 'description' = 'Votre site vous appartient dans 14 mois'
      AND c1 ->> 'kind' = 'setup' AND NOT (c1 ->> 'already')::boolean
    THEN 'ok' ELSE 'FAIL ' || c1::text END || ' month 1: 149 + 49 + 45 = 243 $, 3 lines');
  results := results || (CASE WHEN (public.admin_create_rental_charge(org_r) ->> 'id') = c1 ->> 'id'
    THEN 'ok' ELSE 'FAIL' END || ' asking again returns the same unpaid invoice');

  EXECUTE 'RESET ROLE';
  results := results || (CASE WHEN (SELECT plan_key FROM public.billing_charges WHERE id = (c1 ->> 'id')::uuid) IS NULL
    THEN 'ok' ELSE 'FAIL' END || ' no plan_key: choosing a plan cannot void the rental invoice');

  -- Lines must add up to the amount charged.
  BEGIN
    INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, lines)
    VALUES (org_r, 'x', 'one_off', 1000, 'usd', '[{"label": "a", "amount": 900}]');
    results := results || 'FAIL lines not adding up accepted'::text;
  EXCEPTION WHEN check_violation THEN
    results := results || 'ok lines must add up to the amount'::text;
  END;
  BEGIN
    INSERT INTO public.billing_charges (organization_id, label, kind, base_amount, currency, lines)
    VALUES (org_r, 'x', 'one_off', 1000, 'usd', '[{"label": "a", "amount": -1000}, {"label": "b", "amount": 2000}]');
    results := results || 'FAIL negative line accepted'::text;
  EXCEPTION WHEN check_violation THEN
    results := results || 'ok no negative line'::text;
  END;

  -- Paying month 1: plan stays active, next due date moves, plan untouched.
  UPDATE public.billing_charges SET status = 'paid', paid_at = now() WHERE id = (c1 ->> 'id')::uuid;
  SELECT next_due_date INTO v_due FROM public.organization_billing WHERE organization_id = org_r;
  results := results || (CASE WHEN v_due = (current_date + interval '1 month')::date
      AND (SELECT plan_key FROM public.organization_billing WHERE organization_id = org_r) = 'starter'
      AND EXISTS (SELECT 1 FROM public.hq_audit_log WHERE action = 'billing.rental_paid' AND target_id = org_r::text)
    THEN 'ok' ELSE 'FAIL ' || coalesce(v_due::text, 'null') END || ' paid month 1: next due in a month, logged');

  -- Month 2: plan + rent only.
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  c2 := public.admin_create_rental_charge(org_r);
  results := results || (CASE WHEN (c2 ->> 'rental_month')::int = 2 AND (c2 ->> 'amount')::int = 9400
      AND jsonb_array_length(c2 -> 'lines') = 2 AND c2 ->> 'kind' = 'subscription'
      AND c2 -> 'lines' -> 1 ->> 'label' = 'Location du site Vitrine, mois 2 sur 15'
    THEN 'ok' ELSE 'FAIL ' || c2::text END || ' month 2: 49 + 45 = 94 $, 2 lines');

  -- A custom price agreed for the plan is used, and never erased.
  PERFORM public.admin_set_rental(org_p, current_date, 'business');
  c2 := public.admin_create_rental_charge(org_p);
  results := results || (CASE WHEN (c2 ->> 'amount')::int = 14900 + 7900 + 8500
      AND c2 -> 'lines' -> 1 ->> 'label' = 'Abonnement Pro : dashboard et hébergement'
    THEN 'ok' ELSE 'FAIL ' || c2::text END || ' Pro at an agreed 79 $: 149 + 79 + 85');
  EXECUTE 'RESET ROLE';
  UPDATE public.billing_charges SET status = 'paid', paid_at = now() WHERE id = (c2 ->> 'id')::uuid;
  results := results || (CASE WHEN (SELECT custom_price FROM public.organization_billing WHERE organization_id = org_p) = 7900
    THEN 'ok' ELSE 'FAIL' END || ' paying keeps the agreed price');

  -- The client: cannot create invoices, sees the lines.
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_r, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_create_rental_charge(org_r);
    results := results || 'FAIL client created an invoice'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT403' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' client cannot create invoices');
  END;
  j := public.billing_summary(org_r);
  results := results || (CASE WHEN EXISTS (
      SELECT 1 FROM jsonb_array_elements(j #> '{money,charges}') c
      WHERE (c ->> 'rental_month')::int = 2 AND jsonb_array_length(c -> 'lines') = 2)
    THEN 'ok' ELSE 'FAIL' END || ' billing page receives the lines');
  j := public.rental_status(org_r);
  results := results || (CASE WHEN (j ->> 'months_paid')::int = 1 AND (j ->> 'monthly_total')::int = 9400
      AND j ->> 'plan_name' = 'Essential'
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' client status: 1 paid, 94 $/month');
  EXECUTE 'RESET ROLE';

  -- Once theirs, the rent stops: no more rental invoice, total = plan.
  UPDATE public.organization_rentals SET owned_at = now(), ended_at = now(), end_reason = 'owned' WHERE organization_id = org_r;
  j := private.rental_json(org_r);
  results := results || (CASE WHEN (j ->> 'monthly_total')::int = 4900 THEN 'ok' ELSE 'FAIL ' || j::text END || ' owned: 49 $/month, the plan alone');

  -- A renter without a plan (Free) pays the rent alone: hosting is included.
  UPDATE public.organization_billing SET plan_key = 'free' WHERE organization_id = org_c;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  c2 := public.admin_create_rental_charge(org_c);
  results := results || (CASE WHEN (c2 ->> 'amount')::int = 59900 + 6500 AND jsonb_array_length(c2 -> 'lines') = 2
      AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(c2 -> 'lines') l WHERE l ->> 'label' LIKE 'Abonnement%')
    THEN 'ok' ELSE 'FAIL ' || c2::text END || ' renting on Free: setup + rent, no plan line');
  EXECUTE 'RESET ROLE';
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', u_admin, 'aal', 'aal2', 'role', 'authenticated')::text, true);
  BEGIN
    PERFORM public.admin_create_rental_charge(org_r);
    results := results || 'FAIL invoice for an owned site'::text;
  EXCEPTION WHEN OTHERS THEN
    results := results || (CASE WHEN SQLSTATE = 'PT404' THEN 'ok' ELSE 'FAIL ' || SQLSTATE END || ' no rental invoice once the site is theirs');
  END;
  EXECUTE 'RESET ROLE';

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'rental_invoices: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
