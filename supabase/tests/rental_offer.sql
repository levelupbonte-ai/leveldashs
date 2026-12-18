-- The public offer (20261223100000_rental_offer.sql, three products since
-- 20261225100000_three_products_offer.sql). Read-only; always rolls back.
DO $t$
DECLARE
  j jsonb;
  s jsonb;
  results text[] := '{}';
  failed integer;
BEGIN
  EXECUTE 'SET LOCAL ROLE anon';
  j := public.levelup_offer();
  EXECUTE 'RESET ROLE';

  results := results || (CASE WHEN jsonb_array_length(j -> 'plans') = 2
      AND j -> 'plans' -> 0 ->> 'key' = 'starter' AND (j -> 'plans' -> 0 ->> 'price_monthly')::int = 4900
      AND j -> 'plans' -> 0 -> 'features' ? 'bookings'
      AND j -> 'plans' -> 1 ->> 'key' = 'pro' AND (j -> 'plans' -> 1 ->> 'price_monthly')::int = 9900
    THEN 'ok' ELSE 'FAIL ' || coalesce((j -> 'plans')::text, 'null') END || ' platform: Essential 49 $ with bookings, Pro 99 $, no Premium');
  results := results || (CASE WHEN (j -> 'dona_only' ->> 'price_monthly')::int = 2900
      AND NOT (j -> 'dona_only' -> 'features' ? 'bookings')
      AND (j -> 'dashboard_only' ->> 'price_monthly')::int = 2900
      AND (j -> 'dashboard_only' ->> 'dona_conversations_month')::int = 0
      AND j -> 'free' ->> 'key' = 'free' AND (j -> 'custom_plan' ->> 'quote')::boolean
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' Dona alone 29 $ (no bookings), Dashboard alone 29 $ (no AI), Free, Custom on quote');
  s := j -> 'rental' -> 'sizes';
  results := results || (CASE WHEN jsonb_array_length(s) = 3
      AND s -> 0 ->> 'key' = 'showcase' AND (s -> 0 ->> 'setup_fee')::int = 14900 AND (s -> 0 ->> 'monthly_amount')::int = 4500
      AND (s -> 0 ->> 'buy_from')::int = 75000
      AND s -> 1 ->> 'key' = 'business' AND (s -> 1 ->> 'setup_fee')::int = 14900 AND (s -> 1 ->> 'monthly_amount')::int = 8500
      AND (s -> 1 ->> 'buy_from')::int = 130000
      AND s -> 2 ->> 'key' = 'custom' AND s -> 2 -> 'setup_fee' = 'null'::jsonb AND s -> 2 -> 'buy_from' = 'null'::jsonb
    THEN 'ok' ELSE 'FAIL ' || coalesce(s::text, 'null') END || ' sites: Simple 750 $ or 149 + 45 x 15, Business 1,300 $ or 149 + 85 x 15, Custom on quote');
  results := results || (CASE WHEN j -> 'rental' ->> 'base_plan' = 'free'
      AND (j -> 'rental' ->> 'months_to_own')::int = 15 AND (j -> 'rental' ->> 'min_months')::int = 0
      AND (j -> 'rules' ->> 'late_pause_days')::int = 15 AND (j -> 'rules' ->> 'dashboard_trial_months')::int = 1
      AND NOT (j -> 'rules' ->> 'early_payoff_penalty')::boolean AND (j -> 'rules' ->> 'hosting_included')::boolean
    THEN 'ok' ELSE 'FAIL ' || j::text END || ' terms: no plan required, 15 months to own, pause after 15 days late');
  results := results || (CASE WHEN (SELECT listed FROM public.plans WHERE key = 'business') = false
      AND (SELECT price_monthly FROM public.plans WHERE key = 'business') = 19900
      AND (SELECT column_default FROM information_schema.columns
           WHERE table_schema = 'public' AND table_name = 'organization_rentals' AND column_name = 'months_to_own') = '15'
    THEN 'ok' ELSE 'FAIL' END || ' Premium kept at 199 $ for its clients but not offered; new rentals default to 15 months');

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'rental_offer: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
