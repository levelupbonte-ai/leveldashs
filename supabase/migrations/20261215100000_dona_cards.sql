-- Secure cards in Dona's chat (docs/dona-plan.md, "Secure cards").
-- Like the booking card, Dona only proposes; what the visitor types never
-- goes to the AI.
--
--   * Forms: Dona knows the website's published forms (name and type only).
--     The card shows the form itself, LevelUp's hosted page /f/<id>/embed,
--     in an iframe: answers go straight to Forms in the dashboard.
--   * Waitlist: when the website has the waitlist and it is open, the card
--     takes a name and an e-mail or phone; dona_visitor_waitlist (relay key
--     only, 2 per visitor a day) joins with the usual join_waitlist.
--
-- No new plan limit or switch: they follow the owner's own forms (published
-- or not) and waitlist (open or closed).

create or replace function private.dona_forms_json(p_website_id text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.public_id, 'name', x.name, 'type', x.form_type)), '[]'::jsonb)
  from (
    select f.public_id, f.name, f.form_type
    from public.site_forms f
    where f.website_id = p_website_id and f.status = 'published'
    order by f.updated_at desc
    limit 8
  ) x;
$$;
revoke all on function private.dona_forms_json(text) from public, anon, authenticated;

create or replace function private.dona_waitlist_open(p_website_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.website_has_feature(p_website_id, 'waitlist')
     and coalesce((
       select (s.value ->> 'open')::boolean from public.website_settings s
       where s.website_id = p_website_id and s.key = 'waitlist'
     ), false);
$$;
revoke all on function private.dona_waitlist_open(text) from public, anon, authenticated;

-- The relay joins the waitlist the visitor confirmed in the chat. Relay key only.
create or replace function public.dona_visitor_waitlist(
  p_key text,
  p_website_id text,
  p_visitor text,
  p_name text,
  p_email text default null,
  p_phone text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_website_id is null or not private.dona_available(p_website_id) or not private.dona_waitlist_open(p_website_id) then
    raise exception 'not available' using errcode = 'PT403';
  end if;
  if p_visitor is null or p_visitor !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid visitor' using errcode = '22023';
  end if;
  perform private.hit_rate_limit('dona_waitlist', p_website_id || ':' || p_visitor, 2, interval '1 day');
  return public.join_waitlist(p_website_id, p_name, p_phone, p_email, null, null);
end;
$$;
revoke all on function public.dona_visitor_waitlist(text, text, text, text, text, text) from public;
grant execute on function public.dona_visitor_waitlist(text, text, text, text, text, text) to anon, authenticated;

-- Same as before, plus `forms` and `waitlist` (Dona may propose those cards).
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
    'web', private.dona_web_ok(p_website_id),
    'files', case when private.dona_files_used(p_website_id) < private.dona_files_limit(p_website_id)
                  then private.dona_files_kind(p_website_id) else 'none' end,
    'booking', private.dona_booking_ok(p_website_id),
    'forms', private.dona_forms_json(p_website_id),
    'waitlist', private.dona_waitlist_open(p_website_id)
  );
end;
$$;
revoke all on function public.dona_visitor_open(text, text, uuid, text) from public;
grant execute on function public.dona_visitor_open(text, text, uuid, text) to anon, authenticated;
