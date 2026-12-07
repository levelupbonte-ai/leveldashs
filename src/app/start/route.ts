import { NextResponse, type NextRequest } from 'next/server';
import { hasDashboardAccess } from '@/lib/auth/access';
import { getDashboardSession } from '@/lib/auth/session';
import { PLAN_INTENT_COOKIE, paidPlanKey } from '@/lib/plan-intent';

// "Start with this plan" on levelup-ecosystem.com/pricing, for every plan:
// create the account (or sign in), connect the site, then pay the plan picked
// from Billing. A paid plan is remembered for a week; Free needs nothing more.
export async function GET(request: NextRequest) {
  const plan = paidPlanKey(request.nextUrl.searchParams.get('plan'));
  const session = await getDashboardSession();
  const target = !session
    ? '/auth/sign-up'
    : !hasDashboardAccess(session)
      ? '/auth/onboarding'
      : plan
        ? `/dashboard/billing?plan=${plan}`
        : '/dashboard/site';
  const response = NextResponse.redirect(new URL(target, request.url));
  if (plan) {
    response.cookies.set(PLAN_INTENT_COOKIE, plan, {
      maxAge: 7 * 24 * 60 * 60,
      path: '/',
      sameSite: 'lax',
      secure: true,
      // Read by the dashboard banner in the browser; it is only a wish, not a right.
      httpOnly: false
    });
  }
  return response;
}
