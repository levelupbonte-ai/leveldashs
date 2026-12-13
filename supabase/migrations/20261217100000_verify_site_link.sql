-- A connected site must be proven, and its owner can change its address.
--
-- Until now "Connect your site" accepted any address (youtube.com, somebody
-- else's shop…) and the site was live at once. From here:
--   * an address counts only once LevelUp's own server found the site's LevelUp
--     line on that address, or its DNS record (src/features/site/server/
--     verify-link.ts). A visit report (tag_ping) is not a proof: the Origin
--     header can be forged outside a browser;
--   * until then nothing of the site answers publicly (is_website_live);
--   * addresses nobody can own (social networks, marketplaces…) are refused;
--   * an unproven address does not reserve the name: the real owner can still
--     connect it;
--   * owners and admins change the address whenever they want. The old one stops
--     working at once and the new one has to be proven.
-- Sites built or connected by LevelUp staff (any other site_type) are trusted.

alter table public.websites add column if not exists domain_verified_at timestamptz;
comment on column public.websites.domain_verified_at is
  'When primary_domain was proven to belong to the organization. Null = not proven yet: the site is not live.';

-- Before the trigger exists, so updated rows keep it simple: staff sites are trusted.
update public.websites set domain_verified_at = created_at
where primary_domain is not null and domain_verified_at is null
  and site_type is distinct from 'connected';

create or replace function private.websites_domain_proof()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.primary_domain is null then
    new.domain_verified_at := null;
  elsif new.site_type is distinct from 'connected' then
    new.domain_verified_at := coalesce(new.domain_verified_at, now());
  elsif tg_op = 'INSERT' then
    new.domain_verified_at := null;
  elsif new.primary_domain is distinct from old.primary_domain
     or old.site_type is distinct from 'connected' then
    new.domain_verified_at := null;
  end if;
  return new;
end;
$$;
revoke all on function private.websites_domain_proof() from public, anon, authenticated;

drop trigger if exists websites_domain_proof on public.websites;
create trigger websites_domain_proof
before insert or update of primary_domain, site_type, domain_verified_at on public.websites
for each row execute function private.websites_domain_proof();

-- One proven site per address (it was: one site per address, proven or not).
alter table public.websites drop constraint if exists websites_primary_domain_key;
create unique index if not exists websites_proven_domain_key on public.websites (primary_domain)
where domain_verified_at is not null and status <> 'archived';
create index if not exists websites_primary_domain_idx on public.websites (primary_domain);

-- Every check or change of an address, for the hourly limits.
create table if not exists private.site_link_attempts (
  id bigint generated always as identity primary key,
  website_id text not null references public.websites (id) on delete cascade,
  user_id uuid not null,
  kind text not null check (kind in ('check', 'change')),
  created_at timestamptz not null default now()
);
alter table private.site_link_attempts enable row level security;
revoke all on private.site_link_attempts from public, anon, authenticated;
create index if not exists site_link_attempts_user_idx on private.site_link_attempts (user_id, kind, created_at);

-- "https://www.Example.com/contact?x" -> "example.com"; refuses what cannot be
-- somebody's own website.
create or replace function private.clean_site_domain(p_domain text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := lower(btrim(coalesce(p_domain, '')));
begin
  v := regexp_replace(v, '^[a-z][a-z0-9+.-]*://', '');
  v := split_part(split_part(split_part(v, '/', 1), '?', 1), '#', 1);
  v := split_part(v, ':', 1);
  v := rtrim(regexp_replace(v, '^www\.', ''), '.');
  if length(v) > 253
     or v !~ '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'
     -- LevelUp's own addresses are not "an existing site".
     or v ~ '(^|\.)(levelup-ecosystem\.com|levelstudio\.page)$' then
    raise exception 'invalid_domain' using errcode = '22023';
  end if;
  -- Pages on these belong to the platform, whatever the subdomain.
  if v ~ ('(^|\.)(youtube\.com|youtu\.be|tiktok\.com|instagram\.com|facebook\.com|fb\.com|fb\.me|messenger\.com|threads\.(net|com)|'
       || 'whatsapp\.com|wa\.me|twitter\.com|x\.com|t\.co|linkedin\.com|pinterest\.[a-z]{2,3}(\.[a-z]{2})?|snapchat\.com|reddit\.com|discord\.(com|gg)|'
       || 'telegram\.org|t\.me|twitch\.tv|vimeo\.com|dailymotion\.com|spotify\.com|soundcloud\.com|netflix\.com|onlyfans\.com|patreon\.com|'
       || 'linktr\.ee|beacons\.ai|bit\.ly|google\.[a-z]{2,3}(\.[a-z]{2})?|goo\.gl|gmail\.com|bing\.com|yahoo\.[a-z]{2,3}(\.[a-z]{2})?|apple\.com|icloud\.com|microsoft\.com|'
       || 'live\.com|outlook\.com|openai\.com|chatgpt\.com|wikipedia\.org|amazon\.[a-z]{2,3}(\.[a-z]{2})?|ebay\.[a-z]{2,3}(\.[a-z]{2})?|etsy\.com|aliexpress\.com|alibaba\.com|'
       || 'walmart\.com|airbnb\.[a-z]{2,3}(\.[a-z]{2})?|booking\.com|tripadvisor\.[a-z]{2,3}(\.[a-z]{2})?|yelp\.[a-z]{2,3}(\.[a-z]{2})?|ubereats\.com|uber\.com|doordash\.com|paypal\.com|stripe\.com)$')
     -- Site builders: the platform itself, not a customer's "shop.builder.com".
     or v in ('wix.com', 'wixsite.com', 'wixstudio.io', 'shopify.com', 'myshopify.com', 'wordpress.com', 'wordpress.org', 'webflow.com',
              'webflow.io', 'squarespace.com', 'weebly.com', 'blogspot.com', 'blogger.com', 'tumblr.com', 'medium.com', 'substack.com',
              'github.com', 'github.io', 'gitlab.io', 'vercel.com', 'vercel.app', 'netlify.com', 'netlify.app', 'pages.dev', 'workers.dev',
              'cloudflare.com', 'framer.com', 'framer.website', 'framer.app', 'carrd.co', 'notion.so', 'notion.site', 'godaddy.com',
              'godaddysites.com', 'jimdo.com', 'jimdosite.com', 'lovable.dev', 'lovable.app', 'replit.com', 'replit.app', 'herokuapp.com',
              'web.app', 'firebaseapp.com', 'canva.com', 'canva.site', 'bigcartel.com') then
    raise exception 'domain_not_yours' using errcode = '22023';
  end if;
  return v;
end;
$$;
revoke all on function private.clean_site_domain(text) from public, anon, authenticated;

create or replace function private.site_domain_taken(p_domain text, p_except text)
returns boolean
language sql
stable security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.websites w
    where w.primary_domain = p_domain and w.status <> 'archived'
      and w.domain_verified_at is not null and w.id is distinct from p_except);
$$;
revoke all on function private.site_domain_taken(text, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- connect

create or replace function public.connect_my_site(p_name text, p_domain text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_domain text;
  v_org uuid;
  v_site text;
  v_slug text;
  v_existing record;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = 'PT401';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_user and u.email_confirmed_at is not null) then
    raise exception 'email_unconfirmed' using errcode = 'PT403';
  end if;

  if length(v_name) < 2 or length(v_name) > 80 then
    raise exception 'invalid_name' using errcode = '22023';
  end if;

  v_domain := private.clean_site_domain(p_domain);

  -- Already theirs: the same site again (no duplicate).
  select w.id, w.organization_id into v_existing
  from public.websites w
  join public.organization_members m on m.organization_id = w.organization_id
    and m.user_id = v_user and m.role in ('owner', 'admin')
  where w.primary_domain = v_domain and w.status <> 'archived'
  order by w.domain_verified_at nulls last, w.created_at
  limit 1;
  if found then
    return jsonb_build_object('website_id', v_existing.id, 'organization_id', v_existing.organization_id,
                              'domain', v_domain, 'created', false);
  end if;
  -- Proven by someone else: refused. Only typed by someone else: that proves
  -- nothing and must not keep the real owner out.
  if private.site_domain_taken(v_domain, null) then
    raise exception 'domain_taken' using errcode = 'PT409';
  end if;

  -- A handful of new sites a day per person is plenty.
  if (select count(*) from public.websites w
      join public.organization_members m on m.organization_id = w.organization_id
      where m.user_id = v_user and m.role = 'owner' and w.site_type = 'connected'
        and w.created_at > now() - interval '1 day') >= 3 then
    raise exception 'too_many_sites' using errcode = 'PT429';
  end if;

  -- Their own organization (the oldest they own), else a new one named after the site.
  select m.organization_id into v_org
  from public.organization_members m
  join public.organizations o on o.id = m.organization_id
  where m.user_id = v_user and m.role = 'owner' and o.status = 'active'
  order by o.created_at
  limit 1;

  if v_org is null then
    v_slug := trim(both '-' from left(trim(both '-' from regexp_replace(lower(
      translate(v_name, 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿ', 'aaaaaaceeeeiiiinooooouuuuyy')),
      '[^a-z0-9]+', '-', 'g')), 40));
    if v_slug = '' or length(v_slug) < 2 then v_slug := split_part(v_domain, '.', 1); end if;
    if exists (select 1 from public.organizations where slug = v_slug) then
      v_slug := left(v_slug, 40) || '-' || substr(md5(gen_random_uuid()::text), 1, 6);
    end if;
    insert into public.organizations (slug, name, created_by)
    values (v_slug, v_name, v_user)
    returning id into v_org;
    insert into public.organization_members (organization_id, user_id, role)
    values (v_org, v_user, 'owner');
  end if;

  perform private.assert_within_limit(v_org, 'websites',
    (select count(*) from public.websites w where w.organization_id = v_org and w.status <> 'archived'));

  insert into public.websites (organization_id, name, primary_domain, site_type, status, allowed_origins)
  values (v_org, v_name, v_domain, 'connected', 'active',
          private.normalize_origins(array['https://' || v_domain, 'https://www.' || v_domain]))
  returning id into v_site;

  -- Messages and newsletter sign-ups from their forms reach the dashboard.
  insert into public.website_features (website_id, organization_id, feature_key)
  values (v_site, v_org, 'contact_form'), (v_site, v_org, 'newsletter')
  on conflict do nothing;

  perform private.hq_log('site.connected', 'website', v_site,
    jsonb_build_object('user_id', v_user, 'domain', v_domain));

  return jsonb_build_object('website_id', v_site, 'organization_id', v_org, 'domain', v_domain, 'created', true);
end;
$$;

revoke all on function public.connect_my_site(text, text) from public, anon;
grant execute on function public.connect_my_site(text, text) to authenticated;

-- ---------------------------------------------------------------- change the address

create or replace function public.change_my_site_link(p_website_id text, p_domain text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_site public.websites;
  v_domain text;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = 'PT401';
  end if;
  perform private.assert_mfa();
  select * into v_site from public.websites where id = p_website_id for update;
  if v_site.id is null or not private.has_org_role(v_site.organization_id, 'admin') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if private.org_contract_locked(v_site.organization_id) then
    raise exception 'contract_required' using errcode = 'PT423';
  end if;
  -- A site LevelUp built lives where LevelUp put it.
  if v_site.site_type is distinct from 'connected' or v_site.status <> 'active' then
    raise exception 'link_managed' using errcode = 'PT403';
  end if;

  v_domain := private.clean_site_domain(p_domain);
  if v_domain = v_site.primary_domain then
    return jsonb_build_object('website_id', v_site.id, 'domain', v_domain, 'changed', false);
  end if;
  if private.site_domain_taken(v_domain, v_site.id) then
    raise exception 'domain_taken' using errcode = 'PT409';
  end if;
  if (select count(*) from private.site_link_attempts a
      where a.user_id = v_user and a.kind = 'change' and a.created_at > now() - interval '1 hour') >= 20 then
    raise exception 'too_many_changes' using errcode = 'PT429';
  end if;
  insert into private.site_link_attempts (website_id, user_id, kind) values (v_site.id, v_user, 'change');

  update public.websites set
    primary_domain = v_domain,
    allowed_origins = private.normalize_origins(array['https://' || v_domain, 'https://www.' || v_domain]),
    domain_verified_at = null,
    tag_last_seen_at = null,
    tag_last_seen_origin = null
  where id = v_site.id;

  perform private.hq_log('site.link_changed', 'website', v_site.id,
    jsonb_build_object('user_id', v_user, 'from', v_site.primary_domain, 'to', v_domain));
  return jsonb_build_object('website_id', v_site.id, 'domain', v_domain, 'changed', true);
end;
$$;
revoke all on function public.change_my_site_link(text, text) from public, anon;
grant execute on function public.change_my_site_link(text, text) to authenticated;

-- ---------------------------------------------------------------- prove the address

-- Step 1, as the signed-in person: may they check, and which address.
create or replace function public.site_link_check_begin(p_website_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_site public.websites;
begin
  if v_user is null then
    raise exception 'not_authenticated' using errcode = 'PT401';
  end if;
  perform private.assert_mfa();
  select * into v_site from public.websites where id = p_website_id;
  if v_site.id is null or not private.has_org_role(v_site.organization_id, 'admin') then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if v_site.status <> 'active' or v_site.primary_domain is null then
    raise exception 'forbidden' using errcode = 'PT403';
  end if;
  if v_site.domain_verified_at is not null then
    return jsonb_build_object('verified', true, 'domain', v_site.primary_domain);
  end if;
  -- Sites connected before this rule existed go through it too.
  perform private.clean_site_domain(v_site.primary_domain);
  if private.site_domain_taken(v_site.primary_domain, v_site.id) then
    raise exception 'domain_taken' using errcode = 'PT409';
  end if;
  if (select count(*) from private.site_link_attempts a
      where a.user_id = v_user and a.kind = 'check' and a.created_at > now() - interval '1 hour') >= 40 then
    raise exception 'too_many_checks' using errcode = 'PT429';
  end if;
  insert into private.site_link_attempts (website_id, user_id, kind) values (v_site.id, v_user, 'check');
  delete from private.site_link_attempts where created_at < now() - interval '7 days';
  return jsonb_build_object('verified', false, 'domain', v_site.primary_domain);
end;
$$;
revoke all on function public.site_link_check_begin(text) from public, anon;
grant execute on function public.site_link_check_begin(text) to authenticated;

-- Step 2, LevelUp's server only (server key): the proof was found on p_domain.
-- The address may have changed meanwhile: then nothing is recorded.
create or replace function public.site_link_verified(p_key text, p_website_id text, p_domain text, p_method text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.assert_billing_key(p_key);
  if p_method is null or p_method not in ('tag', 'dns') then
    raise exception 'invalid_method' using errcode = '22023';
  end if;
  begin
    update public.websites set domain_verified_at = now()
    where id = p_website_id and primary_domain = p_domain and status = 'active'
      and site_type = 'connected' and domain_verified_at is null;
  exception when unique_violation then
    raise exception 'domain_taken' using errcode = 'PT409';
  end;
  if not found then
    return false;
  end if;
  perform private.hq_log('site.link_verified', 'website', p_website_id,
    jsonb_build_object('domain', p_domain, 'method', p_method));
  return true;
end;
$$;
revoke all on function public.site_link_verified(text, text, text, text) from public;
grant execute on function public.site_link_verified(text, text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------- nothing public before the proof

create or replace function private.is_website_live(p_website_id text)
returns boolean
language sql
stable security definer
set search_path = ''
as $$
  SELECT EXISTS (
    SELECT 1 FROM public.websites w JOIN public.organizations o ON o.id = w.organization_id
    WHERE w.id = p_website_id AND w.status = 'active' AND o.status = 'active'
      AND (w.site_type IS DISTINCT FROM 'connected' OR w.domain_verified_at IS NOT NULL)
  );
$$;

create or replace function public.get_public_website(p_website_id text)
returns jsonb
language sql
stable security definer
set search_path = ''
as $$
  SELECT jsonb_build_object(
    'id', w.id, 'name', w.name, 'primary_domain', w.primary_domain, 'site_type', w.site_type,
    'show_powered_by', w.show_powered_by,
    'features', coalesce((
      SELECT jsonb_agg(wf.feature_key ORDER BY f.sort_order)
      FROM public.website_features wf JOIN public.features f ON f.key = wf.feature_key
      WHERE wf.website_id = w.id AND wf.enabled AND f.is_active
    ), '[]'::jsonb),
    'settings', coalesce((
      SELECT jsonb_object_agg(s.key, s.value) FROM public.website_settings s
      WHERE s.website_id = w.id AND s.is_public
    ), '{}'::jsonb)
  )
  FROM public.websites w
  WHERE w.id = p_website_id AND private.is_website_live(w.id);
$$;

-- E-mails never carry an address that was not proven.
create or replace function private.email_brand(p_website text)
returns jsonb
language sql
stable security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'business_name', left(coalesce(sp.from_name, nullif(btrim(b.value ->> 'email_from_name'), ''),
      nullif(btrim(b.value ->> 'name'), ''), w.name), 60),
    'site_name', coalesce(nullif(btrim(b.value ->> 'name'), ''), w.name),
    'site_domain', case when w.domain_verified_at is not null then w.primary_domain end,
    'logo_url', coalesce(nullif(btrim(b.value ->> 'logo_url'), ''), o.logo_url),
    'brand_color', coalesce(sp.brand_color,
      case when lower(b.value ->> 'primary_color') ~ '^#[0-9a-f]{6}$' then lower(b.value ->> 'primary_color') end),
    'reply_to', coalesce(sp.reply_to,
      case when private.is_valid_email(lower(c.value ->> 'email')) then lower(c.value ->> 'email') end,
      case when private.is_valid_email(lower(c.value -> 'emails' ->> 0)) then lower(c.value -> 'emails' ->> 0) end),
    'postal_address', sp.postal_address)
  from public.websites w
  join public.organizations o on o.id = w.organization_id
  left join public.email_sender_profiles sp on sp.website_id = w.id
  left join public.website_settings b on b.website_id = w.id and b.key = 'branding' and jsonb_typeof(b.value) = 'object'
  left join public.website_settings c on c.website_id = w.id and c.key = 'contact' and jsonb_typeof(c.value) = 'object'
  where w.id = p_website;
$$;

-- The LevelUp Bot only visits proven addresses.
create or replace function public.site_monitor_begin(p_key text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_last timestamptz;
begin
  perform private.assert_billing_key(p_key);
  select last_run_at into v_last from private.site_monitor_state where id = 1 for update;
  if v_last is not null and v_last > now() - interval '8 minutes' then
    return jsonb_build_object('run', false, 'last_run_at', v_last);
  end if;
  update private.site_monitor_state set last_run_at = now() where id = 1;
  return jsonb_build_object(
    'run', true,
    'sites', coalesce((
      select jsonb_agg(jsonb_build_object('id', w.id, 'domain', lower(w.primary_domain)) order by w.id)
      from public.websites w
      where w.status = 'active' and w.domain_verified_at is not null
        and w.primary_domain ~* '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$'), '[]'::jsonb));
end;
$$;
