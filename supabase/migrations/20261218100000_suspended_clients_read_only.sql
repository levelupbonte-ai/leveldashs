-- Suspended clients are read-only, and their sites stop taking new signups.
--
-- HQ > Clients > Suspend (public.hq_set_client_status) sets
-- organizations.status = 'suspended'. Until now only the dashboard screen
-- reacted (org_access_state -> 'suspended', every page but the contract page
-- blocked); the database still accepted a reply or a change sent directly.
-- From now on the database refuses them too, the same way a full security
-- lockdown does:
--
-- 1. private.has_org_role: any role above 'viewer' is refused for members of
--    a suspended organization. That covers every function and RLS policy that
--    asks for member/editor/admin/owner (portal_admin_* through
--    portal_manage_site, site_* through engage_site, table writes). Reads that
--    only need a viewer keep working. LevelUp staff (platform admins, second
--    factor) are never locked.
-- 2. private.chat_role: no chat role in a suspended organization, so no chat
--    message, edit, delete or visitor status change.
-- 3. private.assert_org_unlocked (e-mail campaigns): refused while suspended.
-- 4. public.site_signups_open(p_key): the client's own site asks this before
--    opening a payment page for a new signup, and closes signups while the
--    organization is suspended. Members who already paid keep their space.
--
-- HQ > Clients > Reactivate puts everything back at once.

create or replace function private.has_org_role(org_id uuid, min_role text default 'viewer')
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (
    exists (
      select 1
      from public.organization_members m
      join public.organizations o on o.id = m.organization_id
      where m.organization_id = org_id
        and m.user_id = (select auth.uid())
        and o.status <> 'archived'
        and (min_role = 'viewer' or o.status <> 'suspended')
        and private.role_rank(m.role) >= private.role_rank(min_role)
    )
    or (
      min_role <> 'owner'
      and private.is_platform_admin()
      and exists (select 1 from public.organizations o where o.id = org_id and o.status <> 'archived')
    )
  )
  and (min_role = 'viewer' or not private.lockdown_full());
$$;

create or replace function private.chat_role(p_org uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select m.role
  from public.organization_members m
  join public.organizations o on o.id = m.organization_id
  where m.organization_id = p_org
    and m.user_id = (select auth.uid())
    and o.status not in ('archived', 'suspended');
$$;

create or replace function private.assert_org_unlocked(p_org uuid)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if p_org is not null
     and not private.is_platform_admin()
     and exists (select 1 from public.organizations o where o.id = p_org and o.status = 'suspended') then
    raise exception 'organization suspended' using errcode = 'PT423';
  end if;
  if private.org_contract_locked(p_org) then
    raise exception 'contract signature required' using errcode = 'PT423';
  end if;
end;
$$;

-- Asked by the client's site server (site key, scope payments:write) before it
-- opens a payment page for a NEW signup. { "open": false } while the
-- organization is suspended. Renewals of existing members do not ask.
create or replace function public.site_signups_open(p_key text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_site text;
  v_org uuid;
begin
  select k.website_id, k.organization_id into v_site, v_org
  from private.site_key_website(p_key, 'payments:write') k;
  if v_site is null then
    raise exception 'Not allowed' using errcode = 'PT403';
  end if;
  perform private.hit_rate_limit('signups_open', v_site, 3000, interval '1 hour');
  return jsonb_build_object('open', not exists (
    select 1
    from public.organizations o
    join public.websites w on w.organization_id = o.id
    where o.id = v_org and w.id = v_site
      and (o.status = 'suspended' or w.status = 'suspended')
  ));
end;
$$;

revoke all on function public.site_signups_open(text) from public;
grant execute on function public.site_signups_open(text) to anon, authenticated;
