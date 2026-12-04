import { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { redirect } from 'next/navigation';
import AuthShell from '@/features/auth/components/auth-shell';
import { ConnectSiteForm } from '@/features/site/components/connect/connect-site-form';
import { hasDashboardAccess } from '@/lib/auth/access';
import { mfaChallengeUrl, needsMfaChallenge } from '@/lib/auth/mfa';
import { getDashboardSession } from '@/lib/auth/session';
import { createClient } from '@/lib/supabase/server';

const SELF = '/auth/connect';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('site.connect.form');
  return { title: t('metaTitle'), robots: { index: false, follow: false } };
}

// "Connect your site" (docs/offer.md): someone with a website built anywhere
// adds it to LevelUp on their own, for free. Signed-out visitors sign in (or
// create their account) first and come back here.
export default async function Page() {
  const db = await createClient();
  const {
    data: { user }
  } = await db.auth.getUser();
  if (!user) redirect(`/auth/sign-up?next=${encodeURIComponent(SELF)}`);
  if (await needsMfaChallenge(db, user)) redirect(mfaChallengeUrl(SELF));
  const session = await getDashboardSession();
  const back = session && hasDashboardAccess(session) ? '/dashboard/site' : '/auth/onboarding';
  const t = await getTranslations('site.connect.form');
  return (
    <AuthShell title={t('title')} description={t('description')}>
      <ConnectSiteForm email={user.email ?? ''} backHref={back} />
    </AuthShell>
  );
}
