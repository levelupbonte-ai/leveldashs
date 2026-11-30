-- The AI brain: instructions the LevelUp team writes for its AIs (Dona in
-- LevelStudio, the dashboard assistant, the client-portal assistant). The AIs
-- follow them first (after their safety and confidentiality rules), e.g. how to
-- explain a new feature after an update. Written by platform admins (aal2) only.

create table if not exists public.ai_brain (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 4000),
  scope text not null default 'all' check (scope in ('all', 'studio', 'dashboard', 'portal')),
  priority smallint not null default 0 check (priority between 0 and 100),
  enabled boolean not null default true,
  created_by uuid default auth.uid() references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.ai_brain enable row level security;

create policy ai_brain_admin_select on public.ai_brain for select to authenticated using (private.is_platform_admin());
create policy ai_brain_admin_insert on public.ai_brain for insert to authenticated with check (private.is_platform_admin());
create policy ai_brain_admin_update on public.ai_brain for update to authenticated using (private.is_platform_admin()) with check (private.is_platform_admin());
create policy ai_brain_admin_delete on public.ai_brain for delete to authenticated using (private.is_platform_admin());

revoke all on public.ai_brain from anon;
grant select, insert, update, delete on public.ai_brain to authenticated;

create or replace function private.ai_brain_touch() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists ai_brain_touch on public.ai_brain;
create trigger ai_brain_touch before update on public.ai_brain for each row execute function private.ai_brain_touch();

-- What an AI reads before answering: the enabled instructions for its scope,
-- most important first. Signed-in callers only (assistants run as the user).
create or replace function public.ai_brain_for(p_scope text)
returns table (title text, body text)
language sql stable security definer set search_path = '' as $$
  select b.title, b.body
  from public.ai_brain b
  where b.enabled
    and b.scope in ('all', p_scope)
    and p_scope in ('studio', 'dashboard', 'portal')
  order by b.priority desc, b.updated_at desc
  limit 20;
$$;

revoke all on function public.ai_brain_for(text) from public, anon;
grant execute on function public.ai_brain_for(text) to authenticated, service_role;

-- The client-portal assistant runs server to server with the site key and the
-- member's session (no signed-in Supabase user): same proof as portal_ai_begin.
create or replace function public.portal_ai_brain(p_key text, p_session text)
returns table (title text, body text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.portal_session(p_key, p_session);
  return query select b.title, b.body from public.ai_brain_for('portal') b;
end;
$$;

revoke all on function public.portal_ai_brain(text, text) from public;
grant execute on function public.portal_ai_brain(text, text) to anon, authenticated;
