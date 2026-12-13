import type { ErrorCode } from '@/lib/errors';
import { toAppError } from '@/lib/supabase/rpc-error';

/** Refusals of the "connect / change / verify my site" database functions. */
const KNOWN: Record<string, ErrorCode> = {
  invalid_name: 'invalidValues',
  invalid_domain: 'invalidDomain',
  domain_not_yours: 'domainNotYours',
  domain_taken: 'domainTaken',
  email_unconfirmed: 'emailUnconfirmed',
  too_many_sites: 'rateLimited',
  too_many_changes: 'rateLimited',
  too_many_checks: 'rateLimited',
  link_managed: 'linkManaged',
  not_authenticated: 'sessionExpired'
};

export function linkErrorCode(error: { message: string; code?: string }): ErrorCode {
  return KNOWN[error.message] ?? toAppError(error).code;
}
