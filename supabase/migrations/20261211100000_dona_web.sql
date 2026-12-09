-- Dona searches the web (docs/dona-plan.md, "Web search"): Gemini with Google
-- Search grounding answers general questions with fresh, cited sources. The
-- business's own information always wins; the web only fills the gaps.
--
--   * Plan limit `dona_web_searches_month`: Free 0, Essential 0, Pro 300,
--     Premium 1,500 answers that actually searched (Google bills per search).
--   * The owner's switch: dona_settings.web_search (on by default, used only
--     when the plan allows it and searches are left this month).
--   * The relay (showcase server, relay key only) asks dona_visitor_open, which
--     now says `web: true|false`, and counts a search with dona_visitor_web_used.

update public.plans
set limits = limits || jsonb_build_object('dona_web_searches_month',
  case key when 'pro' then 300 when 'business' then 1500 else 0 end);

alter table public.dona_settings add column web_search boolean not null default true;

create table private.dona_web_searches (
  id bigint generated always as identity primary key,
  website_id text not null references public.websites (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index dona_web_searches_site_time on private.dona_web_searches (website_id, created_at);
alter table private.dona_web_searches enable row level security;

create or replace function private.dona_web_limit(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select private.plan_limit(w.organization_id, 'dona_web_searches_month')
     from public.websites w where w.id = p_website_id),
    0);
$$;
revoke all on function private.dona_web_limit(text) from public, anon, authenticated;

create or replace function private.dona_web_used(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from private.dona_web_searches d
  where d.website_id = p_website_id
    and d.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';
$$;
revoke all on function private.dona_web_used(text) from public, anon, authenticated;

-- Dona may search the web on this website right now.
create or replace function private.dona_web_ok(p_website_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select s.web_search from public.dona_settings s where s.website_id = p_website_id), false)
    and private.dona_web_used(p_website_id) < private.dona_web_limit(p_website_id);
$$;
revoke all on function private.dona_web_ok(text) from public, anon, authenticated;

-- The relay counts an answer that searched. Relay key only.
create or replace function public.dona_visitor_web_used(p_key text, p_website_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_website_id is null or not private.dona_available(p_website_id) then
    raise exception 'not available' using errcode = 'PT403';
  end if;
  insert into private.dona_web_searches (website_id) values (p_website_id);
end;
$$;
revoke all on function public.dona_visitor_web_used(text, text) from public;
grant execute on function public.dona_visitor_web_used(text, text) to anon, authenticated;

-- Same as before, plus `web`.
create or replace function public.dona_visitor_open(
  p_key text,
  p_website_id text,
  p_conversation uuid,
  p_visitor text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_turns integer;
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_website_id is null or p_website_id !~ '^ws_[a-z0-9]{8,32}$' or not private.is_website_live(p_website_id) then
    raise exception 'Website not found' using errcode = 'PT404';
  end if;
  if p_visitor is null or p_visitor !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid visitor' using errcode = '22023';
  end if;
  perform private.assert_origin_allowed(p_website_id);
  if not private.dona_available(p_website_id) then
    return jsonb_build_object('ok', false, 'reason', 'off');
  end if;

  if p_conversation is not null then
    select d.turns into v_turns from private.dona_conversations d
    where d.conversation_id = p_conversation and d.website_id = p_website_id and d.visitor_hash = p_visitor;
    if v_turns is null then
      raise exception 'not found' using errcode = 'PT404';
    end if;
    if v_turns >= 20 then
      return jsonb_build_object('ok', false, 'reason', 'long');
    end if;
  else
    if private.dona_monthly_used(p_website_id) >= private.dona_monthly_limit(p_website_id) then
      return jsonb_build_object('ok', false, 'reason', 'quota');
    end if;
    if (select count(*) from private.dona_conversations d
        where d.website_id = p_website_id and d.visitor_hash = p_visitor
          and d.created_at > now() - interval '1 hour') >= 3 then
      raise exception 'rate limited' using errcode = 'PT429';
    end if;
  end if;

  return jsonb_build_object(
    'ok', true,
    'settings', private.dona_settings_json(p_website_id),
    'notes', (select s.notes from public.dona_settings s where s.website_id = p_website_id),
    'web', private.dona_web_ok(p_website_id)
  );
end;
$$;
revoke all on function public.dona_visitor_open(text, text, uuid, text) from public;
grant execute on function public.dona_visitor_open(text, text, uuid, text) to anon, authenticated;

-- Same as before, plus the web search amount.
create or replace function public.dona_get_settings(p_website_id text)
returns jsonb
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
    raise exception 'not found' using errcode = 'PT404';
  end if;
  return jsonb_build_object(
    'settings', (select to_jsonb(s) - 'organization_id' - 'updated_by' from public.dona_settings s where s.website_id = p_website_id),
    'limit', private.dona_monthly_limit(p_website_id),
    'used', private.dona_monthly_used(p_website_id),
    'paused', coalesce((select paused from private.dona_switch where id = 1), false),
    'live', private.dona_available(p_website_id),
    'web_limit', private.dona_web_limit(p_website_id),
    'web_used', private.dona_web_used(p_website_id)
  );
end;
$$;
revoke all on function public.dona_get_settings(text) from public, anon;
grant execute on function public.dona_get_settings(text) to authenticated;

-- Replaces the 11-argument version (the new argument has a default, so a
-- page still open on the previous dashboard keeps saving).
drop function public.dona_save_settings(text, boolean, text, text, text, text, text, text, text, text, text);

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
  p_accent_hex text default null,
  p_web_search boolean default true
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
                                         logo_url, position, welcome_en, welcome_fr, notes, web_search, updated_by, updated_at)
  values (p_website_id, v_org, coalesce(p_enabled, false), v_name, p_accent, v_hex, p_icon, v_logo, p_position,
          nullif(private.check_text(p_welcome_en, 200, 'welcome_en'), ''),
          nullif(private.check_text(p_welcome_fr, 200, 'welcome_fr'), ''),
          nullif(private.check_text(p_notes, 4000, 'notes', true), ''),
          coalesce(p_web_search, true), auth.uid(), now())
  on conflict (website_id) do update
  set enabled = excluded.enabled, name = excluded.name, accent = excluded.accent, accent_hex = excluded.accent_hex,
      icon = excluded.icon, logo_url = excluded.logo_url, position = excluded.position,
      welcome_en = excluded.welcome_en, welcome_fr = excluded.welcome_fr, notes = excluded.notes, web_search = excluded.web_search,
      updated_by = excluded.updated_by, updated_at = excluded.updated_at;

  return public.dona_get_settings(p_website_id);
end;
$$;
revoke all on function public.dona_save_settings(text, boolean, text, text, text, text, text, text, text, text, text, boolean) from public, anon;
grant execute on function public.dona_save_settings(text, boolean, text, text, text, text, text, text, text, text, text, boolean) to authenticated;
