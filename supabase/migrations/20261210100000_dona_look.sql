-- Dona's look on the client's website (docs/dona-plan.md, "Look"): one of 21
-- icons (the LevelUp default or 20 generic ones), the client's own logo, or
-- any colour. Every plan; nothing here turns Dona on.
--
-- The logo is a WebP the dashboard uploaded to the public "brand" bucket under
-- orgs/<the website's organization>/ (storage policies: organization admins).
-- The save function only accepts that exact shape of URL, so the widget never
-- loads an image from anywhere else.

alter table public.dona_settings
  add column icon text not null default 'dona'
    check (icon in ('dona', 'chat', 'messages', 'bot', 'robot', 'sparkles', 'wand', 'headset', 'help',
                    'smile', 'heart', 'star', 'bolt', 'scissors', 'plane', 'calendar', 'home', 'bag',
                    'briefcase', 'school', 'paw')),
  add column logo_url text check (logo_url is null or char_length(logo_url) <= 300),
  add column accent_hex text check (accent_hex is null or accent_hex ~ '^#[0-9a-f]{6}$');

alter table public.dona_settings drop constraint dona_settings_accent_check;
alter table public.dona_settings add constraint dona_settings_accent_check
  check (accent in ('violet', 'blue', 'green', 'rose', 'amber', 'slate', 'custom'));
alter table public.dona_settings add constraint dona_settings_custom_hex_check
  check (accent <> 'custom' or accent_hex is not null);

-- What the widget needs (public: no notes).
create or replace function private.dona_settings_json(p_website_id text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'name', s.name,
    'accent', s.accent,
    'accent_hex', case when s.accent = 'custom' then s.accent_hex end,
    'icon', s.icon,
    'logo', s.logo_url,
    'position', s.position,
    'welcome_en', s.welcome_en,
    'welcome_fr', s.welcome_fr
  )
  from public.dona_settings s where s.website_id = p_website_id;
$$;
revoke all on function private.dona_settings_json(text) from public, anon, authenticated;

-- Replaces the 8-argument version. The new arguments have defaults so a page
-- still open on the previous dashboard keeps saving (with the default look).
drop function public.dona_save_settings(text, boolean, text, text, text, text, text, text);

create function public.dona_save_settings(
  p_website_id text,
  p_enabled boolean,
  p_name text,
  p_accent text,
  p_position text,
  p_welcome_en text,
  p_welcome_fr text,
  p_notes text,
  p_icon text default 'dona',
  p_logo_url text default null,
  p_accent_hex text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_name text;
  v_hex text := lower(nullif(trim(coalesce(p_accent_hex, '')), ''));
  v_logo text := nullif(trim(coalesce(p_logo_url, '')), '');
begin
  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  if v_org is null or not private.has_org_role(v_org, 'editor') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  v_name := coalesce(nullif(private.check_text(p_name, 40, 'name'), ''), 'Dona');
  if p_accent is null or p_accent not in ('violet', 'blue', 'green', 'rose', 'amber', 'slate', 'custom') then
    raise exception 'invalid accent' using errcode = '22023';
  end if;
  if p_accent = 'custom' and (v_hex is null or v_hex !~ '^#[0-9a-f]{6}$') then
    raise exception 'invalid colour' using errcode = '22023';
  end if;
  if p_accent <> 'custom' then
    v_hex := null;
  end if;
  if p_position is null or p_position not in ('right', 'left') then
    raise exception 'invalid position' using errcode = '22023';
  end if;
  if p_icon is null or p_icon not in ('dona', 'chat', 'messages', 'bot', 'robot', 'sparkles', 'wand', 'headset',
      'help', 'smile', 'heart', 'star', 'bolt', 'scissors', 'plane', 'calendar', 'home', 'bag', 'briefcase',
      'school', 'paw') then
    raise exception 'invalid icon' using errcode = '22023';
  end if;
  -- Only this organization's brand folder on this project's storage.
  if v_logo is not null and (
       char_length(v_logo) > 300
       or v_logo !~ ('^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/brand/orgs/' || v_org::text || '/[0-9]{10,16}\.webp$')
     ) then
    raise exception 'invalid logo' using errcode = '22023';
  end if;
  if coalesce(p_enabled, false) and private.dona_monthly_limit(p_website_id) <= 0 then
    raise exception 'plan_limit_reached' using errcode = 'PT402',
      detail = jsonb_build_object('key', 'dona_visitor_conversations_month', 'limit', 0)::text;
  end if;

  insert into public.dona_settings as s (website_id, organization_id, enabled, name, accent, accent_hex, icon,
                                         logo_url, position, welcome_en, welcome_fr, notes, updated_by, updated_at)
  values (p_website_id, v_org, coalesce(p_enabled, false), v_name, p_accent, v_hex, p_icon, v_logo, p_position,
          nullif(private.check_text(p_welcome_en, 200, 'welcome_en'), ''),
          nullif(private.check_text(p_welcome_fr, 200, 'welcome_fr'), ''),
          nullif(private.check_text(p_notes, 4000, 'notes', true), ''),
          auth.uid(), now())
  on conflict (website_id) do update
  set enabled = excluded.enabled, name = excluded.name, accent = excluded.accent, accent_hex = excluded.accent_hex,
      icon = excluded.icon, logo_url = excluded.logo_url, position = excluded.position,
      welcome_en = excluded.welcome_en, welcome_fr = excluded.welcome_fr, notes = excluded.notes,
      updated_by = excluded.updated_by, updated_at = excluded.updated_at;

  return public.dona_get_settings(p_website_id);
end;
$$;
revoke all on function public.dona_save_settings(text, boolean, text, text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.dona_save_settings(text, boolean, text, text, text, text, text, text, text, text, text) to authenticated;
