-- "Je veux ce site" requests.
--
-- On levelup-ecosystem.com a visitor picks a site (a template or one of our
-- projects), creates a free LevelUp account (or signs in), then sends the
-- request from the dashboard: which site, which size, rent (pay over time,
-- Terms 5.8) or buy at once (quoted, Terms 3.7), plus a message. They see the
-- status of their own requests; LevelUp answers from HQ (accept / decline with
-- a reply), and HQ e-mails the answer.
--
-- Written only through the two functions below. Members read their own rows;
-- platform admins read all (HQ, aal2 for the decision).

create table public.site_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  site_slug text not null check (site_slug ~ '^[a-z0-9][a-z0-9-]{0,59}$'),
  site_name text not null check (char_length(site_name) between 1 and 120),
  size text not null check (size in ('showcase', 'business', 'custom')),
  mode text not null check (mode in ('rent', 'buy')),
  business_name text not null check (char_length(business_name) between 2 and 120),
  phone text check (phone is null or char_length(phone) <= 40),
  message text check (message is null or char_length(message) <= 1000),
  locale text not null default 'fr' check (locale in ('fr', 'en')),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  reply text check (reply is null or char_length(reply) <= 2000),
  reviewed_by uuid references auth.users (id) on delete set null,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table public.site_requests is
  '"Je veux ce site" requests from signed-in accounts. Written via submit_site_request / admin_review_site_request only.';

-- One open request per account and site.
create unique index site_requests_one_pending
  on public.site_requests (user_id, site_slug) where status = 'pending';
create index site_requests_user_idx on public.site_requests (user_id, created_at desc);
create index site_requests_status_idx on public.site_requests (status, created_at desc);

alter table public.site_requests enable row level security;

create policy site_requests_own_read on public.site_requests
  for select to authenticated using (user_id = (select auth.uid()));
create policy site_requests_staff_read on public.site_requests
  for select to authenticated using ((select private.is_platform_admin()));

revoke all on public.site_requests from public, anon, authenticated;
grant select on public.site_requests to authenticated;

create trigger site_requests_set_updated_at
  before update on public.site_requests
  for each row execute function private.set_updated_at();

-- HQ audit log: decisions on these requests are logged with target_type 'site_request'.
alter table public.hq_audit_log drop constraint hq_audit_log_target_type_check;
alter table public.hq_audit_log add constraint hq_audit_log_target_type_check check (
  target_type is null or target_type = any (array[
    'organization', 'website', 'project_request', 'contract', 'contract_template', 'session',
    'account', 'staff', 'key', 'export', 'studio_project', 'studio_template', 'access_request',
    'submission', 'appointment', 'waitlist_entry', 'media', 'site_request']));

-- ------------------------------------------------------------ send (account)
-- Returns the request id. Sending again for the same site while it is pending
-- updates that request instead of making a second one.
create or replace function public.submit_site_request(
  p_site_slug text,
  p_site_name text,
  p_size text,
  p_mode text,
  p_business_name text,
  p_phone text default null,
  p_message text default null,
  p_locale text default 'fr'
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_slug text := lower(btrim(coalesce(p_site_slug, '')));
  v_site text;
  v_name text;
  v_phone text;
  v_message text;
  v_id uuid;
begin
  if v_user is null then
    raise exception 'unauthenticated' using errcode = 'PT401';
  end if;
  if not exists (select 1 from auth.users where id = v_user and email_confirmed_at is not null) then
    raise exception 'email not verified' using errcode = 'PT403';
  end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{0,59}$' then
    raise exception 'invalid site' using errcode = '22023';
  end if;
  if p_size is null or p_size not in ('showcase', 'business', 'custom') then
    raise exception 'invalid size' using errcode = '22023';
  end if;
  if p_mode is null or p_mode not in ('rent', 'buy') then
    raise exception 'invalid mode' using errcode = '22023';
  end if;
  v_site := private.check_text(p_site_name, 120, 'site name');
  if v_site is null then
    raise exception 'site name required' using errcode = '22023';
  end if;
  v_name := private.check_text(p_business_name, 120, 'business name');
  if v_name is null or char_length(v_name) < 2 then
    raise exception 'business name required' using errcode = '22023';
  end if;
  v_phone := private.check_text(p_phone, 40, 'phone');
  if v_phone is not null and not private.is_valid_phone(v_phone) then
    raise exception 'Invalid phone number' using errcode = '22023';
  end if;
  v_message := private.check_text(p_message, 1000, 'message', true);

  perform private.hit_rate_limit('site_request', v_user::text, 10, interval '1 hour');

  update public.site_requests
  set site_name = v_site, size = p_size, mode = p_mode, business_name = v_name,
      phone = v_phone, message = v_message,
      locale = case when p_locale = 'en' then 'en' else 'fr' end
  where user_id = v_user and site_slug = v_slug and status = 'pending'
  returning id into v_id;

  if v_id is null then
    insert into public.site_requests
      (user_id, site_slug, site_name, size, mode, business_name, phone, message, locale)
    values
      (v_user, v_slug, v_site, p_size, p_mode, v_name, v_phone, v_message,
       case when p_locale = 'en' then 'en' else 'fr' end)
    returning id into v_id;
  end if;
  return v_id;
end;
$$;

revoke all on function public.submit_site_request(text, text, text, text, text, text, text, text) from public, anon;
grant execute on function public.submit_site_request(text, text, text, text, text, text, text, text) to authenticated;

-- ------------------------------------------------------------ HQ
create or replace function public.admin_list_site_requests()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.assert_platform_admin();
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by (x.status = 'pending') desc, x.created_at desc)
    from (
      select r.id, r.user_id, r.site_slug, r.site_name, r.size, r.mode, r.business_name,
        r.phone, r.message, r.locale, r.status, r.reply, r.created_at, r.reviewed_at,
        u.email, p.full_name
      from public.site_requests r
      join auth.users u on u.id = r.user_id
      left join public.profiles p on p.id = r.user_id
      order by r.created_at desc
      limit 200
    ) as x
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.admin_list_site_requests() from public, anon;
grant execute on function public.admin_list_site_requests() to authenticated;

-- Accept or decline a pending request, with an optional reply shown to the
-- client and e-mailed by HQ. Returns what the e-mail needs.
-- Errors: request_not_found, already_reviewed.
create or replace function public.admin_review_site_request(
  p_id uuid,
  p_accept boolean,
  p_reply text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_req public.site_requests;
  v_reply text;
  v_email text;
begin
  perform private.assert_platform_admin();
  if p_accept is null then
    raise exception 'invalid decision' using errcode = '22023';
  end if;
  v_reply := private.check_text(p_reply, 2000, 'reply', true);

  select * into v_req from public.site_requests where id = p_id for update;
  if not found then
    raise exception 'request_not_found' using errcode = 'PT404';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'already_reviewed' using errcode = 'PT409';
  end if;

  update public.site_requests
  set status = case when p_accept then 'accepted' else 'declined' end,
      reply = v_reply, reviewed_by = auth.uid(), reviewed_at = now()
  where id = p_id
  returning * into v_req;

  select lower(email) into v_email from auth.users where id = v_req.user_id;
  perform private.hq_log(
    case when p_accept then 'site_request.accepted' else 'site_request.declined' end,
    'site_request', p_id::text,
    jsonb_build_object('site', v_req.site_slug, 'size', v_req.size, 'mode', v_req.mode));

  return jsonb_build_object(
    'id', v_req.id, 'status', v_req.status, 'email', v_email, 'locale', v_req.locale,
    'business_name', v_req.business_name, 'site_name', v_req.site_name,
    'size', v_req.size, 'mode', v_req.mode, 'reply', v_req.reply);
end;
$$;

revoke all on function public.admin_review_site_request(uuid, boolean, text) from public, anon;
grant execute on function public.admin_review_site_request(uuid, boolean, text) to authenticated;
