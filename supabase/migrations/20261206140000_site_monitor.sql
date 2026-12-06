-- LevelUp Bot, part 1: site monitoring.
--
-- Every 10 minutes pg_cron calls the dashboard route /api/monitor/run. That
-- route asks the database which sites to check (site_monitor_begin), visits
-- each home page as "LevelUpBot" (status, response time, certificate expiry)
-- and saves the results (site_monitor_save). The database keeps the checks,
-- opens an incident after two failed checks in a row, closes it when the site
-- answers again and records HQ alerts (private.security_alerts), which the
-- security watch e-mails to the HQ owners. Clients only see the status of their
-- own site in their dashboard (site_monitor_status); nothing is sent to them.
--
-- The route needs no secret: begin/save need the LevelUp server key and the
-- database refuses a new run within 8 minutes, so calling it often costs nothing.

create table if not exists private.site_monitor_state (
  id integer primary key check (id = 1),
  last_run_at timestamptz
);
insert into private.site_monitor_state (id) values (1) on conflict do nothing;

create table if not exists private.site_monitor_checks (
  id bigint generated always as identity primary key,
  website_id text not null references public.websites (id) on delete cascade,
  checked_at timestamptz not null default now(),
  -- up: answered fine; slow: answered after 8 s; down: no answer or 5xx/4xx;
  -- blocked: a bot protection refused our bot (403/429 challenge).
  state text not null check (state in ('up', 'slow', 'down', 'blocked')),
  http_status integer check (http_status between 100 and 599),
  response_ms integer check (response_ms between 0 and 120000),
  ssl_days_left integer check (ssl_days_left between -3650 and 3650),
  error text check (char_length(error) <= 40)
);
create index if not exists site_monitor_checks_site_idx
  on private.site_monitor_checks (website_id, checked_at desc);

create table if not exists private.site_monitor_incidents (
  id bigint generated always as identity primary key,
  website_id text not null references public.websites (id) on delete cascade,
  started_at timestamptz not null default now(),
  resolved_at timestamptz,
  last_error text check (char_length(last_error) <= 40),
  http_status integer
);
create unique index if not exists site_monitor_incidents_open_idx
  on private.site_monitor_incidents (website_id) where resolved_at is null;
create index if not exists site_monitor_incidents_site_idx
  on private.site_monitor_incidents (website_id, started_at desc);

revoke all on private.site_monitor_state, private.site_monitor_checks, private.site_monitor_incidents
  from public, anon, authenticated;

-- Sites the bot visits: active websites with a public host name (no IP, no port).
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
      where w.status = 'active'
        and w.primary_domain ~* '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$'), '[]'::jsonb));
end;
$$;

create or replace function public.site_monitor_save(p_key text, p_results jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  r jsonb;
  v_ws text;
  v_domain text;
  v_state text;
  v_status integer;
  v_ms integer;
  v_ssl integer;
  v_error text;
  v_prev text;
  v_open bigint;
  v_started timestamptz;
  v_saved integer := 0;
begin
  perform private.assert_billing_key(p_key);
  if jsonb_typeof(p_results) <> 'array' or jsonb_array_length(p_results) > 500 then
    raise exception 'invalid_results' using errcode = '22023';
  end if;

  for r in select * from jsonb_array_elements(p_results) loop
    v_ws := r ->> 'website_id';
    select lower(w.primary_domain) into v_domain from public.websites w where w.id = v_ws;
    continue when v_domain is null;
    v_state := r ->> 'state';
    continue when v_state is null or v_state not in ('up', 'slow', 'down', 'blocked');
    v_status := case when (r ->> 'http_status') ~ '^[1-5][0-9]{2}$' then (r ->> 'http_status')::integer end;
    v_ms := case when (r ->> 'response_ms') ~ '^[0-9]{1,6}$' then least((r ->> 'response_ms')::integer, 120000) end;
    v_ssl := case when (r ->> 'ssl_days_left') ~ '^-?[0-9]{1,4}$'
                  then greatest(least((r ->> 'ssl_days_left')::integer, 3650), -3650) end;
    v_error := nullif(left(regexp_replace(coalesce(r ->> 'error', ''), '[^a-z0-9_]', '', 'g'), 40), '');

    select c.state into v_prev from private.site_monitor_checks c
    where c.website_id = v_ws order by c.checked_at desc, c.id desc limit 1;

    insert into private.site_monitor_checks (website_id, state, http_status, response_ms, ssl_days_left, error)
    values (v_ws, v_state, v_status, v_ms, v_ssl, v_error);
    v_saved := v_saved + 1;

    select i.id, i.started_at into v_open, v_started from private.site_monitor_incidents i
    where i.website_id = v_ws and i.resolved_at is null;

    if v_state = 'down' then
      if v_open is not null then
        update private.site_monitor_incidents set last_error = v_error, http_status = v_status where id = v_open;
      elsif v_prev = 'down' then
        -- Two failed checks in a row (about 10 minutes): an incident, not a blip.
        insert into private.site_monitor_incidents (website_id, started_at, last_error, http_status)
        values (v_ws, now() - interval '10 minutes', v_error, v_status)
        returning id into v_open;
        perform private.security_alert('site_down', 'high', 'Site down: ' || v_domain,
          jsonb_build_object('website_id', v_ws, 'domain', v_domain, 'error', v_error, 'http_status', v_status),
          'site_down:' || v_open);
      end if;
    elsif v_state in ('up', 'slow') and v_open is not null then
      update private.site_monitor_incidents set resolved_at = now() where id = v_open;
      perform private.security_alert('site_up', 'medium', 'Site back online: ' || v_domain,
        jsonb_build_object('website_id', v_ws, 'domain', v_domain,
          'down_minutes', greatest(round(extract(epoch from now() - v_started) / 60), 1)),
        'site_up:' || v_open);
    elsif v_state = 'blocked' then
      perform private.security_alert('bot_blocked', 'medium', 'LevelUp Bot blocked by ' || v_domain,
        jsonb_build_object('website_id', v_ws, 'domain', v_domain, 'http_status', v_status),
        'bot_blocked:' || v_ws || ':' || current_date);
    end if;

    if v_ssl is not null and v_ssl < 14 then
      perform private.security_alert('ssl_expiring', case when v_ssl < 3 then 'high' else 'medium' end,
        'Certificate of ' || v_domain || ' expires in ' || v_ssl || ' days',
        jsonb_build_object('website_id', v_ws, 'domain', v_domain, 'days_left', v_ssl),
        'ssl_expiring:' || v_ws || ':' || current_date);
    end if;
  end loop;

  delete from private.site_monitor_checks where checked_at < now() - interval '90 days';
  delete from private.site_monitor_incidents where resolved_at < now() - interval '365 days';
  return jsonb_build_object('saved', v_saved);
end;
$$;

-- What a site's team sees in its dashboard (any member).
create or replace function public.site_monitor_status(p_website_id text)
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
    raise exception 'Not allowed' using errcode = 'PT403';
  end if;
  return private.site_monitor_summary(p_website_id);
end;
$$;

create or replace function private.site_monitor_uptime(p_website_id text, p_since interval)
returns numeric
language sql
stable
security definer
set search_path = ''
as $$
  select case when count(*) filter (where c.state <> 'blocked') = 0 then null
    else round(100.0 * count(*) filter (where c.state in ('up', 'slow'))
               / count(*) filter (where c.state <> 'blocked'), 2) end
  from private.site_monitor_checks c
  where c.website_id = p_website_id and c.checked_at > now() - p_since;
$$;

create or replace function private.site_monitor_summary(p_website_id text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'domain', (select w.primary_domain from public.websites w where w.id = p_website_id),
    'tag_last_seen_at', (select w.tag_last_seen_at from public.websites w where w.id = p_website_id),
    'last', (select jsonb_build_object('checked_at', c.checked_at, 'state', c.state, 'http_status', c.http_status,
                                       'response_ms', c.response_ms, 'error', c.error)
             from private.site_monitor_checks c where c.website_id = p_website_id
             order by c.checked_at desc, c.id desc limit 1),
    'ssl_days_left', (select c.ssl_days_left - (current_date - c.checked_at::date)
                      from private.site_monitor_checks c
                      where c.website_id = p_website_id and c.ssl_days_left is not null
                      order by c.checked_at desc, c.id desc limit 1),
    'uptime_24h', private.site_monitor_uptime(p_website_id, interval '24 hours'),
    'uptime_7d', private.site_monitor_uptime(p_website_id, interval '7 days'),
    'uptime_30d', private.site_monitor_uptime(p_website_id, interval '30 days'),
    'avg_ms_24h', (select round(avg(c.response_ms)) from private.site_monitor_checks c
                   where c.website_id = p_website_id and c.checked_at > now() - interval '24 hours'
                     and c.state in ('up', 'slow')),
    'checks_24h', (select count(*) from private.site_monitor_checks c
                   where c.website_id = p_website_id and c.checked_at > now() - interval '24 hours'),
    -- Hourly buckets for the last 24 hours (oldest first).
    'hours', coalesce((
      select jsonb_agg(jsonb_build_object('hour', h.hour, 'avg_ms', h.avg_ms, 'down', h.down, 'checks', h.checks)
                       order by h.hour)
      from (select date_trunc('hour', c.checked_at) as hour,
                   round(avg(c.response_ms) filter (where c.state in ('up', 'slow'))) as avg_ms,
                   count(*) filter (where c.state = 'down') as down,
                   count(*) as checks
            from private.site_monitor_checks c
            where c.website_id = p_website_id and c.checked_at > now() - interval '24 hours'
            group by 1) h), '[]'::jsonb),
    'incidents', coalesce((
      select jsonb_agg(jsonb_build_object('id', i.id, 'started_at', i.started_at, 'resolved_at', i.resolved_at,
                                          'error', i.last_error, 'http_status', i.http_status)
                       order by i.started_at desc)
      from (select * from private.site_monitor_incidents i
            where i.website_id = p_website_id and i.started_at > now() - interval '30 days'
            order by i.started_at desc limit 20) i), '[]'::jsonb));
$$;

-- HQ: every monitored site at a glance.
create or replace function public.hq_site_monitor()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.hq_assert('clients.read');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'website_id', w.id, 'name', w.name, 'domain', w.primary_domain,
             'organization', o.name,
             'last', (select jsonb_build_object('checked_at', c.checked_at, 'state', c.state,
                                                'http_status', c.http_status, 'response_ms', c.response_ms,
                                                'error', c.error)
                      from private.site_monitor_checks c where c.website_id = w.id
                      order by c.checked_at desc, c.id desc limit 1),
             'ssl_days_left', (select c.ssl_days_left - (current_date - c.checked_at::date)
                               from private.site_monitor_checks c
                               where c.website_id = w.id and c.ssl_days_left is not null
                               order by c.checked_at desc, c.id desc limit 1),
             'uptime_7d', private.site_monitor_uptime(w.id, interval '7 days'),
             'avg_ms_24h', (select round(avg(c.response_ms)) from private.site_monitor_checks c
                            where c.website_id = w.id and c.checked_at > now() - interval '24 hours'
                              and c.state in ('up', 'slow')),
             'open_since', (select i.started_at from private.site_monitor_incidents i
                            where i.website_id = w.id and i.resolved_at is null),
             'incidents_30d', (select count(*) from private.site_monitor_incidents i
                               where i.website_id = w.id and i.started_at > now() - interval '30 days'))
           order by w.name)
    from public.websites w
    join public.organizations o on o.id = w.organization_id
    where w.status = 'active'), '[]'::jsonb);
end;
$$;

revoke all on function public.site_monitor_begin(text), public.site_monitor_save(text, jsonb),
  public.site_monitor_status(text), public.hq_site_monitor(),
  private.site_monitor_uptime(text, interval), private.site_monitor_summary(text)
  from public, anon, authenticated;
-- Server-to-server (the dashboard's monitor route, LevelUp server key checked inside).
grant execute on function public.site_monitor_begin(text), public.site_monitor_save(text, jsonb) to anon, authenticated;
grant execute on function public.site_monitor_status(text), public.hq_site_monitor() to authenticated;

-- Every 10 minutes (the route answers fast when there is nothing to do).
select cron.unschedule(jobid) from cron.job where jobname = 'site-monitor';
select cron.schedule('site-monitor', '*/10 * * * *',
  $$select net.http_get(url := 'https://dashboard.levelup-ecosystem.com/api/monitor/run',
                        timeout_milliseconds := 60000)$$);
