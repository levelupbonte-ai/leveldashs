-- AI temperature, set by the LevelUp team in the dashboard (AI brain page).
-- Low = steady, predictable answers; high = more varied and creative ones.
-- One value per AI; the apps read it at most once a minute and fall back to
-- their defaults on any failure. Written by platform admins only.

create table if not exists public.ai_settings (
  key text primary key check (key in ('studio_chat', 'studio_build', 'dona_site', 'dona_visitor')),
  temperature numeric(3, 2) not null check (temperature between 0 and 1.2),
  updated_by uuid default auth.uid() references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);

insert into public.ai_settings (key, temperature) values
  ('studio_chat', 0.6),
  ('studio_build', 0.7),
  ('dona_site', 0.4),
  ('dona_visitor', 0.3)
on conflict (key) do nothing;

alter table public.ai_settings enable row level security;

create policy ai_settings_admin_select on public.ai_settings for select to authenticated using (private.is_platform_admin());
create policy ai_settings_admin_update on public.ai_settings for update to authenticated using (private.is_platform_admin()) with check (private.is_platform_admin());

revoke all on public.ai_settings from anon, authenticated;
grant select, update (temperature) on public.ai_settings to authenticated;

create or replace function private.ai_settings_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$$;
create trigger ai_settings_touch before update on public.ai_settings for each row execute function private.ai_settings_touch();

-- LevelStudio (service role): every temperature.
create or replace function public.ai_temperatures()
returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(s.key, s.temperature), '{}'::jsonb) from public.ai_settings s;
$$;
revoke all on function public.ai_temperatures() from public, anon, authenticated;
grant execute on function public.ai_temperatures() to service_role;

-- The showcase relay (Dona key): the temperatures of Dona on websites.
create or replace function public.dona_ai_temperatures(p_key text)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return (select coalesce(jsonb_object_agg(s.key, s.temperature), '{}'::jsonb) from public.ai_settings s where s.key in ('dona_site', 'dona_visitor'));
end;
$$;
revoke all on function public.dona_ai_temperatures(text) from public;
grant execute on function public.dona_ai_temperatures(text) to anon, authenticated;
