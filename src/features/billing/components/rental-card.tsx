'use client';

import { useQuery } from '@tanstack/react-query';
import { useFormatter, useTranslations } from 'next-intl';
import { Icons } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { buttonVariants } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Progress } from '@/components/ui/progress';
import { createClient } from '@/lib/supabase/client';
import { cn } from '@/lib/utils';
import { rentalStatusQueryOptions } from '../api/queries';
import type { RentalStatus } from '../api/types';
import { formatMoney } from '../lib/format';
import { CONTACT_EMAIL } from './charges-card';

/** The site rental, when the organization rents its site (nothing otherwise). */
export function RentalCard({
  organizationId,
  showMoney
}: {
  organizationId: string;
  /** Owners and admins: amounts. Other members see the progress only. */
  showMoney: boolean;
}) {
  const db = createClient();
  const { data: rental } = useQuery(rentalStatusQueryOptions(db, organizationId));
  if (!rental || rental.end_reason === 'left') return null;
  return <RentalCardView rental={rental} showMoney={showMoney} />;
}

/** Same card from plain data (no fetching). */
export function RentalCardView({
  rental,
  showMoney
}: {
  rental: RentalStatus;
  showMoney: boolean;
}) {
  const t = useTranslations('billing.rental');
  const format = useFormatter();
  const fmt = (amount: number) => formatMoney(format.number, amount, rental.currency);
  const day = (value: string) =>
    format.dateTime(new Date(`${value.slice(0, 10)}T12:00:00`), { dateStyle: 'long' });
  const left = Math.max(rental.months_to_own - rental.months_paid, 0);
  const percent = Math.min(100, (rental.months_paid / rental.months_to_own) * 100);
  const plan = rental.plan_name ?? t('planFallback');

  if (rental.owned) {
    return (
      <Card>
        <CardHeader>
          <CardDescription className='flex items-center gap-2'>
            <Icons.badgeCheck className='text-primary size-4' />
            {t('title')}
          </CardDescription>
          <CardTitle className='text-xl'>{t('owned.title')}</CardTitle>
        </CardHeader>
        <CardContent className='space-y-2 text-sm'>
          <p className='text-muted-foreground'>
            {rental.owned_at ? t('owned.since', { date: day(rental.owned_at) }) : t('owned.paid')}
          </p>
          {showMoney && rental.plan_price > 0 ? (
            <p>{t('owned.keeps', { plan, amount: fmt(rental.plan_price) })}</p>
          ) : null}
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardHeader className='flex flex-row flex-wrap items-start justify-between gap-3'>
        <div className='space-y-1.5'>
          <CardDescription className='flex items-center gap-2'>
            <Icons.contract className='size-4' />
            {t('title')}
          </CardDescription>
          <CardTitle className='text-xl'>
            {t('month', { month: rental.current_month, total: rental.months_to_own })}
          </CardTitle>
        </div>
        <Badge variant='secondary'>{t(`size.${rental.size}`)}</Badge>
      </CardHeader>
      <CardContent className='space-y-6'>
        <div className='space-y-2'>
          <div className='flex items-baseline justify-between gap-2 text-sm'>
            <span className='font-medium tabular-nums'>
              {t('paid', { paid: rental.months_paid, total: rental.months_to_own })}
            </span>
            <span className='text-muted-foreground'>
              {left > 0 ? t('ownsIn', { count: left }) : t('lastMonth')}
            </span>
          </div>
          <Progress value={percent} aria-label={t('progressLabel')} />
          <p className='text-muted-foreground text-xs'>
            {t('ownsOn', { date: day(rental.owns_on) })}
          </p>
        </div>

        <div className={cn('grid gap-4', showMoney && 'sm:grid-cols-2')}>
          {showMoney ? (
            <div className='space-y-2 rounded-lg border p-4'>
              <p className='text-muted-foreground text-xs font-medium tracking-wide uppercase'>
                {t('eachMonth')}
              </p>
              <p className='text-2xl font-semibold tabular-nums'>{fmt(rental.monthly_total)}</p>
              <dl className='space-y-1 text-sm'>
                {rental.plan_price > 0 ? (
                  <div className='flex justify-between gap-3'>
                    <dt className='text-muted-foreground'>{t('planLine', { plan })}</dt>
                    <dd className='tabular-nums'>{fmt(rental.plan_price)}</dd>
                  </div>
                ) : null}
                <div className='flex justify-between gap-3'>
                  <dt className='text-muted-foreground'>{t('rentLine')}</dt>
                  <dd className='tabular-nums'>{fmt(rental.monthly_amount)}</dd>
                </div>
              </dl>
              <p className='text-muted-foreground text-xs'>{t('afterOwned', { plan })}</p>
            </div>
          ) : null}

          <div className='space-y-3 rounded-lg border p-4'>
            <p className='text-muted-foreground text-xs font-medium tracking-wide uppercase'>
              {t('commitment')}
            </p>
            <p className='text-sm'>
              {rental.can_leave
                ? t('commitmentDone')
                : t('commitmentLeft', { months: rental.min_months })}
            </p>
            {showMoney && left > 0 ? (
              <div className='space-y-2 border-t pt-3'>
                <p className='text-sm'>
                  {t('buyout', { amount: fmt(rental.buyout_amount), count: left })}
                </p>
                <a
                  href={`mailto:${CONTACT_EMAIL}?subject=${encodeURIComponent(t('buyoutSubject'))}`}
                  className={cn(buttonVariants({ variant: 'outline', size: 'sm' }))}
                >
                  {t('buyoutButton')}
                  <Icons.arrowRight className='size-4' />
                </a>
              </div>
            ) : null}
          </div>
        </div>
      </CardContent>
    </Card>
  );
}
