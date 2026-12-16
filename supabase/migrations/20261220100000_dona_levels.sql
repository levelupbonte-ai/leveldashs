-- Dona's brain level per website: fast / balanced / expert.
--
-- One Dona, no add-on (docs/dona-plan.md): the plan decides the highest level a
-- site may use (Essential fast, Pro balanced, Premium expert). The owner picks a
-- level up to that; the database refuses anything above it, and the level used
-- for visitors is clamped to the plan at read time, so a downgrade lowers it on
-- its own. Which models each level runs is the visitor Dona's code, not data.

-- ------------------------------------------------------------ column

alter table public.dona_settings
  add column ai_level text not null default 'fast'
    check (ai_level in ('fast', 'balanced', 'expert'));

-- ------------------------------------------------------------ plan maximum (1 fast, 2 balanced, 3 expert)

update public.plans
set limits = limits || jsonb_build_object('dona_level_max',
  case key when 'starter' then 1 when 'pro' then 2 when 'business' then 3 else 0 end);

create or replace function private.dona_level_rank(p_level text)
returns integer
language sql
immutable
set search_path = ''
as $$
  select case p_level when 'fast' then 1 when 'balanced' then 2 when 'expert' then 3 else 0 end;
$$;

revoke all on function private.dona_level_rank(text) from public, anon, authenticated;

-- Highest level the site's plan allows. A site with a Dona allowance but no
-- level in its plan (custom allowance) still gets fast.
create or replace function private.dona_level_max(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select greatest(
    coalesce((select private.plan_limit(w.organization_id, 'dona_level_max')
              from public.websites w where w.id = p_website_id), 0),
    case when private.dona_monthly_limit(p_website_id) > 0 then 1 else 0 end);
$$;

revoke all on function private.dona_level_max(text) from public, anon, authenticated;

-- The level Dona actually uses: the chosen one, lowered to what the plan allows.
create or replace function private.dona_level(p_website_id text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case least(
      coalesce((select private.dona_level_rank(s.ai_level) from public.dona_settings s
                where s.website_id = p_website_id), 1),
      private.dona_level_max(p_website_id))
    when 3 then 'expert'
    when 2 then 'balanced'
    else 'fast'
  end;
$$;

revoke all on function private.dona_level(text) from public, anon, authenticated;

-- ------------------------------------------------------------ owner: change the level

create or replace function public.dona_set_level(p_website_id text, p_level text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_max integer;
begin
  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  -- editor and up; a suspended client is read-only (has_org_role).
  if v_org is null or not private.has_org_role(v_org, 'editor') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_level is null or private.dona_level_rank(p_level) = 0 then
    raise exception 'invalid level' using errcode = '22023';
  end if;
  v_max := private.dona_level_max(p_website_id);
  if private.dona_level_rank(p_level) > v_max then
    raise exception 'plan_limit_reached' using errcode = 'PT402',
      detail = jsonb_build_object('key', 'dona_level_max', 'limit', v_max)::text;
  end if;

  insert into public.dona_settings as s (website_id, organization_id, ai_level, updated_by, updated_at)
  values (p_website_id, v_org, p_level, auth.uid(), now())
  on conflict (website_id) do update
  set ai_level = excluded.ai_level, updated_by = excluded.updated_by, updated_at = excluded.updated_at;

  return public.dona_get_settings(p_website_id);
end;
$$;

revoke all on function public.dona_set_level(text, text) from public, anon;
grant execute on function public.dona_set_level(text, text) to authenticated;

-- ------------------------------------------------------------ owner: read (adds level, level_max)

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
    'web_used', private.dona_web_used(p_website_id),
    'files_limit', private.dona_files_limit(p_website_id),
    'files_used', private.dona_files_used(p_website_id),
    'files_pdf', private.dona_files_pdf(p_website_id),
    'booking_plan', private.dona_booking_plan(p_website_id),
    'booking_feature', private.website_has_feature(p_website_id, 'bookings'),
    'level', private.dona_level(p_website_id),
    'level_max', private.dona_level_max(p_website_id)
  );
end;
$$;

-- ------------------------------------------------------------ visitor Dona: open (adds level)

create or replace function public.dona_visitor_open(p_key text, p_website_id text, p_conversation uuid, p_visitor text)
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
    'web', private.dona_web_ok(p_website_id),
    'files', case when private.dona_files_used(p_website_id) < private.dona_files_limit(p_website_id)
                  then private.dona_files_kind(p_website_id) else 'none' end,
    'booking', private.dona_booking_ok(p_website_id),
    'forms', private.dona_forms_json(p_website_id),
    'waitlist', private.dona_waitlist_open(p_website_id),
    'level', private.dona_level(p_website_id)
  );
end;
$$;
