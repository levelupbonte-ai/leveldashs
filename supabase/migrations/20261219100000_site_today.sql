-- "Today" for one website, in one call: what needs doing now, today's agenda,
-- the day in numbers and Dona's day. Read only, nothing is estimated.
--
-- public.site_today runs as the caller (SECURITY INVOKER): every table it reads
-- applies its own RLS, so a viewer sees what a viewer may see (member messages
-- need an editor, exactly like the member inbox) and another client sees
-- nothing. It also refuses outright when the caller is not a member.
-- Dona's counters live in the private schema, so they come from a small
-- SECURITY DEFINER helper with the same membership check (counts only).
--
-- "Today" is the business day in the website's time zone:
-- websites.settings->>'timezone' when it is a real IANA zone, otherwise
-- America/Toronto, the zone the rest of the dashboard already uses.
-- No table is added.

create or replace function private.site_timezone(p_settings jsonb)
returns text
language sql
stable
set search_path = ''
as $$
  select coalesce(
    (select z.name from pg_catalog.pg_timezone_names z
     where z.name = p_settings ->> 'timezone' and (p_settings ->> 'timezone') ~ '^[A-Za-z_]+(/[A-Za-z0-9_+-]+){1,2}$'
     limit 1),
    'America/Toronto');
$$;

revoke all on function private.site_timezone(jsonb) from public, anon;
grant execute on function private.site_timezone(jsonb) to authenticated;

-- Dona's day for one website (counts only). Members of the website's
-- organization and LevelUp staff.
create or replace function private.site_today_dona(p_website_id text, p_from timestamptz, p_to timestamptz)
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
    return null;
  end if;
  return (
    select jsonb_build_object('conversations', count(*), 'turns', coalesce(sum(c.turns), 0))
    from private.dona_conversations c
    where c.website_id = p_website_id and c.created_at >= p_from and c.created_at < p_to);
end;
$$;

revoke all on function private.site_today_dona(text, timestamptz, timestamptz) from public, anon;
grant execute on function private.site_today_dona(text, timestamptz, timestamptz) to authenticated;

create or replace function public.site_today(p_website_id text)
returns jsonb
language plpgsql
stable
security invoker
set search_path = ''
as $$
declare
  v_org uuid;
  v_tz text;
  v_today date;
  v_from timestamptz;
  v_to timestamptz;
  v_week_from timestamptz;
  v_week_to timestamptz;
  v_can_inbox boolean;
begin
  if (select auth.uid()) is null then
    raise exception 'unauthenticated' using errcode = 'PT401';
  end if;
  select w.organization_id, private.site_timezone(w.settings) into v_org, v_tz
  from public.websites w where w.id = p_website_id;
  if v_org is null or not private.has_org_role(v_org, 'viewer') then
    raise exception 'Not allowed' using errcode = 'PT403';
  end if;

  v_today := (now() at time zone v_tz)::date;
  v_from := v_today::timestamp at time zone v_tz;
  v_to := (v_today + 1)::timestamp at time zone v_tz;
  v_week_from := (v_today - 7)::timestamp at time zone v_tz;
  v_week_to := least((v_today - 6)::timestamp at time zone v_tz, now() - interval '7 days');
  -- Member messages follow the member inbox rule (editor and up).
  v_can_inbox := private.has_org_role(v_org, 'editor');

  return jsonb_build_object(
    'date', v_today,
    'timezone', v_tz,
    'generated_at', now(),

    'todo', jsonb_build_object(
      -- Members whose last message is theirs: waiting for an answer.
      'member_messages', case when v_can_inbox then (
        select jsonb_build_object('waiting', count(*), 'oldest_at', min(l.created_at))
        from (
          select distinct on (m.customer_id) m.sender, m.created_at
          from public.portal_messages m
          where m.website_id = p_website_id
          order by m.customer_id, m.created_at desc, m.id desc
        ) l
        where l.sender = 'customer') end,
      'requests', (
        select jsonb_build_object(
          'new', count(*),
          'oldest_at', min(s.created_at),
          'by_type', coalesce((
            select jsonb_agg(jsonb_build_object('form_type', t.form_type, 'count', t.n) order by t.n desc, t.form_type)
            from (select s2.form_type, count(*) as n from public.form_submissions s2
                  where s2.website_id = p_website_id and s2.status = 'new' group by 1) t), '[]'::jsonb))
        from public.form_submissions s
        where s.website_id = p_website_id and s.status = 'new'),
      'bookings_to_confirm', (
        select jsonb_build_object(
          'count', count(*),
          'next_date', min(a.appointment_date),
          'next_time', (select a2.appointment_time from public.appointments a2
                        where a2.website_id = p_website_id and a2.status = 'pending' and a2.appointment_date >= v_today
                        order by a2.appointment_date, a2.appointment_time limit 1))
        from public.appointments a
        where a.website_id = p_website_id and a.status = 'pending' and a.appointment_date >= v_today),
      'waitlist', (
        select jsonb_build_object('waiting', count(*), 'oldest_at', min(e.joined_at))
        from public.waitlist_entries e
        where e.website_id = p_website_id and e.status in ('waiting', 'called'))),

    -- Today's appointments, earliest first (cancelled ones left out).
    'agenda', coalesce((
      select jsonb_agg(jsonb_build_object(
          'id', a.id, 'time', a.appointment_time, 'customer_name', a.customer_name,
          'service_name', a.service_name, 'team_member_name', a.team_member_name,
          'status', a.status, 'price_label', a.price_label)
        order by a.appointment_time, a.created_at)
      from (select * from public.appointments
            where website_id = p_website_id and appointment_date = v_today and status <> 'cancelled'
            order by appointment_time, created_at limit 100) a), '[]'::jsonb),

    'numbers', jsonb_build_object(
      -- Paid today, and on the same weekday last week up to the same hour.
      'paid_today', coalesce((
        select jsonb_agg(jsonb_build_object('currency', p.currency, 'amount', p.amount, 'count', p.n) order by p.currency)
        from (select lower(currency) as currency, sum(amount) as amount, count(*) as n from public.site_payments
              where website_id = p_website_id and livemode and status = 'paid' and paid_at >= v_from and paid_at < v_to
              group by 1) p), '[]'::jsonb),
      'paid_same_time_last_week', coalesce((
        select jsonb_agg(jsonb_build_object('currency', p.currency, 'amount', p.amount, 'count', p.n) order by p.currency)
        from (select lower(currency) as currency, sum(amount) as amount, count(*) as n from public.site_payments
              where website_id = p_website_id and livemode and status = 'paid' and paid_at >= v_week_from and paid_at < v_week_to
              group by 1) p), '[]'::jsonb),
      'bookings_today', (select count(*) from public.appointments
        where website_id = p_website_id and appointment_date = v_today and status in ('pending', 'confirmed', 'completed')),
      'requests_today', (select count(*) from public.form_submissions
        where website_id = p_website_id and created_at >= v_from and created_at < v_to and status <> 'spam'),
      'waitlist_served_today', (select count(*) from public.waitlist_entries
        where website_id = p_website_id and status = 'served' and joined_at >= v_from and joined_at < v_to),
      -- Visits are counted per day only: yesterday is the latest full day.
      'visitors_yesterday', (select coalesce(sum(visitors), 0) from public.site_traffic_daily
        where website_id = p_website_id and day = v_today - 1)),

    'dona', private.site_today_dona(p_website_id, v_from, v_to));
end;
$$;

revoke all on function public.site_today(text) from public, anon;
grant execute on function public.site_today(text) to authenticated;
