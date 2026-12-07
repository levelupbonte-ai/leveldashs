/**
 * The plan a visitor picked on levelup-ecosystem.com/pricing ("Start with
 * Pro"). /start keeps it in a cookie through sign-up and the site connection;
 * the dashboard then offers to activate it (Billing opens its payment). It is
 * only a wish: nothing is charged or changed without the owner paying.
 */
export const PLAN_INTENT_COOKIE = 'lu_plan';

export const PAID_PLAN_KEYS = ['starter', 'pro', 'business'] as const;
export type PaidPlanKey = (typeof PAID_PLAN_KEYS)[number];

/** Display names of the paid plans (public.plans keys). */
export const PAID_PLAN_NAMES: Record<PaidPlanKey, string> = {
  starter: 'Essential',
  pro: 'Pro',
  business: 'Premium'
};

export function paidPlanKey(value: string | null | undefined): PaidPlanKey | null {
  return PAID_PLAN_KEYS.includes(value as PaidPlanKey) ? (value as PaidPlanKey) : null;
}

/** Browser only: the plan picked, if any. */
export function readPlanIntent(): PaidPlanKey | null {
  try {
    const raw = document.cookie
      .split('; ')
      .find((c) => c.startsWith(`${PLAN_INTENT_COOKIE}=`))
      ?.slice(PLAN_INTENT_COOKIE.length + 1);
    return paidPlanKey(raw);
  } catch {
    return null;
  }
}

/** Browser only: forget the plan (activated, or "Later"). */
export function clearPlanIntent() {
  try {
    document.cookie = `${PLAN_INTENT_COOKIE}=; Max-Age=0; Path=/; SameSite=Lax; Secure`;
  } catch {
    // Cookies blocked: the banner simply keeps showing until the plan is active.
  }
}
