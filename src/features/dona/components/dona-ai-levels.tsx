'use client';

import Link from 'next/link';
import { Badge } from '@/components/ui/badge';
import { Button, buttonVariants } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Icons } from '@/components/icons';
import { Progress } from '@/components/ui/progress';
import { useErrorMessage } from '@/hooks/use-error-message';
import { createClient } from '@/lib/supabase/client';
import { cn } from '@/lib/utils';
import { useMutation, useQuery, useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import { useTranslations } from 'next-intl';
import { toast } from 'sonner';
import { rentalStatusQueryOptions } from '@/features/billing/api/queries';
import { useSiteScope } from '@/features/site/components/use-site-scope';
import { donaKeys, donaQueryOptions } from '../api/queries';
import { setDonaLevel } from '../api/service';
import {
  DONA_LEVELS,
  donaLevelRank,
  donaLevelStatus,
  donaUpgradePlan,
  type DonaLevel,
  type DonaState
} from '../api/types';

const LEVEL_ICON = { fast: 'activity', balanced: 'adjustments', expert: 'brain' } as const;

/** The IA page: Dona's brain level (within the plan) and this month's use. */
export function DonaAiLevels() {
  const scope = useSiteScope();
  const db = createClient();
  const { data: state } = useSuspenseQuery(donaQueryOptions(db, scope.websiteId));
  // A rented site on Essential: Dona comes with Pro (the lock says so).
  const { data: rental } = useQuery(rentalStatusQueryOptions(db, scope.organizationId));
  const t = useTranslations('dona.ai');
  const errorMessage = useErrorMessage();
  const queryClient = useQueryClient();

  const change = useMutation({
    mutationFn: (level: DonaLevel) => setDonaLevel(db, scope.websiteId, level),
    onSuccess: (next) => {
      queryClient.setQueryData(donaKeys.detail(scope.websiteId), next);
      toast.success(t('saved'));
    },
    onError: (error) => toast.error(errorMessage(error))
  });

  return (
    <DonaAiLevelsView
      state={state}
      renting={rental?.renting === true}
      canEdit={scope.canEdit}
      pending={change.isPending ? change.variables : null}
      onChoose={(level) => change.mutate(level)}
    />
  );
}

/** Same page from plain data (no fetching), so it can be shown with any state. */
export function DonaAiLevelsView({
  state,
  renting = false,
  canEdit,
  pending,
  onChoose
}: {
  state: DonaState;
  /** The site is rented (not yet theirs). */
  renting?: boolean;
  canEdit: boolean;
  pending: DonaLevel | null;
  onChoose: (level: DonaLevel) => void;
}) {
  const t = useTranslations('dona.ai');
  const max = state.level_max ?? 0;
  const current = state.level ?? 'fast';
  const percent = state.limit > 0 ? Math.min(100, (state.used / state.limit) * 100) : 0;

  return (
    <div className='space-y-6'>
      <Card>
        <CardContent className='grid gap-6 md:grid-cols-[minmax(0,1fr)_minmax(0,1fr)_auto] md:items-center'>
          <div className='min-w-0 space-y-1'>
            <p className='text-muted-foreground text-xs font-medium tracking-wide uppercase'>
              {t('summary.level')}
            </p>
            <div className='flex items-center gap-2'>
              <p className='text-xl font-semibold'>{max > 0 ? t(`levels.${current}.name`) : '—'}</p>
              <Badge variant={state.live ? 'default' : 'secondary'}>
                {state.live ? t('summary.live') : t('summary.off')}
              </Badge>
            </div>
          </div>
          <div className='min-w-0 space-y-2'>
            <div className='flex items-baseline justify-between gap-2'>
              <p className='text-muted-foreground text-xs font-medium tracking-wide uppercase'>
                {t('summary.month')}
              </p>
              <p className='text-sm tabular-nums'>
                {state.limit > 0
                  ? t('summary.used', { used: state.used, limit: state.limit })
                  : t('summary.noPlan')}
              </p>
            </div>
            <Progress value={percent} aria-label={t('summary.month')} />
          </div>
          <Link
            href='/dashboard/site/dona'
            className={cn(buttonVariants({ variant: 'outline', size: 'sm' }), 'justify-self-start')}
          >
            {t('summary.settings')}
            <Icons.chevronRight className='size-4' />
          </Link>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>{t('levelsTitle')}</CardTitle>
          <CardDescription>{t('levelsDescription')}</CardDescription>
        </CardHeader>
        <CardContent className='grid gap-4 lg:grid-cols-3'>
          {DONA_LEVELS.map((level) => (
            <LevelCard
              key={level}
              level={level}
              plan={donaUpgradePlan(level, renting)}
              status={donaLevelStatus(level, current, max)}
              canEdit={canEdit}
              pending={pending === level}
              busy={pending !== null}
              onChoose={() => onChoose(level)}
            />
          ))}
        </CardContent>
      </Card>

      {renting && max === 0 ? (
        <p className='text-muted-foreground flex items-start gap-2 text-sm'>
          <Icons.contract className='mt-0.5 size-4 shrink-0' />
          <span>{t('rentalNote')}</span>
        </p>
      ) : null}

      <p className='text-muted-foreground flex items-start gap-2 text-sm'>
        <Icons.info className='mt-0.5 size-4 shrink-0' />
        <span>
          {t('fallback')}
          {canEdit ? '' : ` ${t('viewer')}`}
        </span>
      </p>
    </div>
  );
}

function LevelCard({
  level,
  plan,
  status,
  canEdit,
  pending,
  busy,
  onChoose
}: {
  level: DonaLevel;
  /** The plan that opens this level for this organization. */
  plan: 'starter' | 'pro' | 'business';
  status: 'current' | 'available' | 'locked';
  canEdit: boolean;
  pending: boolean;
  busy: boolean;
  onChoose: () => void;
}) {
  const t = useTranslations('dona.ai');
  const tPlan = useTranslations('dona.ai.plans');
  const Icon = Icons[LEVEL_ICON[level]];
  const rank = donaLevelRank(level);

  return (
    <div
      className={cn(
        'flex flex-col gap-4 rounded-lg border p-4 transition-colors',
        status === 'current' && 'border-primary ring-primary/20 ring-2',
        status === 'locked' && 'bg-muted/40'
      )}
    >
      <div className='flex items-start justify-between gap-3'>
        <div className='flex items-center gap-3'>
          <span
            className={cn(
              'flex size-9 items-center justify-center rounded-md border',
              status === 'locked' ? 'text-muted-foreground' : 'text-primary'
            )}
          >
            <Icon className='size-5' />
          </span>
          <div>
            <p className='font-semibold'>{t(`levels.${level}.name`)}</p>
            <p className='text-muted-foreground text-xs'>{tPlan(plan)}</p>
          </div>
        </div>
        {status === 'current' ? (
          <Badge>{t('current')}</Badge>
        ) : status === 'locked' ? (
          <Icons.lock className='text-muted-foreground size-4' aria-label={t('lockedLabel')} />
        ) : null}
      </div>

      <p className='text-muted-foreground text-sm'>{t(`levels.${level}.description`)}</p>

      <div className='space-y-1.5'>
        <div className='flex items-center justify-between text-xs'>
          <span className='text-muted-foreground'>{t('depth')}</span>
          <span className='flex gap-1' aria-hidden>
            {[1, 2, 3].map((i) => (
              <span
                key={i}
                className={cn('h-1.5 w-5 rounded-full', i <= rank ? 'bg-primary' : 'bg-muted')}
              />
            ))}
          </span>
        </div>
      </div>

      <div className='mt-auto pt-1'>
        {status === 'current' ? (
          <Button variant='secondary' size='sm' className='w-full' disabled>
            <Icons.check className='size-4' />
            {t('inUse')}
          </Button>
        ) : status === 'locked' ? (
          <Link
            href='/dashboard/billing'
            className={cn(buttonVariants({ variant: 'outline', size: 'sm' }), 'w-full')}
          >
            {t('upgrade', { plan: tPlan(`${plan}Name`) })}
          </Link>
        ) : (
          <Button size='sm' className='w-full' disabled={!canEdit || busy} onClick={onChoose}>
            {pending ? <Icons.spinner className='size-4 animate-spin' /> : null}
            {t('choose')}
          </Button>
        )}
      </div>
    </div>
  );
}
