-- Site rental, part 2: site sizes and detailed monthly invoices.
--
-- A renter pays the plan (Essential 39 $: dashboard and hosting) plus the
-- rent of the site, which depends on its size:
--   showcase  ("Vitrine", 1 to 5 pages)        149 $ setup, 20 $/month
--   business  ("Entreprise", 6 to 12 pages)    249 $ setup, 35 $/month
--   custom    ("Sur mesure")                    quoted, 50 $/month or more
-- After 24 paid months the rent line stops; the plan stays, like for buyers.
--
-- One rental invoice per month, with its lines (billing_charges.lines, shown
-- on the invoice; the amount charged stays base_amount = their sum):
--   month 1: Mise en ligne + Abonnement + Location du site, mois 1 sur 24
--   then:    Abonnement + Location du site, mois n sur 24

-- ------------------------------------------------------------ size

alter table public.organization_rentals
  add column size text not null default 'custom' check (size in ('showcase', 'business', 'custom'));

-- The rent alone now (the plan is billed with it); no default amount any more.
alter table public.organization_rentals alter column monthly_amount drop default;
alter table public.organization_rentals alter column setup_fee drop default;

-- Prices of each size, in cents: { setup_fee, monthly_amount }; custom has a floor only.
create or replace function private.rental_size_prices(p_size text)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select case p_size
    when 'showcase' then jsonb_build_object('setup_fee', 14900, 'monthly_amount', 2000)
    when 'business' then jsonb_build_object('setup_fee', 24900, 'monthly_amount', 3500)
    when 'custom' then jsonb_build_object('setup_fee', null, 'monthly_amount', null, 'monthly_min', 5000)
  end;
$$;

revoke all on function private.rental_size_prices(text) from public, anon, authenticated;

-- ------------------------------------------------------------ invoice lines

-- Sum of the lines' amounts, or null when they are not well formed.
create or replace function private.charge_lines_total(p_lines jsonb)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case
    when jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) not between 1 and 10 then null
    when exists (select 1 from jsonb_array_elements(p_lines) l
                 where jsonb_typeof(l -> 'label') <> 'string' or char_length(l ->> 'label') not between 1 and 160
                    or jsonb_typeof(l -> 'amount') <> 'number' or (l ->> 'amount')::numeric < 0
                    or (l ->> 'amount')::numeric <> trunc((l ->> 'amount')::numeric)) then null
    else (select sum((l ->> 'amount')::integer) from jsonb_array_elements(p_lines) l)::integer
  end;
$$;

alter table public.billing_charges
  add column lines jsonb check (lines is null or coalesce(private.charge_lines_total(lines), -1) = base_amount);

comment on column public.billing_charges.lines is
  'What the invoice lists: [{label, amount}] in cents; their sum is base_amount.';

-- The plan's monthly price for this organization (custom price when agreed).
create or replace function private.org_plan_price(p_org uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select b.custom_price from public.organization_billing b where b.organization_id = p_org),
    (select p.price_monthly from public.plans p where p.key = private.org_plan_key(p_org)),
    0);
$$;

revoke all on function private.org_plan_price(uuid) from public, anon, authenticated;

create or replace function private.charge_json(c public.billing_charges)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'id', c.id, 'label', c.label, 'description', c.description, 'kind', c.kind,
    'base_amount', c.base_amount, 'discount_label', c.discount_label,
    'discount_amount', c.discount_amount, 'amount', c.amount, 'currency', c.currency,
    'due_date', c.due_date,
    'status', case when c.status = 'due' and c.due_date < (now() at time zone 'America/Toronto')::date
                   then 'overdue' else c.status end,
    'paid_at', c.paid_at, 'payment_note', c.payment_note, 'created_at', c.created_at,
    'invoice_number', c.invoice_number, 'issued_on', c.issued_on,
    'payment_method', c.payment_method, 'payment_reference', c.payment_reference,
    'paid_amount', c.paid_amount,
    'lines', c.lines, 'rental_month', c.rental_month);
$$;

-- ------------------------------------------------------------ status: size, plan and monthly total

create or replace function private.rental_json(p_org uuid)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'size', r.size,
    'started_on', r.started_on,
    'months_to_own', r.months_to_own,
    'min_months', r.min_months,
    'setup_fee', r.setup_fee,
    'monthly_amount', r.monthly_amount,
    'plan_price', private.org_plan_price(p_org),
    'plan_name', (select p.name from public.plans p where p.key = private.org_plan_key(p_org)),
    -- What the client pays each month now: plan + rent while renting, the plan alone after.
    'monthly_total', private.org_plan_price(p_org) + case when private.org_renting(p_org) then r.monthly_amount else 0 end,
    'currency', coalesce((select b.currency from public.organization_billing b where b.organization_id = p_org), 'usd'),
    'months_paid', least(private.rental_months_paid(p_org), r.months_to_own::integer),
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

-- ------------------------------------------------------------ HQ: start or change a rental (by size)

drop function public.admin_set_rental(uuid, date, integer, integer, integer, integer);

create or replace function public.admin_set_rental(
  p_org uuid,
  p_started_on date,
  p_size text,
  p_setup_fee integer default null,
  p_monthly_amount integer default null,
  p_months_to_own integer default 24,
  p_min_months integer default 12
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
  if p_size = 'custom' and v_monthly < (v_prices ->> 'monthly_min')::integer then
    raise exception 'below_custom_minimum' using errcode = '22023';
  end if;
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

revoke all on function public.admin_set_rental(uuid, date, text, integer, integer, integer, integer) from public, anon;
grant execute on function public.admin_set_rental(uuid, date, text, integer, integer, integer, integer) to authenticated;

-- ------------------------------------------------------------ HQ: the next rental invoice

-- The invoice for the next unpaid month (or the one already waiting for it).
create or replace function public.admin_create_rental_charge(p_org uuid, p_due_date date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.organization_rentals;
  v_month integer;
  v_size text;
  v_plan_name text;
  v_plan_price integer;
  v_currency text;
  v_lines jsonb;
  v_row public.billing_charges;
begin
  perform private.assert_platform_admin();
  perform private.assert_billing_org(p_org);
  select * into r from public.organization_rentals where organization_id = p_org for update;
  if not found or not private.org_renting(p_org) then
    raise exception 'no_active_rental' using errcode = 'PT404';
  end if;
  v_month := private.rental_months_paid(p_org) + 1;

  -- Already issued and not paid yet: the same invoice.
  select * into v_row from public.billing_charges c
  where c.organization_id = p_org and c.rental_month = v_month and c.status in ('due', 'overdue')
  order by c.created_at desc limit 1;
  if found then
    return private.charge_json(v_row) || jsonb_build_object('already', true);
  end if;

  v_size := case r.size when 'showcase' then 'Vitrine' when 'business' then 'Entreprise' else 'Sur mesure' end;
  select p.name into v_plan_name from public.plans p where p.key = private.org_plan_key(p_org);
  v_plan_price := private.org_plan_price(p_org);
  v_currency := coalesce((select b.currency from public.organization_billing b where b.organization_id = p_org), 'usd');

  v_lines := '[]'::jsonb;
  if v_month = 1 and r.setup_fee > 0 then
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'label', 'Mise en ligne de votre site (personnalisation, nom de domaine relié, mise en route)',
      'amount', r.setup_fee));
  end if;
  if v_plan_price > 0 then
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'label', 'Abonnement ' || coalesce(v_plan_name, 'LevelUp') || ' : dashboard et hébergement',
      'amount', v_plan_price));
  end if;
  v_lines := v_lines || jsonb_build_array(jsonb_build_object(
    'label', 'Location du site ' || v_size || ', mois ' || v_month || ' sur ' || r.months_to_own,
    'amount', r.monthly_amount));

  insert into public.billing_charges
    (organization_id, label, description, kind, base_amount, currency, due_date, created_by,
     plan_key, rental_month, lines)
  values (p_org,
    'Location du site, mois ' || v_month || ' sur ' || r.months_to_own,
    case when r.months_to_own - v_month > 0
         then 'Votre site vous appartient dans ' || (r.months_to_own - v_month) || ' mois'
         else 'Dernier mois : votre site vous appartient après ce paiement' end,
    case when v_month = 1 and r.setup_fee > 0 then 'setup' else 'subscription' end,
    (select sum((l ->> 'amount')::integer) from jsonb_array_elements(v_lines) l)::integer,
    v_currency, coalesce(p_due_date, current_date), auth.uid(),
    -- No plan_key: choosing a plan on the billing page voids unpaid plan charges,
    -- and paying one resets an agreed price. billing_rental_paid moves the due date.
    null,
    v_month, v_lines)
  returning * into v_row;

  perform private.hq_log('billing.rental_charge_created', 'organization', p_org::text,
    jsonb_build_object('charge_id', v_row.id, 'month', v_month, 'amount', v_row.base_amount,
      'currency', v_currency));
  return private.charge_json(v_row) || jsonb_build_object('already', false);
end;
$$;

revoke all on function public.admin_create_rental_charge(uuid, date) from public, anon;
grant execute on function public.admin_create_rental_charge(uuid, date) to authenticated;

-- ------------------------------------------------------------ a paid rental month keeps the plan active

create or replace function private.billing_rental_paid()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.organization_billing b
  set status = 'active',
      next_due_date = greatest(coalesce(b.next_due_date, current_date),
                               (coalesce(new.paid_at, now())::date + interval '1 month')::date),
      updated_at = now()
  where b.organization_id = new.organization_id;
  perform private.hq_log('billing.rental_paid', 'organization', new.organization_id::text,
    jsonb_build_object('charge_id', new.id, 'month', new.rental_month, 'amount', new.amount,
      'currency', new.currency));
  return null;
end;
$$;

revoke all on function private.billing_rental_paid() from public, anon, authenticated;

create trigger billing_charges_rental_paid
  after update of status on public.billing_charges
  for each row
  when (new.status = 'paid' and old.status is distinct from 'paid' and new.rental_month is not null)
  execute function private.billing_rental_paid();
