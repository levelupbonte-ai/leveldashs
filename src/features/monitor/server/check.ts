import 'server-only';
import { connect } from 'node:tls';

/**
 * One visit of the LevelUp Bot to a site's home page: is it up, how fast does
 * it answer, when does its certificate expire. The bot never reads the page
 * content and never sends anything but a plain GET with its own User-Agent.
 */

export const BOT_USER_AGENT =
  'Mozilla/5.0 (compatible; LevelUpBot/1.0; +https://levelup-ecosystem.com/bot)';

export type CheckState = 'up' | 'slow' | 'down' | 'blocked';

export interface CheckResult {
  website_id: string;
  state: CheckState;
  http_status: number | null;
  response_ms: number | null;
  ssl_days_left: number | null;
  error: string | null;
}

const HOST = /^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$/i;
const TIMEOUT_MS = 15_000;
const SLOW_MS = 8_000;
const MAX_REDIRECTS = 5;

/** Public host names only: no IP address, no port, no localhost. */
export function isPublicHost(host: string): boolean {
  return HOST.test(host) && !/\.(local|internal|localhost)$/i.test(host);
}

function errorCode(error: unknown): string {
  const e = error as { name?: string; code?: string; cause?: { code?: string; name?: string } };
  if (e?.name === 'TimeoutError' || e?.name === 'AbortError') return 'timeout';
  const code = e?.cause?.code ?? e?.code ?? '';
  if (code === 'ENOTFOUND' || code === 'EAI_AGAIN') return 'dns';
  if (code === 'ECONNREFUSED') return 'refused';
  if (code === 'ECONNRESET') return 'reset';
  if (/CERT|SSL|TLS/i.test(code)) return 'tls';
  if (code === 'UND_ERR_CONNECT_TIMEOUT' || code === 'UND_ERR_HEADERS_TIMEOUT') return 'timeout';
  return 'connection';
}

/** Days until the site's certificate expires (null when it cannot be read). */
function certificateDaysLeft(host: string): Promise<number | null> {
  return new Promise((resolve) => {
    let done = false;
    const finish = (value: number | null) => {
      if (done) return;
      done = true;
      socket.destroy();
      resolve(value);
    };
    // rejectUnauthorized off: read the expiry date even of a broken certificate
    // (the page visit itself still fails on it and reports "tls").
    const socket = connect({ host, port: 443, servername: host, rejectUnauthorized: false }, () => {
      const validTo = socket.getPeerCertificate()?.valid_to;
      const time = validTo ? Date.parse(validTo) : NaN;
      finish(Number.isFinite(time) ? Math.floor((time - Date.now()) / 86_400_000) : null);
    });
    socket.setTimeout(8_000, () => finish(null));
    socket.on('error', () => finish(null));
  });
}

async function visit(host: string) {
  let url = `https://${host}/`;
  const started = performance.now();
  for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
    const response = await fetch(url, {
      method: 'GET',
      redirect: 'manual',
      cache: 'no-store',
      headers: { 'User-Agent': BOT_USER_AGENT, Accept: 'text/html,*/*;q=0.8' },
      signal: AbortSignal.timeout(TIMEOUT_MS)
    });
    await response.body?.cancel().catch(() => undefined);
    const location = response.headers.get('location');
    if (response.status >= 300 && response.status < 400 && location) {
      const next = new URL(location, url);
      // Only follow to public https addresses (never to an internal host).
      if (next.protocol !== 'https:' || !isPublicHost(next.hostname) || next.port) {
        return { response, ms: Math.round(performance.now() - started) };
      }
      url = next.toString();
      continue;
    }
    return { response, ms: Math.round(performance.now() - started) };
  }
  return { response: null, ms: Math.round(performance.now() - started) };
}

export async function checkSite(websiteId: string, host: string): Promise<CheckResult> {
  const base = { website_id: websiteId, http_status: null, response_ms: null, ssl_days_left: null };
  if (!isPublicHost(host)) return { ...base, state: 'down', error: 'invalid_host' };

  const [page, ssl] = await Promise.all([
    visit(host).catch((error: unknown) => ({ error: errorCode(error) })),
    certificateDaysLeft(host)
  ]);
  if ('error' in page) return { ...base, ssl_days_left: ssl, state: 'down', error: page.error };
  if (!page.response) {
    return { ...base, ssl_days_left: ssl, response_ms: page.ms, state: 'down', error: 'redirects' };
  }

  const status = page.response.status;
  const result = { ...base, http_status: status, response_ms: page.ms, ssl_days_left: ssl };
  // A bot protection (Vercel, Cloudflare, …) refused the LevelUp Bot: the site
  // is probably fine for people, so this is not counted as down.
  if (status === 403 || status === 429)
    return { ...result, state: 'blocked', error: `http_${status}` };
  if (status >= 500 || status === 404 || status === 410 || status === 400) {
    return { ...result, state: 'down', error: `http_${status}` };
  }
  return { ...result, state: page.ms > SLOW_MS ? 'slow' : 'up', error: null };
}
