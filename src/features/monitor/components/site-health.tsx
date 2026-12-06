'use client';

import { useSuspenseQuery } from '@tanstack/react-query';
import { useFormatter, useNow, useTranslations } from 'next-intl';
import { useState } from 'react';
import { Icons } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { createClient } from '@/lib/supabase/client';
import { cn } from '@/lib/utils';
import { useSiteScope } from '@/features/site/components/use-site-scope';
import { StatTile } from '@/features/insights/components/stat-tile';
import { siteHealthQueryOptions } from '../api/queries';
import type { MonitorState, SiteHealth } from '../api/types';

const DOT: Record<MonitorState | 'none', string> = {
  up: 'bg-emerald-500',
  slow: 'bg-amber-500',
  down: 'bg-destructive',
  blocked: 'bg-amber-500',
  none: 'bg-muted-foreground/40'
};

const ERROR_CODES = [
  'timeout',
  'dns',
  'refused',
  'reset',
  'tls',
  'connection',
  'redirects',
  'invalid_host'
] as const;

/** Short, translated reason of a failed check ("http_503" → "Server error 503"). */
export function useMonitorError() {
  const t = useTranslations('monitor.errors');
  return (error: string | null, status: number | null) => {
    if (!error) return status ? `HTTP ${status}` : '';
    const http = /^http_(\d{3})$/.exec(error);
    if (http) return t('http', { status: http[1] });
    const known = ERROR_CODES.find((code) => code === error);
    return t(known ?? 'connection');
  };
}

/** Site health: what the LevelUp Bot saw when it visited the site. */
export function SiteHealthView() {
  const t = useTranslations('monitor');
  const { websiteId } = useSiteScope();
  const [db] = useState(createClient);
  const { data } = useSuspenseQuery(siteHealthQueryOptions(db, websiteId));
  return (
    <div className='grid gap-4'>
      <StatusCard health={data} />
      <Tiles health={data} />
      <Last24h health={data} />
      <Incidents health={data} />
      <p className='text-muted-foreground flex items-start gap-2 text-xs'>
        <Icons.info className='mt-0.5 size-3.5 shrink-0' aria-hidden />
        {t('about')}
      </p>
    </div>
  );
}

function StatusCard({ health }: { health: SiteHealth }) {
  const t = useTranslations('monitor');
  const format = useFormatter();
  const now = useNow({ updateInterval: 60_000 });
  const describe = useMonitorError();
  const last = health.last;
  const state = last?.state ?? 'none';
  return (
    <Card className='gap-3'>
      <CardHeader className='gap-2'>
        <CardDescription className='flex items-center gap-2'>
          <Icons.activity className='size-4' aria-hidden />
          {health.domain}
        </CardDescription>
        <CardTitle className='flex items-center gap-3 text-2xl sm:text-3xl'>
          <span className='relative flex size-3.5'>
            {state === 'up' && (
              <span className='absolute inline-flex size-full animate-ping rounded-full bg-emerald-500 opacity-50 motion-reduce:hidden' />
            )}
            <span className={cn('relative inline-flex size-3.5 rounded-full', DOT[state])} />
          </span>
          {t(`state.${state}`)}
        </CardTitle>
        <CardDescription>
          {last
            ? t('lastCheck', {
                when: format.relativeTime(new Date(last.checked_at), now),
                ms: last.response_ms ?? 0
              })
            : t('notCheckedYet')}
          {last && last.state !== 'up' && last.state !== 'slow' && (
            <span className='text-foreground font-medium'>
              {' · '}
              {describe(last.error, last.http_status)}
            </span>
          )}
        </CardDescription>
        {state === 'blocked' && <p className='text-muted-foreground text-sm'>{t('blockedHint')}</p>}
      </CardHeader>
    </Card>
  );
}

function Tiles({ health }: { health: SiteHealth }) {
  const t = useTranslations('monitor');
  const format = useFormatter();
  const pct = (v: number | null) =>
    v === null ? '—' : `${format.number(v, { maximumFractionDigits: v === 100 ? 0 : 2 })} %`;
  const ssl = health.ssl_days_left;
  return (
    <div className='grid grid-cols-2 gap-3 lg:grid-cols-4'>
      <StatTile
        label={t('tiles.uptime24h')}
        value={pct(health.uptime_24h)}
        hint={t('tiles.checks', { count: health.checks_24h })}
        icon='circleCheck'
      />
      <StatTile
        label={t('tiles.uptime30d')}
        value={pct(health.uptime_30d)}
        hint={t('tiles.uptime7d', { value: pct(health.uptime_7d) })}
        icon='chartLine'
      />
      <StatTile
        label={t('tiles.speed')}
        value={health.avg_ms_24h === null ? '—' : t('tiles.ms', { ms: health.avg_ms_24h })}
        hint={t('tiles.speedHint')}
        icon='clock'
      />
      <StatTile
        label={t('tiles.ssl')}
        value={ssl === null ? '—' : t('tiles.days', { count: ssl })}
        hint={ssl !== null && ssl < 14 ? t('tiles.sslSoon') : t('tiles.sslHint')}
        icon={ssl !== null && ssl < 14 ? 'warning' : 'lock'}
      />
    </div>
  );
}

function Last24h({ health }: { health: SiteHealth }) {
  const t = useTranslations('monitor');
  const format = useFormatter();
  const now = useNow({ updateInterval: 60_000 });
  const byHour = new Map(health.hours.map((h) => [new Date(h.hour).getTime(), h]));
  const start = new Date(now);
  start.setMinutes(0, 0, 0);
  const slots = Array.from({ length: 24 }, (_, i) => {
    const time = start.getTime() - (23 - i) * 3_600_000;
    return { time, hour: byHour.get(time) ?? null };
  });
  const max = Math.max(1000, ...health.hours.map((h) => h.avg_ms ?? 0));
  return (
    <Card>
      <CardHeader>
        <CardTitle className='text-base'>{t('last24h.title')}</CardTitle>
        <CardDescription>{t('last24h.description')}</CardDescription>
      </CardHeader>
      <CardContent>
        <ol className='flex h-28 items-end gap-1' aria-label={t('last24h.title')}>
          {slots.map(({ time, hour }) => {
            const label = format.dateTime(new Date(time), { hour: 'numeric' });
            const status = !hour
              ? t('last24h.noData')
              : hour.down > 0
                ? t('last24h.down', { count: hour.down })
                : t('tiles.ms', { ms: hour.avg_ms ?? 0 });
            const height = hour?.avg_ms ? Math.max(12, Math.round((hour.avg_ms / max) * 100)) : 12;
            return (
              <li
                key={time}
                title={`${label} · ${status}`}
                className='flex h-full min-w-0 flex-1 flex-col justify-end'
              >
                <span className='sr-only'>{`${label}: ${status}`}</span>
                <span
                  className={cn(
                    'block w-full rounded-sm',
                    !hour ? 'bg-muted' : hour.down > 0 ? 'bg-destructive' : 'bg-emerald-500/80'
                  )}
                  style={{ height: `${hour && hour.down > 0 ? 100 : height}%` }}
                />
              </li>
            );
          })}
        </ol>
        <div className='text-muted-foreground mt-2 flex justify-between text-xs'>
          <span>{t('last24h.ago')}</span>
          <span>{t('last24h.now')}</span>
        </div>
      </CardContent>
    </Card>
  );
}

function Incidents({ health }: { health: SiteHealth }) {
  const t = useTranslations('monitor');
  const format = useFormatter();
  const now = useNow({ updateInterval: 60_000 });
  const describe = useMonitorError();
  return (
    <Card>
      <CardHeader>
        <CardTitle className='text-base'>{t('incidents.title')}</CardTitle>
        <CardDescription>{t('incidents.description')}</CardDescription>
      </CardHeader>
      <CardContent>
        {health.incidents.length === 0 ? (
          <p className='text-muted-foreground flex items-center gap-2 text-sm'>
            <Icons.shieldCheck className='size-4 text-emerald-600' aria-hidden />
            {t('incidents.none')}
          </p>
        ) : (
          <ul className='divide-y rounded-lg border'>
            {health.incidents.map((incident) => {
              const start = new Date(incident.started_at);
              const end = incident.resolved_at ? new Date(incident.resolved_at) : now;
              const minutes = Math.max(1, Math.round((end.getTime() - start.getTime()) / 60_000));
              return (
                <li
                  key={incident.id}
                  className='flex flex-wrap items-center justify-between gap-2 px-3 py-2 text-sm'
                >
                  <span className='flex flex-col'>
                    <span className='font-medium'>
                      {format.dateTime(start, { dateStyle: 'medium', timeStyle: 'short' })}
                    </span>
                    <span className='text-muted-foreground text-xs'>
                      {describe(incident.error, incident.http_status)}
                    </span>
                  </span>
                  {incident.resolved_at ? (
                    <Badge variant='secondary'>{t('incidents.lasted', { minutes })}</Badge>
                  ) : (
                    <Badge variant='destructive'>{t('incidents.ongoing', { minutes })}</Badge>
                  )}
                </li>
              );
            })}
          </ul>
        )}
      </CardContent>
    </Card>
  );
}
