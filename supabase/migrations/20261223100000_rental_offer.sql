-- Site rental, part 3: the public offer also lists the rental prices, so the
-- main site's "Louer ce site" page shows the same amounts the HQ bills
-- (private.rental_size_prices) instead of a copy.
--
-- levelup_offer() keeps its "plans" key unchanged and gains "rental":
--   { base_plan, months_to_own, min_months,
--     sizes: [{ key, setup_fee, monthly_amount, monthly_min }] }  (cents, USD)
-- months_to_own / min_months are the defaults of public.admin_set_rental.

create or replace function public.levelup_offer()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'plans', coalesce((
      select jsonb_agg(jsonb_build_object(
          'key', p.key, 'name', p.name, 'price_monthly', p.price_monthly, 'currency', p.currency,
          'features', to_jsonb(p.features))
        order by p.sort_order)
      from public.plans p
      where p.active and p.listed and coalesce(p.price_monthly, 0) > 0), '[]'::jsonb),
    'rental', jsonb_build_object(
      'base_plan', 'starter',
      'months_to_own', 24,
      'min_months', 12,
      'currency', 'usd',
      'sizes', (
        select jsonb_agg(jsonb_build_object('key', s.key) || private.rental_size_prices(s.key) order by s.ord)
        from (values ('showcase', 1), ('business', 2), ('custom', 3)) as s(key, ord))));
$$;

revoke all on function public.levelup_offer() from public;
grant execute on function public.levelup_offer() to anon, authenticated;
