import { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { redirect } from 'next/navigation';
import AuthShell from '@/features/auth/components/auth-shell';
import OnboardingFlow from '@/features/auth/components/onboarding-flow';
import { RecordLastMethod } from '@/features/auth/components/record-last-method';
import { claimSiteOwnership } from '@/lib/access/server';
import { getAccessRequest, hasDashboardAccess, PENDING_PATH } from '@/lib/auth/access';
import { mfaChallengeUrl, needsMfaChallenge } from '@/lib/auth/mfa';
import { isExternalNext, safeNext } from '@/lib/auth/redirect';
import { getDashboardSession } from '@/lib/auth/session';
import { LEGAL_VERSION } from '@/lib/legal';
import { createClient } from '@/lib/supabase/server';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('auth.onboarding');
  return { title: t('metaTitle'), description: t('metaDescription') };
}

export default async function Page(props: { searchParams: Promise<{ next?: string }> }) {
  const { next } = await props.searchParams;
  const destination = safeNext(next);
  const session = await getDashboardSession();
  if (!session) redirect(`/auth/sign-in?next=${encodeURIComponent('/auth/onboarding')}`);

  const db = await createClient();
  // Authenticator app already set up: the 6-digit code comes before anything else.
  const {
    data: { user }
  } = await db.auth.getUser();
  if (await needsMfaChallenge(db, user)) {
    redirect(mfaChallengeUrl(`/auth/onboarding?next=${encodeURIComponent(destination)}`));
  }

  // A pre-registered owner e-mail matches this (confirmed) account: linked now.
  const claimed = !hasDashboardAccess(session) && (await claimSiteOwnership(db));
  const hasAccess = claimed || hasDashboardAccess(session);
  const request = await getAccessRequest(session.user.id);
  const forOtherApp = isExternalNext(destination);
  // Turned down by the team: the status page. Visitors heading back to another
  // LevelUp app keep going there.
  if (!hasAccess && !forOtherApp && request?.status === 'rejected') redirect(PENDING_PATH);

  // Accounts created without the sign-up checkbox (e.g. Google from the sign-in
  // page) accept the current legal documents here, on the profile step.
  const { data: acceptance } = await db
    .from('legal_acceptances')
    .select('id')
    .eq('user_id', session.user.id)
    .eq('version', LEGAL_VERSION)
    .maybeSingle();

  // Name and legal terms already saved: straight to "how do you get a site".
  const { fullName, email } = session.user;
  const profileDone = !!acceptance && !!fullName && fullName !== email.split('@')[0];

  const t = await getTranslations('auth.onboarding');
  return (
    <AuthShell title={t('title')} description={t('description')}>
      <RecordLastMethod />
      <OnboardingFlow
        user={session.user}
        destination={destination}
        hasAccess={hasAccess}
        needsLegalAcceptance={!acceptance}
        initialStep={profileDone && !hasAccess && !forOtherApp ? 'choose' : 'profile'}
      />
    </AuthShell>
  );
}
