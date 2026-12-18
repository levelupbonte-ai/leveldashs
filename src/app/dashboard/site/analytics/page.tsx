import type { Metadata } from 'next';
import type { SearchParams } from 'nuqs/server';
import { getTranslations } from 'next-intl/server';
import { SitePage } from '@/features/site/components/site-page';
import { AnalyticsView } from '@/features/insights/components/analytics-view';
import { metaPixelQueryOptions } from '@/features/site/api/queries';
import { MetaPixelCard } from '@/features/site/components/meta-pixel-card';
import { analyticsQueryOptions, countriesQueryOptions } from '@/features/insights/api/queries';
import { rangeSearchParamsCache } from '@/lib/searchparams';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('site.pages.analytics');
  return { title: t('title') };
}

export default async function Page(props: { searchParams: Promise<SearchParams> }) {
  const { range } = rangeSearchParamsCache.parse(await props.searchParams);
  const t = await getTranslations('site.pages.analytics');
  return (
    <SitePage
      title={t('title')}
      description={t('description')}
      prefetch={(qc, db, websiteId) => {
        void qc.prefetchQuery(analyticsQueryOptions(db, websiteId, range));
        void qc.prefetchQuery(countriesQueryOptions(db, websiteId, range));
        void qc.prefetchQuery(metaPixelQueryOptions(db, websiteId));
      }}
    >
      <div className='space-y-6'>
        <AnalyticsView />
        <MetaPixelCard />
      </div>
    </SitePage>
  );
}
