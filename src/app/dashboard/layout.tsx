import KBar from '@/components/kbar';
import { RegisterServiceWorker } from '@/components/pwa/register-sw';
import { NotificationsPrompt } from '@/features/client-portal/components/notifications-prompt';
import AppSidebar from '@/components/layout/app-sidebar';
import Header from '@/components/layout/header';
import { InfoSidebar } from '@/components/layout/info-sidebar';
import { PlanIntentBanner } from '@/components/layout/plan-intent-banner';
import { SetupChecklist } from '@/components/layout/setup-checklist';
import { InfobarProvider } from '@/components/ui/infobar';
import { SidebarInset, SidebarProvider } from '@/components/ui/sidebar';
import { IdleTimeout } from '@/features/auth/components/idle-timeout';
import { RecordLastMethod } from '@/features/auth/components/record-last-method';
import { AccessGate } from '@/features/contracts/components/access-gate';
import { claimSiteOwnership } from '@/lib/access/server';
import { getAccessState, noAccessPath } from '@/lib/auth/access';
import { createClient } from '@/lib/supabase/server';
import { requireDashboardSession } from '@/lib/auth/session';
import { SessionProvider } from '@/lib/auth/session-context';
import type { Metadata } from 'next';
import type { NavGroup } from '@/types';
import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import { getTranslations } from 'next-intl/server';

export async function generateMetadata(): Promise<Metadata> {
  const t = await getTranslations('metadata.dashboard');
  return {
    title: t('title'),
    description: t('description'),
    robots: {
      index: false,
      follow: false
    }
  };
}

export default async function DashboardLayout({ children }: { children: React.ReactNode }) {
  // Gate the whole /dashboard segment: redirect to sign-in when signed out.
  const session = await requireDashboardSession();
  // The dashboard is for LevelUp clients: members of an organization (invited
  // people join automatically) or LevelUp staff. Everyone else finishes their
  // profile and asks for access first; a submitted (or rejected) request goes
  // straight to its status page, whatever the sign-in method.
  const access = await getAccessState(session);
  if (access !== 'member') {
    // A pre-registered owner e-mail may match this account: linked, then reload.
    if (await claimSiteOwnership(await createClient())) redirect('/dashboard/site');
    redirect(noAccessPath(access));
  }
  // Persisting the sidebar state in the cookie.
  const cookieStore = await cookies();
  const defaultOpen = cookieStore.get('sidebar_state')?.value === 'true';
  const t = await getTranslations('common');
  // LevelUp staff get their own menu entry (the pages check again, the database decides).
  const { data: staff } = await (await createClient()).rpc('billing_viewer_is_staff');
  const tn = await getTranslations('aiBrain');
  const adminNav: NavGroup | null =
    staff === true
      ? {
          label: 'levelup',
          items: [
            {
              title: tn('pageTitle'),
              rawTitle: true,
              url: '/dashboard/ai-brain',
              icon: 'brain',
              items: [],
              access: { whenLocked: true }
            }
          ]
        }
      : null;
  return (
    <SessionProvider session={session}>
      <RecordLastMethod />
      <RegisterServiceWorker />
      <NotificationsPrompt />
      <IdleTimeout />
      <KBar adminNav={adminNav}>
        <SidebarProvider defaultOpen={defaultOpen}>
          <a
            href='#main-content'
            className='bg-background ring-ring sr-only rounded-md px-3 py-2 text-sm font-medium shadow focus:not-sr-only focus:absolute focus:top-2 focus:start-2 focus:z-50 focus:ring-2'
          >
            {t('skipToContent')}
          </a>
          <AppSidebar adminNav={adminNav} />
          <SidebarInset id='main-content' tabIndex={-1} className='min-w-0 scroll-mt-16'>
            <Header />
            <SetupChecklist />
            <PlanIntentBanner />
            <InfobarProvider defaultOpen={false} className='min-w-0'>
              <AccessGate>{children}</AccessGate>
              <InfoSidebar side='right' />
            </InfobarProvider>
          </SidebarInset>
        </SidebarProvider>
      </KBar>
    </SessionProvider>
  );
}
