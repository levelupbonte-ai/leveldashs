-- "Connect your site" (docs/offer.md, product 2 for existing sites): a signed-in
-- person with a confirmed e-mail adds the website they already have, built
-- anywhere (WordPress, Wix, Shopify, Webflow, HTML…). It becomes a LevelUp
-- website in their own organization, on their plan's limits, and they paste
-- the LevelUp tag in it. Same model as free LevelStudio sites
-- (20261123100000_free_sites.sql): their oldest owned organization, else a new one.

create or replace function public.connect_my_site(p_name text, p_domain text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_domain text := lower(btrim(coalesce(p_domain, '')));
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

  -- "https://www.Example.com/contact?x" -> "example.com"
  v_domain := regexp_replace(v_domain, '^[a-z][a-z0-9+.-]*://', '');
  v_domain := split_part(split_part(split_part(v_domain, '/', 1), '?', 1), '#', 1);
  v_domain := split_part(v_domain, ':', 1);
  v_domain := regexp_replace(v_domain, '^www\.', '');
  v_domain := rtrim(v_domain, '.');
  if length(v_domain) > 253
     or v_domain !~ '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' then
    raise exception 'invalid_domain' using errcode = '22023';
  end if;
  -- LevelUp's own addresses are not "an existing site".
  if v_domain ~ '(^|\.)(levelup-ecosystem\.com|levelstudio\.page)$' then
    raise exception 'invalid_domain' using errcode = '22023';
  end if;

  -- Already in LevelUp: theirs again (no duplicate), anyone else's is refused.
  select w.id, w.organization_id into v_existing
  from public.websites w
  where w.primary_domain = v_domain and w.status <> 'archived'
  order by w.created_at
  limit 1;
  if found then
    if exists (select 1 from public.organization_members m
               where m.organization_id = v_existing.organization_id and m.user_id = v_user
                 and m.role in ('owner', 'admin')) then
      return jsonb_build_object('website_id', v_existing.id, 'organization_id', v_existing.organization_id,
                                'domain', v_domain, 'created', false);
    end if;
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
