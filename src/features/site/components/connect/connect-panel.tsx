'use client';

import { useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { useState } from 'react';
import { Icons } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button, buttonVariants } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { useNow } from '@/features/insights/lib/use-now';
import { createClient } from '@/lib/supabase/client';
import { cn } from '@/lib/utils';
import { integrationQueryOptions, siteKeys } from '../../api/queries';
import { CodeBlock } from '../developers/code-block';
import { tagInstalled } from '../developers/overview';
import { FORM_SNIPPET, tagSnippet } from '../developers/snippets';
import { useSiteScope } from '../use-site-scope';

/** Where to paste the line, per site builder (steps are translated). */
const PLATFORMS = ['wordpress', 'wix', 'shopify', 'webflow', 'squarespace', 'html'] as const;
type Platform = (typeof PLATFORMS)[number];
const STEP_COUNT: Record<Platform, number> = {
  wordpress: 4,
  wix: 4,
  shopify: 4,
  webflow: 3,
  squarespace: 3,
  html: 2
};

/**
 * "Connect your site": the one line to paste in the site the person already has,
 * where to paste it on each site builder, and a light that turns green on the
 * first visit of their site (the LevelUp tag reports in). Waiting: re-checks
 * every 10 seconds.
 */
export function ConnectPanel() {
  const scope = useSiteScope();
  const t = useTranslations('site.connect');
  const db = createClient();
  const qc = useQueryClient();
  const now = useNow();
  const [checking, setChecking] = useState(false);
  const { data: site } = useSuspenseQuery({
    ...integrationQueryOptions(db, scope.websiteId),
    refetchInterval: (query) =>
      query.state.data && tagInstalled(query.state.data, Date.now()) ? false : 10_000
  });
  const connected = tagInstalled(site, now);
  const domain = site.primary_domain ?? site.allowed_origins[0]?.replace(/^https?:\/\//, '') ?? '';

  async function checkNow() {
    setChecking(true);
    await qc.invalidateQueries({ queryKey: siteKeys.integration(scope.websiteId) });
    setChecking(false);
  }

  return (
    <div className='grid grid-cols-1 gap-6 xl:grid-cols-[minmax(0,1fr)_340px]'>
      <div className='min-w-0 space-y-6'>
        {/* Status */}
        <Card
          className={cn(
            connected && 'border-emerald-600/30 bg-emerald-500/5 dark:border-emerald-400/30'
          )}
        >
          <CardContent className='flex flex-col gap-4 sm:flex-row sm:items-center'>
            <span
              className={cn(
                'flex size-11 shrink-0 items-center justify-center rounded-full',
                connected ? 'bg-emerald-500/15 text-emerald-600' : 'bg-muted text-muted-foreground'
              )}
              aria-hidden
            >
              {connected ? (
                <Icons.circleCheck className='size-6' />
              ) : (
                <Icons.plug className='size-5' />
              )}
            </span>
            <div className='min-w-0 flex-1'>
              <p className='font-semibold'>
                {connected ? t('status.connectedTitle') : t('status.waitingTitle')}
              </p>
              <p className='text-muted-foreground text-sm'>
                {connected
                  ? t('status.connectedBody', { domain: site.tag_last_seen_origin ?? domain })
                  : t('status.waitingBody', { domain })}
              </p>
            </div>
            {connected ? (
              <Badge className='border-emerald-600/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300'>
                {t('status.badgeOn')}
              </Badge>
            ) : (
              <Button
                variant='outline'
                size='sm'
                onClick={() => void checkNow()}
                disabled={checking}
              >
                {checking ? (
                  <Icons.spinner className='size-4 animate-spin' aria-hidden />
                ) : (
                  <Icons.refresh className='size-4' aria-hidden />
                )}
                {t('status.check')}
              </Button>
            )}
          </CardContent>
        </Card>

        {/* Step 1: the line */}
        <Card>
          <CardHeader>
            <CardTitle>{t('copy.title')}</CardTitle>
            <CardDescription>{t('copy.body')}</CardDescription>
          </CardHeader>
          <CardContent className='space-y-3'>
            <CodeBlock code={tagSnippet(site.id)} label='HTML' />
            <p className='text-muted-foreground text-xs'>{t('copy.safe')}</p>
          </CardContent>
        </Card>

        {/* Step 2: where to paste it */}
        <Card>
          <CardHeader>
            <CardTitle>{t('paste.title')}</CardTitle>
            <CardDescription>{t('paste.body')}</CardDescription>
          </CardHeader>
          <CardContent>
            <Tabs defaultValue='wordpress'>
              <div className='-mx-4 overflow-x-auto px-4 sm:mx-0 sm:px-0'>
                <TabsList className='w-max'>
                  {PLATFORMS.map((p) => (
                    <TabsTrigger key={p} value={p}>
                      {t(`platforms.${p}.name`)}
                    </TabsTrigger>
                  ))}
                </TabsList>
              </div>
              {PLATFORMS.map((p) => (
                <TabsContent key={p} value={p} className='pt-4'>
                  <ol className='space-y-3'>
                    {Array.from({ length: STEP_COUNT[p] }, (_, i) => (
                      <li key={i} className='flex gap-3 text-sm'>
                        <span className='bg-muted flex size-6 shrink-0 items-center justify-center rounded-full text-xs font-semibold'>
                          {i + 1}
                        </span>
                        <span className='pt-0.5 leading-relaxed'>
                          {t(`platforms.${p}.step${i + 1}` as 'platforms.wordpress.step1')}
                        </span>
                      </li>
                    ))}
                  </ol>
                  {(p === 'wix' || p === 'webflow' || p === 'squarespace') && (
                    <p className='text-muted-foreground mt-4 rounded-md border border-dashed p-3 text-xs'>
                      {t(`platforms.${p}.note` as 'platforms.wix.note')}
                    </p>
                  )}
                </TabsContent>
              ))}
            </Tabs>
          </CardContent>
        </Card>

        {/* Step 3: open the site */}
        <Card>
          <CardHeader>
            <CardTitle>{t('visit.title')}</CardTitle>
            <CardDescription>{t('visit.body')}</CardDescription>
          </CardHeader>
          {domain && (
            <CardContent>
              <a
                href={`https://${domain}`}
                target='_blank'
                rel='noreferrer'
                className={buttonVariants({ variant: 'outline' })}
              >
                {t('visit.open', { domain })}
                <Icons.externalLink className='size-4' aria-hidden />
              </a>
            </CardContent>
          )}
        </Card>
      </div>

      <div className='space-y-6'>
        <Card>
          <CardHeader>
            <CardTitle className='text-base'>{t('help.title')}</CardTitle>
            <CardDescription>{t('help.body')}</CardDescription>
          </CardHeader>
          <CardContent>
            <Link href='/dashboard/chat' className={buttonVariants({ className: 'w-full' })}>
              <Icons.chat className='size-4' aria-hidden />
              {t('help.cta')}
            </Link>
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle className='text-base'>{t('forms.title')}</CardTitle>
            <CardDescription>{t('forms.body')}</CardDescription>
          </CardHeader>
          <CardContent>
            <CodeBlock code={FORM_SNIPPET} label='HTML' />
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle className='text-base'>{t('plan.title')}</CardTitle>
            <CardDescription>{t('plan.body')}</CardDescription>
          </CardHeader>
          <CardContent>
            <Link
              href='/dashboard/billing'
              className={buttonVariants({ variant: 'outline', className: 'w-full' })}
            >
              {t('plan.cta')}
            </Link>
          </CardContent>
        </Card>
      </div>
    </div>
  );
}
