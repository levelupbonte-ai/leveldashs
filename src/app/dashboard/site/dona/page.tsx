import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { donaQueryOptions } from '@/features/dona/api/queries';
import { DonaSettingsForm } from '@/features/dona/components/dona-settings-form';
import { SitePage } from '@/features/site/components/site-page';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('dona.page');
  return { title: t('title') };
}

export default async function Page() {
  const t = await getTranslations('dona.page');
  return (
    <SitePage
      title={t('title')}
      description={t('description')}
      prefetch={(qc, db, websiteId) => void qc.prefetchQuery(donaQueryOptions(db, websiteId))}
    >
      <DonaSettingsForm />
    </SitePage>
  );
}
