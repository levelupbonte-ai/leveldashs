-- The offer in three products (owner decision, 2026-12-18; docs/offer.md).
--
--   1. Dona alone          29 $/month  (plan key 'dona')       Dona on the client's own site, messages by e-mail
--   2. The platform        Dashboard alone 29 $ ('dashboard', no AI)
--                          Essential 49 $ ('starter': dashboard + Dona + bookings)
--                          Pro 99 $ ('pro') · Custom on quote · Free (messages only, kept)
--   3. The website         buy it, or rent it until it is yours after 15 paid months:
--                          Simple   from 750 $   or 149 $ setup + 45 $/month x 15
--                          Business from 1,300 $ or 149 $ setup + 85 $/month x 15
--                          Custom   on quote (rent on quote)
--
-- Premium (key 'business', 199 $) is no longer offered: listed = false keeps it,
-- at its price, for the organizations already on it (grandfathered; one today).
-- Nobody is on Essential today, so its new price and bookings apply to no one
-- already paying.
--
-- A rented site no longer needs a plan: the rent includes hosting; Dona and the
-- dashboard are optional and billed apart. So the old rule "renting on
-- Essential: no Dona" goes away, and a renter may leave at any time (min 0):
-- the site is paused after 15 days late and stays LevelUp's until the 15th
-- payment; paying the balance early makes it theirs at once, without penalty.
--
-- Dona alone and Dashboard alone are listed = false for now: their prices are
-- public (levelup_offer), the team sets them up by hand until the dashboard
-- limits what each one opens.

-- ------------------------------------------------------------ website sizes

create or replace function private.rental_size_prices(p_size text)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case p_size
    when 'showcase' then jsonb_build_object('setup_fee', 14900, 'monthly_amount', 4500, 'buy_from', 75000)
    when 'business' then jsonb_build_object('setup_fee', 14900, 'monthly_amount', 8500, 'buy_from', 130000)
    when 'custom' then jsonb_build_object('setup_fee', null, 'monthly_amount', null, 'monthly_min', null, 'buy_from', null)
  end;
$$;

revoke all on function private.rental_size_prices(text) from public, anon, authenticated;

alter table public.organization_rentals alter column months_to_own set default 15;
alter table public.organization_rentals alter column min_months set default 0;

create or replace function public.admin_set_rental(
  p_org uuid,
  p_started_on date,
  p_size text,
  p_setup_fee integer default null,
  p_monthly_amount integer default null,
  p_months_to_own integer default 15,
  p_min_months integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prices jsonb;
  v_setup integer;
  v_monthly integer;
begin
  perform private.assert_platform_admin();
  perform private.assert_billing_org(p_org);
  v_prices := private.rental_size_prices(p_size);
  if v_prices is null then
    raise exception 'invalid_size' using errcode = '22023';
  end if;
  if p_started_on is null or p_started_on < date '2020-01-01' or p_started_on > current_date + 366 then
    raise exception 'invalid_date' using errcode = '22023';
  end if;
  if p_months_to_own is null or p_months_to_own not between 1 and 60
     or p_min_months is null or p_min_months not between 0 and p_months_to_own then
    raise exception 'invalid_months' using errcode = '22023';
  end if;
  -- The size's prices unless LevelUp sets them by hand; custom must be quoted.
  v_setup := coalesce(p_setup_fee, (v_prices ->> 'setup_fee')::integer);
  v_monthly := coalesce(p_monthly_amount, (v_prices ->> 'monthly_amount')::integer);
  if v_setup is null or v_monthly is null then
    raise exception 'quote_required' using errcode = '22023';
  end if;
  perform private.check_amount(v_setup, true);
  perform private.check_amount(v_monthly);
  if exists (select 1 from public.organization_rentals r where r.organization_id = p_org and r.ended_at is not null) then
    raise exception 'rental_ended' using errcode = '22023';
  end if;

  insert into public.organization_rentals as r
    (organization_id, size, started_on, months_to_own, min_months, setup_fee, monthly_amount, created_by)
  values (p_org, p_size, p_started_on, p_months_to_own, p_min_months, v_setup, v_monthly, auth.uid())
  on conflict (organization_id) do update set
    size = excluded.size, started_on = excluded.started_on, months_to_own = excluded.months_to_own,
    min_months = excluded.min_months, setup_fee = excluded.setup_fee,
    monthly_amount = excluded.monthly_amount;

  perform private.hq_log('billing.rental_set', 'organization', p_org::text,
    jsonb_build_object('size', p_size, 'started_on', p_started_on, 'months_to_own', p_months_to_own,
      'min_months', p_min_months, 'setup_fee', v_setup, 'monthly_amount', v_monthly));
  return private.rental_json(p_org);
end;
$$;

-- ------------------------------------------------------------ Dona: the plan decides, renting or not

create or replace function private.dona_monthly_limit(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    -- A LevelUp allowance always wins (set by hand in HQ).
    (select a.conversations_month from private.dona_allowance a where a.website_id = p_website_id),
    (select private.plan_limit(w.organization_id, 'dona_visitor_conversations_month')
     from public.websites w where w.id = p_website_id),
    0);
$$;

-- ------------------------------------------------------------ plans

-- Essential: 49 $, bookings included.
update public.plans
set price_monthly = 4900,
    limits = limits || jsonb_build_object('dona_booking', 1),
    features = array['website_hosting', 'analytics', 'forms_inbox', 'ai_assistant', 'bookings', 'custom_domain', 'email_support']
where key = 'starter';

-- Premium: kept for the organizations already on it, no longer offered.
update public.plans set listed = false where key = 'business';

-- Portfolio projects no longer recommend Premium: Pro is the biggest plan on sale.
update public.showcase_projects set recommended_plan = 'pro' where recommended_plan = 'business';

-- Dona alone and Dashboard alone.
insert into public.plans (key, name, description, price_monthly, currency, limits, features, sort_order, active, is_default, listed)
values
  ('dona', 'Dona', 'Dona on your own website: answers visitors, messages by e-mail.', 2900, 'usd',
   jsonb_build_object(
     'media_mb', 100, 'websites', 1, 'meta_pixel', 0, 'dona_booking', 0, 'emails_month', 500,
     'team_members', 1, 'dona_files_pdf', 0, 'dona_level_max', 1, 'dona_files_month', 0,
     'dona_web_searches_month', 0, 'assistant_requests_month', 0,
     'dona_visitor_conversations_month', 100),
   array['ai_assistant', 'forms_inbox'], 5, true, false, false),
  ('dashboard', 'Dashboard', 'The dashboard for your website, without AI.', 2900, 'usd',
   jsonb_build_object(
     'media_mb', 2048, 'websites', 1, 'meta_pixel', 0, 'dona_booking', 0, 'emails_month', 2500,
     'team_members', 5, 'dona_files_pdf', 0, 'dona_level_max', 0, 'dona_files_month', 0,
     'dona_web_searches_month', 0, 'assistant_requests_month', 0,
     'dona_visitor_conversations_month', 0),
   array['website_hosting', 'analytics', 'forms_inbox', 'custom_domain', 'email_support'], 6, true, false, false)
on conflict (key) do nothing;

-- ------------------------------------------------------------ the public offer: one source for every page and Dona

create or replace function private.offer_plan_json(p public.plans)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'key', p.key, 'name', p.name, 'price_monthly', p.price_monthly, 'currency', p.currency,
    'features', to_jsonb(p.features),
    'dona_conversations_month', coalesce((p.limits ->> 'dona_visitor_conversations_month')::integer, 0),
    'team_members', coalesce((p.limits ->> 'team_members')::integer, 0));
$$;

revoke all on function private.offer_plan_json(public.plans) from public, anon, authenticated;

create or replace function public.levelup_offer()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    -- The platform plans on sale (Essential, Pro), cheapest first. Unchanged key.
    'plans', coalesce((
      select jsonb_agg(private.offer_plan_json(p) order by p.sort_order)
      from public.plans p
      where p.active and p.listed and coalesce(p.price_monthly, 0) > 0
        and p.key not in ('dona', 'dashboard')), '[]'::jsonb),
    'dona_only', (select private.offer_plan_json(p) from public.plans p where p.key = 'dona' and p.active),
    'dashboard_only', (select private.offer_plan_json(p) from public.plans p where p.key = 'dashboard' and p.active),
    'free', (select jsonb_build_object('key', p.key, 'name', p.name, 'features', to_jsonb(p.features))
             from public.plans p where p.key = 'free' and p.active),
    'custom_plan', jsonb_build_object('quote', true),
    -- The website: buy it, or rent it until it is yours.
    'rental', jsonb_build_object(
      'base_plan', 'free',
      'months_to_own', 15,
      'min_months', 0,
      'currency', 'usd',
      'sizes', (
        select jsonb_agg(jsonb_build_object('key', s.key) || private.rental_size_prices(s.key) order by s.ord)
        from (values ('showcase', 1), ('business', 2), ('custom', 3)) as s(key, ord))),
    'rules', jsonb_build_object(
      'dashboard_trial_months', 1,
      'late_pause_days', 15,
      'late_reminder_days', jsonb_build_array(1, 7, 14),
      'early_payoff_penalty', false,
      'hosting_included', true,
      'source_code_included', false));
$$;

revoke all on function public.levelup_offer() from public;
grant execute on function public.levelup_offer() to anon, authenticated;
