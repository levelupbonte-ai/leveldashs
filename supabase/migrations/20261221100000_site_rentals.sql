-- Site rental ("location avec achat").
--
-- A client can rent a LevelUp site instead of buying it: a setup fee once
-- (149 $ by default), then a monthly amount (39 $ by default, set per client).
-- After months_to_own paid months (24) the site is theirs; they may leave
-- without owing anything after min_months (12), the site is then suspended and
-- stays LevelUp's (their domain stays theirs). Ownership can also come earlier
-- by buying out the remaining months (LevelUp ends the rental as 'owned').
--
-- While renting on Essential, the visitor Dona is not included (Pro opens it);
-- once the site is theirs, Essential includes Dona like for buyers.
--
-- A rental month is paid when a billing charge with rental_month = n is paid:
-- the invoice line reads "Location du site, mois n sur 24".
-- Set and ended by LevelUp only (HQ, aal2); members read their own status.

-- ------------------------------------------------------------ table

create table public.organization_rentals (
  organization_id uuid primary key references public.organizations (id) on delete cascade,
  started_on date not null,
  months_to_own smallint not null default 24 check (months_to_own between 1 and 60),
  min_months smallint not null default 12 check (min_months between 0 and 60),
  setup_fee integer not null default 14900 check (setup_fee between 0 and 100000000),
  monthly_amount integer not null default 3900 check (monthly_amount between 0 and 100000000),
  owned_at timestamptz,
  ended_at timestamptz,
  end_reason text check (end_reason in ('owned', 'left')),
  created_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (min_months <= months_to_own),
  check ((ended_at is null) = (end_reason is null)),
  check (end_reason is distinct from 'owned' or owned_at is not null)
);

comment on table public.organization_rentals is
  'Site rental with ownership after months_to_own paid months. Written by HQ only.';

alter table public.organization_rentals enable row level security;

create policy organization_rentals_staff_read on public.organization_rentals
  for select to authenticated using ((select private.is_platform_admin()));

revoke all on public.organization_rentals from public, anon, authenticated;
grant select on public.organization_rentals to authenticated;

create trigger organization_rentals_set_updated_at
  before update on public.organization_rentals
  for each row execute function private.set_updated_at();

-- The month a charge pays ("mois n sur 24").
alter table public.billing_charges
  add column rental_month smallint check (rental_month between 1 and 60);

create unique index billing_charges_rental_month_paid
  on public.billing_charges (organization_id, rental_month)
  where rental_month is not null and status = 'paid';

-- ------------------------------------------------------------ helpers

create or replace function private.rental_months_paid(p_org uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(distinct c.rental_month)::integer from public.billing_charges c
  where c.organization_id = p_org and c.rental_month is not null and c.status = 'paid';
$$;

revoke all on function private.rental_months_paid(uuid) from public, anon, authenticated;

-- Still renting: a rental that has not ended, is not owned and is not fully paid.
create or replace function private.org_renting(p_org uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.organization_rentals r
    where r.organization_id = p_org
      and r.ended_at is null
      and r.owned_at is null
      and private.rental_months_paid(p_org) < r.months_to_own
  );
$$;

revoke all on function private.org_renting(uuid) from public, anon, authenticated;

-- ------------------------------------------------------------ Dona: not included while renting on Essential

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
    (select case
              when private.org_plan_key(w.organization_id) = 'starter' and private.org_renting(w.organization_id) then 0
              else private.plan_limit(w.organization_id, 'dona_visitor_conversations_month')
            end
     from public.websites w where w.id = p_website_id),
    0);
$$;

-- No conversations, no level; otherwise the plan's level, at least fast.
create or replace function private.dona_level_max(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when private.dona_monthly_limit(p_website_id) <= 0 then 0
    else greatest(
      coalesce((select private.plan_limit(w.organization_id, 'dona_level_max')
                from public.websites w where w.id = p_website_id), 0),
      1)
  end;
$$;

-- ------------------------------------------------------------ status (members and HQ)

create or replace function private.rental_json(p_org uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'started_on', r.started_on,
    'months_to_own', r.months_to_own,
    'min_months', r.min_months,
    'setup_fee', r.setup_fee,
    'monthly_amount', r.monthly_amount,
    'currency', coalesce((select b.currency from public.organization_billing b where b.organization_id = p_org), 'usd'),
    'months_paid', least(private.rental_months_paid(p_org), r.months_to_own::integer),
    -- The month the client is in now (1 the first month), capped at the last one.
    'current_month', least(greatest((
        (extract(year from age(current_date, r.started_on)) * 12
         + extract(month from age(current_date, r.started_on)))::integer + 1), 1), r.months_to_own::integer),
    'owned', r.owned_at is not null or private.rental_months_paid(p_org) >= r.months_to_own,
    'owned_at', r.owned_at,
    'owns_on', (r.started_on + make_interval(months => r.months_to_own::integer))::date,
    'renting', private.org_renting(p_org),
    'ended_at', r.ended_at,
    'end_reason', r.end_reason,
    'can_leave', private.rental_months_paid(p_org) >= r.min_months,
    'buyout_amount', greatest(r.months_to_own - private.rental_months_paid(p_org), 0) * r.monthly_amount
  )
  from public.organization_rentals r where r.organization_id = p_org;
$$;

revoke all on function private.rental_json(uuid) from public, anon, authenticated;

-- The organization's rental, or null when it does not rent (any member, read-only).
create or replace function public.rental_status(p_org uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_org is null or not private.has_org_role(p_org, 'viewer') then
    raise exception 'not found' using errcode = 'PT404';
  end if;
  return private.rental_json(p_org);
end;
$$;

revoke all on function public.rental_status(uuid) from public, anon;
grant execute on function public.rental_status(uuid) to authenticated;

-- ------------------------------------------------------------ HQ: start or change a rental

create or replace function public.admin_set_rental(
  p_org uuid,
  p_started_on date,
  p_months_to_own integer default 24,
  p_min_months integer default 12,
  p_setup_fee integer default 14900,
  p_monthly_amount integer default 3900
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_platform_admin();
  perform private.assert_billing_org(p_org);
  if p_started_on is null or p_started_on < date '2020-01-01' or p_started_on > current_date + 366 then
    raise exception 'invalid_date' using errcode = '22023';
  end if;
  if p_months_to_own is null or p_months_to_own not between 1 and 60
     or p_min_months is null or p_min_months not between 0 and p_months_to_own then
    raise exception 'invalid_months' using errcode = '22023';
  end if;
  perform private.check_amount(p_setup_fee, true);
  perform private.check_amount(p_monthly_amount, true);
  if exists (select 1 from public.organization_rentals r where r.organization_id = p_org and r.ended_at is not null) then
    raise exception 'rental_ended' using errcode = '22023';
  end if;

  insert into public.organization_rentals as r
    (organization_id, started_on, months_to_own, min_months, setup_fee, monthly_amount, created_by)
  values (p_org, p_started_on, p_months_to_own, p_min_months, p_setup_fee, p_monthly_amount, auth.uid())
  on conflict (organization_id) do update set
    started_on = excluded.started_on, months_to_own = excluded.months_to_own,
    min_months = excluded.min_months, setup_fee = excluded.setup_fee,
    monthly_amount = excluded.monthly_amount;

  perform private.hq_log('billing.rental_set', 'organization', p_org::text,
    jsonb_build_object('started_on', p_started_on, 'months_to_own', p_months_to_own,
      'min_months', p_min_months, 'setup_fee', p_setup_fee, 'monthly_amount', p_monthly_amount));
  return private.rental_json(p_org);
end;
$$;

revoke all on function public.admin_set_rental(uuid, date, integer, integer, integer, integer) from public, anon;
grant execute on function public.admin_set_rental(uuid, date, integer, integer, integer, integer) to authenticated;

-- ------------------------------------------------------------ HQ: end a rental (site now theirs, or they left)

create or replace function public.admin_end_rental(p_org uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_platform_admin();
  perform private.assert_billing_org(p_org);
  if p_reason is null or p_reason not in ('owned', 'left') then
    raise exception 'invalid_reason' using errcode = '22023';
  end if;
  update public.organization_rentals r
  set ended_at = now(),
      end_reason = p_reason,
      owned_at = case when p_reason = 'owned' then coalesce(r.owned_at, now()) else r.owned_at end
  where r.organization_id = p_org and r.ended_at is null;
  if not found then
    raise exception 'no_active_rental' using errcode = 'PT404';
  end if;

  perform private.hq_log('billing.rental_ended', 'organization', p_org::text,
    jsonb_build_object('reason', p_reason, 'months_paid', private.rental_months_paid(p_org)));
  return private.rental_json(p_org);
end;
$$;

revoke all on function public.admin_end_rental(uuid, text) from public, anon;
grant execute on function public.admin_end_rental(uuid, text) to authenticated;
