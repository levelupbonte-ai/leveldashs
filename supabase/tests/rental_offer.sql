-- Site rental, part 3 (20261223100000_rental_offer.sql): public rental prices.
-- Read-only; runs in a transaction that always rolls back.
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

  results := results || (CASE WHEN jsonb_typeof(j -> 'plans') = 'array' AND jsonb_array_length(j -> 'plans') > 0
    THEN 'ok' ELSE 'FAIL ' || coalesce(j::text, 'null') END || ' plans unchanged and readable by anon');
  s := j -> 'rental' -> 'sizes';
  results := results || (CASE WHEN jsonb_array_length(s) = 3
      AND s -> 0 ->> 'key' = 'showcase' AND (s -> 0 ->> 'setup_fee')::int = 14900 AND (s -> 0 ->> 'monthly_amount')::int = 2000
      AND s -> 1 ->> 'key' = 'business' AND (s -> 1 ->> 'setup_fee')::int = 24900 AND (s -> 1 ->> 'monthly_amount')::int = 3500
      AND s -> 2 ->> 'key' = 'custom' AND s -> 2 -> 'setup_fee' = 'null'::jsonb AND (s -> 2 ->> 'monthly_min')::int = 5000
    THEN 'ok' ELSE 'FAIL ' || coalesce(s::text, 'null') END || ' sizes match private.rental_size_prices');
  results := results || (CASE WHEN j -> 'rental' ->> 'base_plan' = 'starter'
      AND (j -> 'rental' ->> 'months_to_own')::int = 24 AND (j -> 'rental' ->> 'min_months')::int = 12
      AND EXISTS (SELECT 1 FROM jsonb_array_elements(j -> 'plans') p WHERE p ->> 'key' = 'starter')
    THEN 'ok' ELSE 'FAIL ' || (j -> 'rental')::text END || ' terms: Essential base, 24 months to own, 12 minimum');

  SELECT count(*) INTO failed FROM unnest(results) r WHERE r NOT LIKE 'ok%';
  RAISE EXCEPTION E'rental_offer: % failed\n%', failed, array_to_string(results, E'\n');
END
$t$;
