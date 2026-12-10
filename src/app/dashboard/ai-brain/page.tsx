import { HydrationBoundary, dehydrate } from '@tanstack/react-query';
import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import { getTranslations } from 'next-intl/server';
import { Suspense } from 'react';
import PageContainer from '@/components/layout/page-container';
import { MfaStepNotice } from '@/components/mfa-step-notice';
import { Skeleton } from '@/components/ui/skeleton';
import { aiBrainQueryOptions, aiTemperaturesQueryOptions } from '@/features/ai-brain/api/queries';
import { AiBrainView } from '@/features/ai-brain/components/ai-brain-view';
import { requireDashboardSession } from '@/lib/auth/session';
import { getQueryClient } from '@/lib/query-client';
import { createClient } from '@/lib/supabase/server';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('aiBrain');
  return { title: t('pageTitle') };
}

// LevelUp staff only. The list itself is protected by the database (platform
// admins on a two-step verified session); clients get a plain 404.
export default async function AiBrainPage() {
  await requireDashboardSession();
  const db = await createClient();
  const { data: staff } = await db.rpc('billing_viewer_is_staff');
  if (staff !== true) notFound();
  const t = await getTranslations('aiBrain');
  const { data: aal } = await db.auth.mfa.getAuthenticatorAssuranceLevel();
  const verified = aal?.currentLevel === 'aal2';

  const queryClient = getQueryClient();
  if (verified) {
    void queryClient.prefetchQuery(aiBrainQueryOptions(db));
    void queryClient.prefetchQuery(aiTemperaturesQueryOptions(db));
  }

  return (
    <PageContainer pageTitle={t('pageTitle')} pageDescription={t('description')}>
      {verified ? (
        <HydrationBoundary state={dehydrate(queryClient)}>
          <Suspense fallback={<Skeleton className='h-64 w-full' />}>
            <AiBrainView />
          </Suspense>
        </HydrationBoundary>
      ) : (
        <MfaStepNotice />
      )}
    </PageContainer>
  );
}
