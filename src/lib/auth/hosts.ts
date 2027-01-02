// auth.levelup-ecosystem.com: the single LevelUp sign-in address. It is served by
// this app (same pages as /auth/*, same shared session cookie on
// .levelup-ecosystem.com); everything that is not part of signing in lives on
// the dashboard host, so any other path there is sent to the dashboard.
export const AUTH_HOST = 'auth.levelup-ecosystem.com';
export const DASHBOARD_ORIGIN = 'https://dashboard.levelup-ecosystem.com';

/** Sign-in pages reachable at the root of the auth host (auth.…/sign-in → /auth/sign-in). */
export const AUTH_ROOT_PAGES =
  /^\/(sign-in|sign-up|forgot-password|reset-password|mfa|verified|callback|onboarding|activate|accept-invite|pending|connect|site-request)(\/|$)/;

export const isAuthHost = (hostname: string | null | undefined) =>
  (hostname ?? '').split(':')[0].toLowerCase() === AUTH_HOST;

/**
 * Where a same-app path really lives: on the auth host, anything outside the
 * sign-in pages (the dashboard, mostly) is on the dashboard host.
 */
export function appDestination(target: string, hostname?: string): string {
  const host = hostname ?? (typeof window === 'undefined' ? '' : window.location.hostname);
  if (!isAuthHost(host) || !target.startsWith('/') || target.startsWith('//')) return target;
  const path = target.split(/[?#]/)[0];
  if (path.startsWith('/auth') || AUTH_ROOT_PAGES.test(path)) return target;
  return `${DASHBOARD_ORIGIN}${target}`;
}

/** Client navigation after a sign-in step: full page load when it leaves this host. */
export function goTo(router: { replace: (href: string) => void }, target: string) {
  const dest = appDestination(target);
  if (dest.startsWith('https://')) window.location.assign(dest);
  else router.replace(dest);
}
