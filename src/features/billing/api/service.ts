import type { SupabaseClient } from '@supabase/supabase-js';
import { AppError, isMfaError, type ErrorCode } from '@/lib/errors';
import { PlanLimitError, parsePlanLimit, planLimitFromDb } from '@/lib/plan-limit';
import type {
  AutopayAction,
  AutopayState,
  BillingSummary,
  BillingUsage,
  ChargeDocumentKind,
  RedeemResult,
  RentalStatus,
  UpgradeRequestResult
} from './types';

/**
 * Short codes raised by the billing functions (see the billing migrations) as
 * `errors.*` keys. Raw database messages never reach the screen.
 */
const BY_MESSAGE: Record<string, ErrorCode> = {
  plan_limit_reached: 'planLimitReached',
  price_not_set: 'priceNotSet',
  charge_closed: 'chargeClosed',
  charge_paid: 'chargePaid',
  charge_not_found: 'notFound',
  code_taken: 'codeTaken',
  invalid_code: 'invalidCode',
  plan_not_found: 'planNotFound',
  already_on_plan: 'alreadyOnPlan',
  request_closed: 'requestClosed',
  request_not_found: 'requestNotFound',
  default_plan_required: 'defaultPlanRequired',
  plan_in_use: 'planInUse',
  invalid_limits: 'invalidValues',
  invalid_amount: 'invalidValues',
  invalid_currency: 'invalidValues',
  invalid_value: 'invalidValues',
  invalid_values: 'invalidValues',
  invalid_dates: 'invalidValues',
  invalid_label: 'invalidValues',
  invalid_kind: 'invalidValues',
  invalid_key: 'invalidValues',
  invalid_name: 'invalidValues',
  invalid_status: 'invalidValues',
  invalid_features: 'invalidValues',
  invalid_date: 'invalidValues',
  invalid_method: 'invalidValues',
  invalid_email: 'invalidEmail',
  organization_not_found: 'notFound',
  discount_not_found: 'notFound'
};

type DbError = { message?: string; code?: string; details?: string | null } | null | undefined;

export function billingError(error: DbError, fallback: ErrorCode = 'generic'): AppError {
  const limit = planLimitFromDb(error);
  if (limit) return new PlanLimitError(limit, { cause: error });
  if (isMfaError(error)) return new AppError('mfaRequired', { cause: error });
  const byMessage = error?.message ? BY_MESSAGE[error.message] : undefined;
  if (byMessage) return new AppError(byMessage, { cause: error });
  if (error?.code === 'PT429') return new AppError('rateLimited', { cause: error });
  if (error?.code === 'PT403' || error?.code === '42501') {
    return new AppError('forbidden', { cause: error });
  }
  if (error?.code === '22023' || error?.code === '23514') {
    return new AppError('invalidValues', { cause: error });
  }
  return new AppError(fallback, { cause: error });
}

/** Plan, limits, usage and plan catalog; prices and charges for owners and admins. */
export async function getBillingSummary(
  db: SupabaseClient,
  organizationId: string
): Promise<BillingSummary> {
  const { data, error } = await db.rpc('billing_summary', {
    p_org: organizationId
  });
  if (error) throw billingError(error, 'loadFailed');
  return data as BillingSummary;
}

/** The site rental (any member), or null when the organization does not rent. */
export async function getRentalStatus(
  db: SupabaseClient,
  organizationId: string
): Promise<RentalStatus | null> {
  const { data, error } = await db.rpc('rental_status', { p_org: organizationId });
  if (error) throw billingError(error, 'loadFailed');
  return (data ?? null) as RentalStatus | null;
}

/** This period's consumption: storage, messages, assistant, team, websites. */
export async function getBillingUsage(
  db: SupabaseClient,
  organizationId: string
): Promise<BillingUsage> {
  const { data, error } = await db.rpc('billing_usage', {
    p_org: organizationId
  });
  if (error) throw billingError(error, 'loadFailed');
  return data as BillingUsage;
}

/** Owners and admins: a promo code from LevelUp (single use per organization, rate limited). */
export async function redeemDiscountCode(
  db: SupabaseClient,
  organizationId: string,
  code: string
): Promise<RedeemResult> {
  const { data, error } = await db.rpc('redeem_discount_code', {
    p_org: organizationId,
    p_code: code
  });
  if (error) throw billingError(error, 'saveFailed');
  return data as RedeemResult;
}

/**
 * Owners and admins: the charge for the first month of a priced plan (the same
 * one again while it waits for payment). Paying it moves the organization to the
 * plan (database trigger); the payment itself goes through startOnlinePayment.
 */
export async function createPlanCharge(
  db: SupabaseClient,
  organizationId: string,
  planKey: string
): Promise<{ charge_id: string; amount: number; currency: string; already: boolean }> {
  const { data, error } = await db.rpc('billing_plan_charge', {
    p_org: organizationId,
    p_plan_key: planKey
  });
  if (error) throw billingError(error, 'paymentUnavailable');
  return data as { charge_id: string; amount: number; currency: string; already: boolean };
}

/**
 * Owners and admins ask LevelUp for another plan. The route handler stores it
 * and e-mails the LevelUp team; nothing is paid here.
 */
export async function requestPlanUpgrade(
  organizationId: string,
  planKey: string,
  message?: string
): Promise<UpgradeRequestResult> {
  const res = await fetch('/api/billing/upgrade', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      organizationId,
      planKey,
      message: message || undefined
    })
  }).catch((cause) => {
    throw new AppError('network', { cause });
  });
  const json = (await res.json().catch(() => ({}))) as {
    status?: UpgradeRequestResult['status'];
    error?: string;
    limit?: unknown;
  };
  if (!res.ok || !json.status) {
    const limit = parsePlanLimit(json.limit);
    if (limit) throw new PlanLimitError(limit);
    throw new AppError(
      json.error && Object.values(BY_MESSAGE).includes(json.error as ErrorCode)
        ? (json.error as ErrorCode)
        : json.error === 'rateLimited' || json.error === 'forbidden'
          ? json.error
          : 'saveFailed'
    );
  }
  return { status: json.status };
}

/**
 * Download link of a charge's invoice or receipt (PDF generated by the server for
 * owners and admins of the organization, and LevelUp staff).
 */
export function chargeDocumentUrl(chargeId: string, kind: ChargeDocumentKind): string {
  return `/api/billing/charges/${encodeURIComponent(chargeId)}/${kind}`;
}

const CHECKOUT_ERRORS: Record<string, ErrorCode> = {
  charge_closed: 'chargeClosed',
  payment_in_progress: 'paymentInProgress',
  rate_limited: 'rateLimited',
  forbidden: 'forbidden'
};

/**
 * Owners and admins: opens a secure online payment page for a charge due. The
 * server takes the amount from the database; the browser only names the charge.
 * Returns the payment page URL.
 */
export async function startOnlinePayment(
  chargeId: string,
  method: 'card' | 'paypal' = 'card'
): Promise<string> {
  const res = await fetch(`/api/billing/charges/${encodeURIComponent(chargeId)}/checkout`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ method })
  }).catch((cause) => {
    throw new AppError('network', { cause });
  });
  const json = (await res.json().catch(() => ({}))) as {
    url?: unknown;
    error?: string;
    alternative?: unknown;
  };
  if (res.ok && typeof json.url === 'string' && json.url.startsWith('https://')) return json.url;
  // The other way to pay, when the server offers one (card down: PayPal, and back).
  const alternative =
    json.alternative === 'paypal' || json.alternative === 'card' ? json.alternative : null;
  throw new AppError(CHECKOUT_ERRORS[json.error ?? ''] ?? 'paymentUnavailable', {
    cause: { alternative }
  });
}

/** Owners and admins: the automatic monthly payment (card brand and last 4 digits only). */
export async function getAutopay(
  db: SupabaseClient,
  organizationId: string
): Promise<AutopayState> {
  const { data, error } = await db.rpc('billing_autopay', { p_org: organizationId });
  if (error) throw billingError(error, 'loadFailed');
  return data as AutopayState;
}

/**
 * Turns the automatic payment on (with the one-time token of Square's card
 * fields), changes the card, stops or resumes the renewal, switches plan, or
 * reads the subscription back from Square.
 */
export async function autopayAction(
  organizationId: string,
  action: AutopayAction,
  options: { planKey?: string; sourceId?: string; verificationToken?: string; locale?: string } = {}
): Promise<{ ok: true }> {
  const res = await fetch('/api/billing/autopay', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      organizationId,
      action,
      ...(options.planKey ? { planKey: options.planKey } : {}),
      ...(options.sourceId ? { sourceId: options.sourceId } : {}),
      ...(options.verificationToken ? { verificationToken: options.verificationToken } : {})
    })
  });
  if (!res.ok) {
    const code: ErrorCode =
      res.status === 429
        ? 'rateLimited'
        : res.status === 403
          ? 'forbidden'
          : res.status === 402
            ? 'cardDeclined'
            : 'paymentUnavailable';
    throw new AppError(code);
  }
  return { ok: true };
}
