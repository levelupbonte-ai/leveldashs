'use client';

import { useSuspenseQuery } from '@tanstack/react-query';
import Link from 'next/link';
import { useFormatter, useTranslations } from 'next-intl';
import { Icons } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { createClient } from '@/lib/supabase/client';
import { minorToMajor, moneyFormat } from '@/features/payments/lib/money';
import { useSiteScope } from '@/features/site/components/use-site-scope';
import { todayQueryOptions } from '../api/queries';
import type { SiteToday, TodayAppointment } from '../api/types';
import { mainCurrency, siteClock } from '../lib/today';
import { percentChange } from '../lib/range';
import { useNow } from '../lib/use-now';
import { StatTile, type StatTileProps } from './stat-tile';
import { useFormTypeLabel } from './use-labels';

type Has = (feature: string | string[]) => boolean;

interface TodoItem {
  key: string;
  icon: keyof typeof Icons;
  title: string;
  hint?: string;
  href: string;
}

/**
 * "Aujourd'hui": what needs doing now and the day in numbers, at the top of the
 * overview. Everything comes from public.site_today (the site's own business
 * day, RLS applies); a line only appears when there is something to do.
 */
export function TodayPanel({ has, tracked }: { has: Has; tracked: boolean }) {
  const scope = useSiteScope();
  const db = createClient();
  const { data } = useSuspenseQuery(todayQueryOptions(db, scope.websiteId));
  return <TodayPanelView today={data} has={has} tracked={tracked} />;
}

/** The panel itself, from already-loaded data. */
export function TodayPanelView({
  today: data,
  has,
  tracked
}: {
  today: SiteToday;
  has: Has;
  tracked: boolean;
}) {
  const t = useTranslations('insights.today');
  const format = useFormatter();

  const day = new Date(`${data.date}T12:00:00`);
  return (
    <Card aria-labelledby='today-title' className='gap-4'>
      <CardHeader>
        <CardTitle id='today-title' className='text-lg'>
          {t('title')}
        </CardTitle>
        <CardDescription className='first-letter:uppercase'>
          {format.dateTime(day, { weekday: 'long', day: 'numeric', month: 'long' })}
        </CardDescription>
      </CardHeader>
      <CardContent className='grid gap-6 lg:grid-cols-5'>
        <section aria-labelledby='todo-title' className='space-y-2 lg:col-span-2'>
          <h3 id='todo-title' className='text-sm font-medium'>
            {t('todo')}
          </h3>
          <TodoList today={data} />
        </section>
        <section aria-labelledby='numbers-title' className='space-y-2 lg:col-span-3'>
          <h3 id='numbers-title' className='text-sm font-medium'>
            {t('numbers')}
          </h3>
          <DayNumbers today={data} has={has} tracked={tracked} />
        </section>
        {(has('bookings') || data.agenda.length > 0) && (
          <section aria-labelledby='agenda-title' className='space-y-2 lg:col-span-3'>
            <h3 id='agenda-title' className='text-sm font-medium'>
              {t('agenda')}
            </h3>
            <Agenda today={data} />
          </section>
        )}
        {!!data.dona && data.dona.conversations > 0 && (
          <section aria-labelledby='dona-title' className='space-y-2 self-start lg:col-span-2'>
            <h3 id='dona-title' className='text-sm font-medium'>
              {t('dona')}
            </h3>
            <StatTile
              label={t('donaConversations')}
              value={data.dona.conversations}
              hint={t('donaTurns', { count: data.dona.turns })}
              icon='chat'
              href='/dashboard/site/dona'
            />
          </section>
        )}
      </CardContent>
    </Card>
  );
}

function TodoList({ today }: { today: SiteToday }) {
  const t = useTranslations('insights.today');
  const format = useFormatter();
  const now = useNow();
  const typeLabel = useFormTypeLabel();
  const since = (at: string | null) =>
    at ? t('since', { when: format.relativeTime(new Date(at), now) }) : undefined;
  const {
    member_messages: members,
    requests,
    bookings_to_confirm: bookings,
    waitlist
  } = today.todo;

  const items: TodoItem[] = [];
  if (waitlist.waiting > 0) {
    items.push({
      key: 'waitlist',
      icon: 'hourglass',
      title: t('waitlist', { count: waitlist.waiting }),
      hint: since(waitlist.oldest_at),
      href: '/dashboard/site/waitlist'
    });
  }
  if (members && members.waiting > 0) {
    items.push({
      key: 'members',
      icon: 'chat',
      title: t('members', { count: members.waiting }),
      hint: since(members.oldest_at),
      href: '/dashboard/site/client-portal?tab=messages'
    });
  }
  if (bookings.count > 0) {
    const next =
      bookings.next_date && bookings.next_time
        ? bookings.next_date === today.date
          ? t('nextToday', { time: bookings.next_time.slice(0, 5) })
          : t('nextOn', {
              date: format.dateTime(new Date(`${bookings.next_date}T12:00:00`), {
                weekday: 'short',
                day: 'numeric',
                month: 'short'
              }),
              time: bookings.next_time.slice(0, 5)
            })
        : undefined;
    items.push({
      key: 'bookings',
      icon: 'calendar',
      title: t('bookings', { count: bookings.count }),
      hint: next,
      href: '/dashboard/site/appointments'
    });
  }
  if (requests.new > 0) {
    const types = requests.by_type.map((r) => `${r.count} ${typeLabel(r.form_type)}`).join(' · ');
    items.push({
      key: 'requests',
      icon: 'inbox',
      title: t('requests', { count: requests.new }),
      hint: [types, since(requests.oldest_at)].filter(Boolean).join(' · '),
      href: '/dashboard/site/requests'
    });
  }

  if (!items.length) {
    return (
      <div className='text-muted-foreground flex items-center gap-2 rounded-lg border border-dashed p-4 text-sm'>
        <Icons.circleCheck className='size-4 shrink-0' aria-hidden />
        {t('allDone')}
      </div>
    );
  }

  return (
    <ul className='divide-y rounded-lg border'>
      {items.map((item) => {
        const Icon = Icons[item.icon];
        return (
          <li key={item.key}>
            <Link
              href={item.href}
              className='hover:bg-muted/40 focus-visible:bg-muted/40 flex min-h-14 items-center gap-3 px-3 py-2.5 transition outline-none'
            >
              <span className='bg-muted flex size-8 shrink-0 items-center justify-center rounded-md'>
                <Icon className='size-4' aria-hidden />
              </span>
              <span className='min-w-0 flex-1'>
                <span className='block text-sm font-medium'>{item.title}</span>
                {item.hint && (
                  <span
                    className='text-muted-foreground block truncate text-xs'
                    suppressHydrationWarning
                  >
                    {item.hint}
                  </span>
                )}
              </span>
              <Icons.chevronRight className='text-muted-foreground size-4 shrink-0' aria-hidden />
            </Link>
          </li>
        );
      })}
    </ul>
  );
}

function DayNumbers({ today, has, tracked }: { today: SiteToday; has: Has; tracked: boolean }) {
  const t = useTranslations('insights.today');
  const format = useFormatter();
  const n = today.numbers;
  const currency = mainCurrency(n.paid_today, n.paid_same_time_last_week);
  const paid = n.paid_today.find((r) => r.currency === currency);
  const before = n.paid_same_time_last_week.find((r) => r.currency === currency);
  const otherCurrencies = n.paid_today.filter((r) => r.currency !== currency).length;

  const tiles: (StatTileProps | false)[] = [
    (has('payments') || !!currency) && {
      label: t('paidToday'),
      value: currency
        ? format.number(minorToMajor(paid?.amount ?? 0, currency), moneyFormat(currency))
        : '0',
      hint:
        (paid ? t('payments', { count: paid.count }) : t('noPaymentYet')) +
        (otherCurrencies ? ` · ${t('otherCurrencies', { count: otherCurrencies })}` : ''),
      delta: currency ? percentChange(paid?.amount ?? 0, before?.amount ?? 0) : null,
      deltaLabel: t('vsLastWeek'),
      icon: 'creditCard',
      href: '/dashboard/site/payments'
    },
    has('bookings') && {
      label: t('bookingsToday'),
      value: n.bookings_today,
      icon: 'calendar',
      href: '/dashboard/site/appointments'
    },
    {
      label: t('requestsToday'),
      value: n.requests_today,
      icon: 'inbox',
      href: '/dashboard/site/requests'
    },
    has('waitlist') && {
      label: t('servedToday'),
      value: n.waitlist_served_today,
      icon: 'hourglass',
      href: '/dashboard/site/waitlist'
    },
    tracked && {
      label: t('visitorsYesterday'),
      value: format.number(n.visitors_yesterday),
      icon: 'eye',
      href: '/dashboard/site/analytics'
    }
  ];
  const shown = tiles.filter(Boolean) as StatTileProps[];

  return (
    <div className='grid grid-cols-2 gap-3 xl:grid-cols-3'>
      {shown.map((tile) => (
        <StatTile key={tile.label} {...tile} />
      ))}
    </div>
  );
}

const AGENDA_SHOWN = 8;

/** Today's appointments in order; past ones fade, the next one is marked. */
function Agenda({ today }: { today: SiteToday }) {
  const t = useTranslations('insights.today');
  const status = useTranslations('site.appointments.status');
  const now = useNow();
  const clock = siteClock(now, today.timezone);
  const rows = today.agenda;

  if (!rows.length) {
    return (
      <div className='text-muted-foreground flex items-center gap-2 rounded-lg border border-dashed p-4 text-sm'>
        <Icons.calendar className='size-4 shrink-0' aria-hidden />
        {t('agendaEmpty')}
      </div>
    );
  }

  const nextId = rows.find((a) => a.time.slice(0, 5) >= clock && a.status !== 'completed')?.id;
  const shown = rows.slice(0, AGENDA_SHOWN);
  return (
    <div className='space-y-2'>
      <ul className='divide-y rounded-lg border'>
        {shown.map((a) => (
          <AgendaRow
            key={a.id}
            a={a}
            past={a.time.slice(0, 5) < clock}
            next={a.id === nextId}
            statusLabel={status(a.status)}
            nextLabel={t('next')}
          />
        ))}
      </ul>
      {rows.length > AGENDA_SHOWN && (
        <Link
          href='/dashboard/site/appointments'
          className='text-muted-foreground hover:text-foreground inline-flex items-center gap-1 text-xs underline-offset-4 hover:underline'
        >
          {t('agendaMore', { count: rows.length - AGENDA_SHOWN })}
          <Icons.chevronRight className='size-3.5' aria-hidden />
        </Link>
      )}
    </div>
  );
}

function AgendaRow({
  a,
  past,
  next,
  statusLabel,
  nextLabel
}: {
  a: TodayAppointment;
  past: boolean;
  next: boolean;
  statusLabel: string;
  nextLabel: string;
}) {
  const detail = [a.service_name, a.team_member_name].filter(Boolean).join(' · ');
  return (
    <li suppressHydrationWarning className={past && !next ? 'opacity-55' : undefined}>
      <Link
        href='/dashboard/site/appointments'
        className='hover:bg-muted/40 focus-visible:bg-muted/40 flex min-h-12 items-center gap-3 px-3 py-2 transition outline-none'
      >
        <span className='w-12 shrink-0 text-sm font-semibold tabular-nums'>
          {a.time.slice(0, 5)}
        </span>
        <span className='min-w-0 flex-1'>
          <span className='block truncate text-sm font-medium'>{a.customer_name}</span>
          {detail && <span className='text-muted-foreground block truncate text-xs'>{detail}</span>}
        </span>
        {a.price_label && (
          <span className='text-muted-foreground hidden shrink-0 text-xs tabular-nums sm:block'>
            {a.price_label}
          </span>
        )}
        {next ? (
          <Badge suppressHydrationWarning>{nextLabel}</Badge>
        ) : (
          <Badge variant={a.status === 'pending' ? 'outline' : 'secondary'}>{statusLabel}</Badge>
        )}
      </Link>
    </li>
  );
}
