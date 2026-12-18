-- Meta Pixel on the client's website (Pro and Premium).
--
-- The owner pastes the Pixel ID (a number from Meta Events Manager) in the
-- dashboard (Statistics page) and turns it on. The LevelUp tag (levelup.js)
-- reads it through public.get_site_meta_pixel and loads Meta's script only
-- after the visitor accepts (consent banner), never before.
--
--   * Plan limit `meta_pixel` (1 = on): Pro and Premium. Checked live, so a
--     downgrade stops the pixel without touching the saved ID.
--   * Writes only through public.set_site_meta_pixel (admins of the
--     organization). Members read their own row (RLS).
--   * The Pixel ID is not a secret (Meta puts it in the page), but it is
--     strictly checked: digits only.

update public.plans
set limits = limits || jsonb_build_object(
  'meta_pixel', case key when 'pro' then 1 when 'business' then 1 else 0 end);

create table public.site_meta_pixels (
  website_id text primary key references public.websites (id) on delete cascade,
  organization_id uuid not null references public.organizations (id) on delete cascade,
  pixel_id text not null constraint site_meta_pixels_pixel_id_check check (pixel_id ~ '^[0-9]{10,20}$'),
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users (id) on delete set null
);
create index site_meta_pixels_org on public.site_meta_pixels (organization_id);

alter table public.site_meta_pixels enable row level security;
revoke all on table public.site_meta_pixels from anon, authenticated;
grant select on table public.site_meta_pixels to authenticated;

create policy site_meta_pixels_member_read on public.site_meta_pixels
  for select to authenticated
  using ((select private.has_org_role(organization_id, 'viewer')));

-- Whether the website's plan includes the Meta Pixel.
create or replace function private.meta_pixel_plan(p_website_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select private.plan_limit(w.organization_id, 'meta_pixel')
     from public.websites w where w.id = p_website_id),
    0) > 0;
$$;
revoke all on function private.meta_pixel_plan(text) from public, anon, authenticated;

-- Dashboard: the plan answer for the page (locked card on Free / Essential).
create or replace function public.meta_pixel_allowed(p_website_id text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_org uuid;
begin
  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  if v_org is null or not private.has_org_role(v_org, 'viewer') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  return private.meta_pixel_plan(p_website_id);
end;
$$;
revoke all on function public.meta_pixel_allowed(text) from public, anon;
grant execute on function public.meta_pixel_allowed(text) to authenticated;

-- Dashboard: save, switch or remove (empty ID) the website's Pixel.
create or replace function public.set_site_meta_pixel(
  p_website_id text,
  p_pixel_id text,
  p_enabled boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_id text := nullif(btrim(coalesce(p_pixel_id, '')), '');
  v_row public.site_meta_pixels;
begin
  if (select auth.uid()) is null then
    raise exception 'not signed in' using errcode = 'PT401';
  end if;
  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  if v_org is null or not private.has_org_role(v_org, 'admin') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  perform private.hit_rate_limit('meta_pixel_set', (select auth.uid())::text, 30, interval '1 hour');

  if v_id is null then
    delete from public.site_meta_pixels where website_id = p_website_id;
    return null;
  end if;
  if octet_length(v_id) > 20 or v_id !~ '^[0-9]{10,20}$' then
    raise exception 'Invalid Pixel ID' using errcode = '22023';
  end if;
  if coalesce(p_enabled, true) and not private.meta_pixel_plan(p_website_id) then
    raise exception 'plan' using errcode = 'PT402',
      detail = jsonb_build_object('key', 'meta_pixel', 'limit', 0)::text;
  end if;

  insert into public.site_meta_pixels (website_id, organization_id, pixel_id, enabled, updated_at, updated_by)
  values (p_website_id, v_org, v_id, coalesce(p_enabled, true), now(), (select auth.uid()))
  on conflict (website_id) do update set
    pixel_id = excluded.pixel_id, enabled = excluded.enabled,
    updated_at = now(), updated_by = excluded.updated_by
  returning * into v_row;

  return jsonb_build_object('pixel_id', v_row.pixel_id, 'enabled', v_row.enabled, 'updated_at', v_row.updated_at);
end;
$$;
revoke all on function public.set_site_meta_pixel(text, text, boolean) from public, anon;
grant execute on function public.set_site_meta_pixel(text, text, boolean) to authenticated;

-- The LevelUp tag (through the showcase API): the Pixel ID to load, or null.
-- Only for a live website, with the switch on and a plan that includes it.
create or replace function public.get_site_meta_pixel(p_website_id text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.pixel_id
  from public.site_meta_pixels p
  where p_website_id ~ '^ws_[a-z0-9]{8,32}$'
    and p.website_id = p_website_id
    and p.enabled
    and private.is_website_live(p.website_id)
    and private.meta_pixel_plan(p.website_id);
$$;
revoke all on function public.get_site_meta_pixel(text) from public;
grant execute on function public.get_site_meta_pixel(text) to anon, authenticated;
