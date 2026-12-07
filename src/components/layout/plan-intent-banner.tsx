'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { useSyncExternalStore } from 'react';
import { Icons } from '@/components/icons';
import { Button, buttonVariants } from '@/components/ui/button';
import { useDashboardSession } from '@/lib/auth/session-context';
import { hasRole } from '@/lib/auth/types';
import { clearPlanIntent, PAID_PLAN_NAMES, readPlanIntent } from '@/lib/plan-intent';

// "Later" re-renders the banner (the cookie itself has no change event).
const listeners = new Set<() => void>();
function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

/**
 * "You picked Pro: activate it" after signing up from the pricing page. Shown
 * to owners and admins until they pay (Billing opens the payment) or press
 * "Later". Billing forgets the wish once that plan is active.
 */
export function PlanIntentBanner() {
  const t = useTranslations('planIntent');
  const pathname = usePathname();
  const { activeOrg, isPlatformAdmin } = useDashboardSession();
  const plan = useSyncExternalStore(subscribe, readPlanIntent, () => null);

  const canManage = !!activeOrg && (isPlatformAdmin || hasRole(activeOrg.role, 'admin'));
  if (!plan || !canManage || pathname.startsWith('/dashboard/billing')) return null;
  const name = PAID_PLAN_NAMES[plan];

  return (
    <div
      role='status'
      className='bg-primary/5 border-primary/20 mx-4 mt-4 flex flex-col gap-3 rounded-lg border p-4 sm:flex-row sm:items-center md:mx-6'
    >
      <Icons.starMark className='text-primary size-5 shrink-0' aria-hidden />
      <div className='min-w-0 flex-1 text-sm'>
        <p className='font-medium'>{t('title', { plan: name })}</p>
        <p className='text-muted-foreground'>{t('description')}</p>
      </div>
      <div className='flex gap-2'>
        <Link href={`/dashboard/billing?plan=${plan}`} className={buttonVariants({ size: 'sm' })}>
          {t('activate', { plan: name })}
        </Link>
        <Button
          size='sm'
          variant='ghost'
          onClick={() => {
            clearPlanIntent();
            listeners.forEach((listener) => listener());
          }}
        >
          {t('later')}
        </Button>
      </div>
    </div>
  );
}
