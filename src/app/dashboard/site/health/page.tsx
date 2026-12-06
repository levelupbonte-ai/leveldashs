import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { SitePage } from '@/features/site/components/site-page';
import { SiteHealthView } from '@/features/monitor/components/site-health';
import { siteHealthQueryOptions } from '@/features/monitor/api/queries';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('site.pages.health');
  return { title: t('title') };
}

export default async function Page() {
  const t = await getTranslations('site.pages.health');
  return (
    <SitePage
      title={t('title')}
      description={t('description')}
      prefetch={(qc, db, websiteId) => {
        void qc.prefetchQuery(siteHealthQueryOptions(db, websiteId));
      }}
    >
      <SiteHealthView />
    </SitePage>
  );
}
