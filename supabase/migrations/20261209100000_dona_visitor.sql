-- Dona for visitors (docs/dona-plan.md, lot 2): the floating assistant the
-- LevelUp tag shows on a client's own website.
--
--   * public.dona_settings: one row per website (the owner's switch, look and
--     notes). Read by the organization (RLS); written through dona_save_settings
--     (editor and above).
--   * Monthly amount: plan limit `dona_visitor_conversations_month` (Free 0,
--     Essential 100, Pro 500, Premium 2,000), or a per-website allowance set by
--     LevelUp (private.dona_allowance, for tests on our own sites).
--   * Conversations land in Messages as visitor conversations; Dona's answers
--     are chat_messages of the new kind 'dona'.
--   * The answers are written by the LevelUp public API (showcase server) only:
--     the visitor RPCs require the Dona relay key, whose hash only is stored
--     (private.dona_relay_keys, created with private.dona_relay_key_new()).
--     Without a key, visitor Dona simply stays off.
--   * Off switches: the owner's setting, private.dona_switch (LevelUp pauses
--     every visitor Dona), and the existing security lockdowns.

-- ------------------------------------------------------------ chat messages

alter table public.chat_messages drop constraint chat_messages_kind_check;
alter table public.chat_messages
  add constraint chat_messages_kind_check check (kind in ('message', 'note', 'visitor', 'dona'));
alter table public.chat_messages drop constraint chat_messages_check1;
alter table public.chat_messages
  add constraint chat_messages_check1
  check (kind not in ('visitor', 'dona') or (sender_user_id is null and sender_label is not null));

-- ------------------------------------------------------------ plan amounts

update public.plans
set limits = limits || jsonb_build_object('dona_visitor_conversations_month',
  case key when 'starter' then 100 when 'pro' then 500 when 'business' then 2000 else 0 end);

-- ------------------------------------------------------------ settings

create table public.dona_settings (
  website_id text primary key references public.websites (id) on delete cascade,
  organization_id uuid not null references public.organizations (id) on delete cascade,
  enabled boolean not null default false,
  name text not null default 'Dona' check (char_length(name) between 1 and 40),
  accent text not null default 'violet'
    check (accent in ('violet', 'blue', 'green', 'rose', 'amber', 'slate')),
  position text not null default 'right' check (position in ('right', 'left')),
  welcome_en text check (welcome_en is null or char_length(welcome_en) <= 200),
  welcome_fr text check (welcome_fr is null or char_length(welcome_fr) <= 200),
  notes text check (notes is null or char_length(notes) <= 4000),
  updated_by uuid references auth.users (id) on delete set null,
  updated_at timestamptz not null default now()
);
create index dona_settings_org_idx on public.dona_settings (organization_id);

alter table public.dona_settings enable row level security;
revoke all on public.dona_settings from anon;
revoke insert, update, delete, truncate, references, trigger on public.dona_settings from authenticated;
grant select on public.dona_settings to authenticated;

create policy dona_settings_read on public.dona_settings
  for select to authenticated
  using (private.has_org_role(organization_id, 'viewer'));

-- LevelUp's own allowance for a website (wins over the plan; tests, gifts).
create table private.dona_allowance (
  website_id text primary key references public.websites (id) on delete cascade,
  conversations_month integer not null check (conversations_month >= 0),
  note text check (note is null or char_length(note) <= 200),
  updated_at timestamptz not null default now()
);
revoke all on private.dona_allowance from public, anon, authenticated;

-- One row: LevelUp pauses every visitor Dona (cost or abuse).
create table private.dona_switch (
  id smallint primary key default 1 check (id = 1),
  paused boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into private.dona_switch (id, paused) values (1, false) on conflict do nothing;
revoke all on private.dona_switch from public, anon, authenticated;

-- Relay key of the LevelUp public API (hash only).
create table private.dona_relay_keys (
  id uuid primary key default gen_random_uuid(),
  key_hash bytea not null unique,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);
revoke all on private.dona_relay_keys from public, anon, authenticated;

-- Dona conversations (quota and per-conversation limits).
create table private.dona_conversations (
  conversation_id uuid primary key references public.chat_conversations (id) on delete cascade,
  website_id text not null references public.websites (id) on delete cascade,
  visitor_hash text not null check (visitor_hash ~ '^[0-9a-f]{64}$'),
  turns integer not null default 0,
  created_at timestamptz not null default now()
);
create index dona_conversations_site_idx on private.dona_conversations (website_id, created_at desc);
revoke all on private.dona_conversations from public, anon, authenticated;

-- ------------------------------------------------------------ helpers

-- New relay key: returned once (put it in the showcase's DONA_RELAY_KEY, Vercel,
-- Sensitive), older keys revoked. Run in the SQL editor only.
create or replace function private.dona_relay_key_new()
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_key text := 'dona_' || encode(extensions.gen_random_bytes(32), 'hex');
begin
  update private.dona_relay_keys set revoked_at = now() where revoked_at is null;
  insert into private.dona_relay_keys (key_hash) values (extensions.digest(v_key, 'sha256'));
  return v_key;
end;
$$;
revoke all on function private.dona_relay_key_new() from public, anon, authenticated;

create or replace function private.dona_key_ok(p_key text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_key is not null and char_length(p_key) between 20 and 200 and exists (
    select 1 from private.dona_relay_keys k
    where k.revoked_at is null and k.key_hash = extensions.digest(p_key, 'sha256')
  );
$$;
revoke all on function private.dona_key_ok(text) from public, anon, authenticated;

-- Conversations a website may start this month (UTC calendar month).
create or replace function private.dona_monthly_limit(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.conversations_month from private.dona_allowance a where a.website_id = p_website_id),
    (select private.plan_limit(w.organization_id, 'dona_visitor_conversations_month')
     from public.websites w where w.id = p_website_id),
    0);
$$;
revoke all on function private.dona_monthly_limit(text) from public, anon, authenticated;

create or replace function private.dona_monthly_used(p_website_id text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from private.dona_conversations d
  where d.website_id = p_website_id
    and d.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';
$$;
revoke all on function private.dona_monthly_used(text) from public, anon, authenticated;

-- Dona may talk on this website right now (owner switch, plan, pauses).
create or replace function private.dona_available(p_website_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.is_website_live(p_website_id)
    and exists (select 1 from public.dona_settings s where s.website_id = p_website_id and s.enabled)
    and private.dona_monthly_limit(p_website_id) > 0
    and not coalesce((select paused from private.dona_switch where id = 1), false)
    and not private.lockdown_public(p_website_id);
$$;
revoke all on function private.dona_available(text) from public, anon, authenticated;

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
    'position', s.position,
    'welcome_en', s.welcome_en,
    'welcome_fr', s.welcome_fr
  )
  from public.dona_settings s where s.website_id = p_website_id;
$$;
revoke all on function private.dona_settings_json(text) from public, anon, authenticated;

-- ------------------------------------------------------------ public (tag)

-- The look the tag needs to show Dona; null when she is off. No secret, no notes.
create or replace function public.get_dona_public(p_website_id text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when p_website_id ~ '^ws_[a-z0-9]{8,32}$' and private.dona_available(p_website_id)
      then private.dona_settings_json(p_website_id)
  end;
$$;
revoke all on function public.get_dona_public(text) from public;
grant execute on function public.get_dona_public(text) to anon, authenticated;

-- ------------------------------------------------------------ relay (API server)

-- Before an answer: checks everything and returns what Dona needs (look and the
-- owner's notes). p_conversation null = a new conversation (counts this month).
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
    'notes', (select s.notes from public.dona_settings s where s.website_id = p_website_id)
  );
end;
$$;
revoke all on function public.dona_visitor_open(text, text, uuid, text) from public;
grant execute on function public.dona_visitor_open(text, text, uuid, text) to anon, authenticated;

-- After an answer: saves the visitor's question and Dona's reply in Messages.
-- Returns the conversation id (new one on the first turn).
create or replace function public.dona_visitor_record(
  p_key text,
  p_website_id text,
  p_conversation uuid,
  p_visitor text,
  p_lang text,
  p_question text,
  p_reply text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_conv uuid := p_conversation;
  v_name text;
  v_question text;
  v_reply text;
  v_label text := case when p_lang = 'fr' then 'Visiteur' else 'Visitor' end;
  v_turns integer;
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_website_id is null or p_website_id !~ '^ws_[a-z0-9]{8,32}$' or not private.dona_available(p_website_id) then
    raise exception 'not available' using errcode = 'PT403';
  end if;
  if p_visitor is null or p_visitor !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid visitor' using errcode = '22023';
  end if;
  v_question := private.check_text(p_question, 1000, 'message', true);
  -- Dona's own text: cleaned and capped (never treated as HTML by any reader).
  v_reply := left(private.clean_text(p_reply, 100000), 4000);
  if v_question is null or v_reply is null or btrim(v_reply) = '' then
    raise exception 'A message is required' using errcode = '22023';
  end if;

  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  select s.name into v_name from public.dona_settings s where s.website_id = p_website_id;

  perform pg_advisory_xact_lock(hashtextextended('dona:' || p_website_id, 0));

  if v_conv is null then
    if private.dona_monthly_used(p_website_id) >= private.dona_monthly_limit(p_website_id) then
      raise exception 'monthly amount reached' using errcode = 'PT429';
    end if;
    insert into public.chat_conversations (organization_id, website_id, kind, title)
    values (v_org, p_website_id, 'visitor', left(v_label || ' · ' || v_name, 120))
    returning id into v_conv;
    insert into public.chat_visitors (conversation_id, organization_id, website_id)
    values (v_conv, v_org, p_website_id);
    insert into private.dona_conversations (conversation_id, website_id, visitor_hash)
    values (v_conv, p_website_id, p_visitor);
  else
    select d.turns into v_turns from private.dona_conversations d
    where d.conversation_id = v_conv and d.website_id = p_website_id and d.visitor_hash = p_visitor
    for update;
    if v_turns is null then
      raise exception 'not found' using errcode = 'PT404';
    end if;
    if v_turns >= 20 then
      raise exception 'conversation too long' using errcode = 'PT429';
    end if;
  end if;

  insert into public.chat_messages (conversation_id, organization_id, kind, sender_label, body_ciphertext, body_key, created_at)
  values (v_conv, v_org, 'visitor', v_label, private.chat_encrypt(v_question, private.chat_key(1)), 1, clock_timestamp());
  insert into public.chat_messages (conversation_id, organization_id, kind, sender_label, body_ciphertext, body_key, created_at)
  values (v_conv, v_org, 'dona', v_name, private.chat_encrypt(v_reply, private.chat_key(1)), 1,
          clock_timestamp() + interval '1 millisecond');

  update private.dona_conversations set turns = turns + 1 where conversation_id = v_conv;
  update public.chat_conversations set last_message_at = now(), resolved_at = null where id = v_conv;
  return jsonb_build_object('conversation', v_conv);
end;
$$;
revoke all on function public.dona_visitor_record(text, text, uuid, text, text, text, text) from public;
grant execute on function public.dona_visitor_record(text, text, uuid, text, text, text, text) to anon, authenticated;

-- The visitor leaves a name, an e-mail and a message for the team (Dona's
-- hand-over, or the fallback form when Dona rests). Same conversation when
-- there is one, so the owner reads everything together and answers by e-mail.
create or replace function public.dona_visitor_contact(
  p_key text,
  p_website_id text,
  p_conversation uuid,
  p_visitor text,
  p_lang text,
  p_name text,
  p_email text,
  p_message text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_name text;
  v_email text;
  v_message text;
  v_conv uuid;
begin
  if not private.dona_key_ok(p_key) then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if p_website_id is null or p_website_id !~ '^ws_[a-z0-9]{8,32}$' or not private.is_website_live(p_website_id) then
    raise exception 'Website not found' using errcode = 'PT404';
  end if;
  if private.lockdown_public(p_website_id) then
    raise exception 'paused' using errcode = 'PT403';
  end if;
  if p_visitor is null or p_visitor !~ '^[0-9a-f]{64}$' then
    raise exception 'invalid visitor' using errcode = '22023';
  end if;
  perform private.assert_origin_allowed(p_website_id);
  perform private.hit_rate_limit('dona_contact', p_visitor, 5, interval '1 hour');
  perform private.hit_rate_limit('dona_contact_site', p_website_id, 200, interval '1 hour');

  v_name := private.check_text(p_name, 120, 'name');
  v_email := lower(private.check_text(p_email, 254, 'email'));
  v_message := private.check_text(p_message, 2000, 'message', true);
  if v_email is null or not private.is_valid_email(v_email) then
    raise exception 'Invalid email address' using errcode = '22023';
  end if;
  if v_message is null then
    raise exception 'A message is required' using errcode = '22023';
  end if;

  select w.organization_id into v_org from public.websites w where w.id = p_website_id;

  if p_conversation is not null then
    select d.conversation_id into v_conv from private.dona_conversations d
    where d.conversation_id = p_conversation and d.website_id = p_website_id and d.visitor_hash = p_visitor;
  end if;

  if v_conv is null then
    -- No Dona conversation: the usual visitor message path.
    v_conv := private.chat_ingest_visitor(p_website_id, v_name, v_email, null, v_message);
  else
    update public.chat_visitors
    set name = coalesce(v_name, name), email = v_email
    where conversation_id = v_conv;
    update public.chat_conversations
    set title = left(coalesce(v_name, v_email), 120), last_message_at = now(), resolved_at = null
    where id = v_conv;
    insert into public.chat_messages (conversation_id, organization_id, kind, sender_label, body_ciphertext, body_key)
    values (v_conv, v_org, 'visitor', left(coalesce(v_name, v_email), 120),
            private.chat_encrypt(v_message, private.chat_key(1)), 1);
  end if;
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.dona_visitor_contact(text, text, uuid, text, text, text, text, text) from public;
grant execute on function public.dona_visitor_contact(text, text, uuid, text, text, text, text, text) to anon, authenticated;

-- ------------------------------------------------------------ dashboard

-- Settings, the monthly amount and what is used, for the Dona page.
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
    'live', private.dona_available(p_website_id)
  );
end;
$$;
revoke all on function public.dona_get_settings(text) from public, anon;
grant execute on function public.dona_get_settings(text) to authenticated;

create or replace function public.dona_save_settings(
  p_website_id text,
  p_enabled boolean,
  p_name text,
  p_accent text,
  p_position text,
  p_welcome_en text,
  p_welcome_fr text,
  p_notes text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_org uuid;
  v_name text;
begin
  select w.organization_id into v_org from public.websites w where w.id = p_website_id;
  if v_org is null or not private.has_org_role(v_org, 'editor') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  v_name := coalesce(nullif(private.check_text(p_name, 40, 'name'), ''), 'Dona');
  if p_accent is null or p_accent not in ('violet', 'blue', 'green', 'rose', 'amber', 'slate') then
    raise exception 'invalid accent' using errcode = '22023';
  end if;
  if p_position is null or p_position not in ('right', 'left') then
    raise exception 'invalid position' using errcode = '22023';
  end if;
  if coalesce(p_enabled, false) and private.dona_monthly_limit(p_website_id) <= 0 then
    raise exception 'plan_limit_reached' using errcode = 'PT402',
      detail = jsonb_build_object('key', 'dona_visitor_conversations_month', 'limit', 0)::text;
  end if;

  insert into public.dona_settings as s (website_id, organization_id, enabled, name, accent, position,
                                         welcome_en, welcome_fr, notes, updated_by, updated_at)
  values (p_website_id, v_org, coalesce(p_enabled, false), v_name, p_accent, p_position,
          nullif(private.check_text(p_welcome_en, 200, 'welcome_en'), ''),
          nullif(private.check_text(p_welcome_fr, 200, 'welcome_fr'), ''),
          nullif(private.check_text(p_notes, 4000, 'notes', true), ''),
          auth.uid(), now())
  on conflict (website_id) do update
  set enabled = excluded.enabled, name = excluded.name, accent = excluded.accent,
      position = excluded.position, welcome_en = excluded.welcome_en, welcome_fr = excluded.welcome_fr,
      notes = excluded.notes, updated_by = excluded.updated_by, updated_at = excluded.updated_at;

  return public.dona_get_settings(p_website_id);
end;
$$;
revoke all on function public.dona_save_settings(text, boolean, text, text, text, text, text, text) from public, anon;
grant execute on function public.dona_save_settings(text, boolean, text, text, text, text, text, text) to authenticated;
