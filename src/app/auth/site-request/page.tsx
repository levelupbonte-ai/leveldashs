import { Metadata } from 'next';
import Link from 'next/link';
import { getTranslations } from 'next-intl/server';
import { redirect } from 'next/navigation';
import { Icons } from '@/components/icons';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { buttonVariants } from '@/components/ui/button';
import AuthShell from '@/features/auth/components/auth-shell';
import { SiteRequestForm } from '@/features/site-request/site-request-form';
import { SiteRequestList } from '@/features/site-request/site-request-list';
import { parseSiteRequestQuery, type SiteRequestRow } from '@/features/site-request/types';
import { hasDashboardAccess } from '@/lib/auth/access';
import { mfaChallengeUrl, needsMfaChallenge } from '@/lib/auth/mfa';
import { getDashboardSession } from '@/lib/auth/session';
import { LEGAL_VERSION } from '@/lib/legal';
import { createClient } from '@/lib/supabase/server';

const SELF = '/auth/site-request';
const MAIN_SITE = 'https://levelup-ecosystem.com/projects';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('auth.siteRequest');
  return { title: t('metaTitle'), robots: { index: false, follow: false } };
}

// "Je veux ce site" (levelup-ecosystem.com/rent/<site>): the visitor creates a
// free account (or signs in), sends the request here, then follows LevelUp's
// answer on this page and by e-mail.
export default async function Page(props: {
  searchParams: Promise<Record<string, string | string[] | undefined>>;
}) {
  const q = await props.searchParams;
  const wanted = parseSiteRequestQuery(q);
  const self = wanted
    ? `${SELF}?${new URLSearchParams({ site: wanted.site, name: wanted.siteName, size: wanted.size, mode: wanted.mode })}`
    : SELF;

  const db = await createClient();
  const {
    data: { user }
  } = await db.auth.getUser();
  if (!user) redirect(`/auth/sign-up?next=${encodeURIComponent(self)}`);
  if (await needsMfaChallenge(db, user)) redirect(mfaChallengeUrl(self));
  const session = await getDashboardSession();
  if (!session) redirect(`/auth/sign-in?next=${encodeURIComponent(self)}`);

  // Name and current legal terms first (same profile step as every account).
  const { data: acceptance } = await db
    .from('legal_acceptances')
    .select('id')
    .eq('user_id', user.id)
    .eq('version', LEGAL_VERSION)
    .maybeSingle();
  if (!acceptance) redirect(`/auth/onboarding?next=${encodeURIComponent(self)}`);

  const [{ data: rows }, { data: org }] = await Promise.all([
    db
      .from('site_requests')
      .select('id, site_slug, site_name, size, mode, status, reply, created_at')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false })
      .limit(20),
    db.from('access_requests').select('business_name').eq('user_id', user.id).maybeSingle()
  ]);
  const requests = (rows ?? []) as SiteRequestRow[];
  const sent = q.sent === '1';
  const member = hasDashboardAccess(session);

  const t = await getTranslations('auth.siteRequest');
  return (
    <AuthShell
      title={wanted && !sent ? t('title') : t('titleList')}
      description={wanted && !sent ? t('description') : t('descriptionList')}
    >
      <div className='space-y-6'>
        {sent && (
          <Alert role='status'>
            <Icons.check />
            <AlertDescription>{t('sent')}</AlertDescription>
          </Alert>
        )}
        {wanted && !sent && (
          <SiteRequestForm
            site={wanted.site}
            siteName={wanted.siteName}
            size={wanted.size}
            mode={wanted.mode}
            defaultBusinessName={org?.business_name ?? ''}
          />
        )}
        <SiteRequestList rows={requests} />
        {!wanted && requests.length === 0 && (
          <p className='text-muted-foreground text-sm'>{t('empty')}</p>
        )}
        <p className='text-muted-foreground text-center text-xs break-all'>
          {t('signedInAs', { email: user.email ?? '' })}
        </p>
        <Link
          href={member ? '/dashboard/site' : MAIN_SITE}
          className={buttonVariants({
            variant: 'ghost',
            className: 'text-muted-foreground w-full'
          })}
        >
          {member ? t('backDashboard') : t('backSite')}
        </Link>
      </div>
    </AuthShell>
  );
}
