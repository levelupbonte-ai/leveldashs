'use client';

import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { useDashboardSession } from '@/lib/auth/session-context';

/**
 * The owner's own assistant (helps run the dashboard). It lives in the header,
 * apart from the Dona section of the sidebar (Dona talks to the site's visitors),
 * so the two are never confused.
 */
export function AssistantButton() {
  const t = useTranslations('nav.items');
  const { activeWebsite } = useDashboardSession();
  if (!activeWebsite) return null;
  return (
    <Button
      variant='outline'
      size='sm'
      className='gap-1.5'
      render={<Link href='/dashboard/site/assistant' aria-label={t('assistant')} />}
      nativeButton={false}
      aria-label={t('assistant')}
    >
      <Icons.starMark className='size-4' />
      <span className='hidden sm:inline'>{t('assistant')}</span>
    </Button>
  );
}
