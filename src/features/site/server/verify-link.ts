import 'server-only';
import { lookup, Resolver } from 'node:dns/promises';
import { BOT_USER_AGENT, isPublicHost } from '@/features/monitor/server/check';
import {
  dnsRecordName,
  hasDnsProof,
  hasSiteTag,
  isPrivateAddress,
  isSameSite
} from '../lib/link-proof';

/**
 * LevelUp's server looks for the proof itself, at the address the owner gave:
 * the LevelUp line on the home page, or the DNS record. The browser's word is
 * never taken for it.
 */

export type LinkProof =
  | { proof: 'tag' | 'dns' }
  /** missing: the page answered without the line; moved: it sends visitors to another address. */
  | { proof: null; reason: 'missing' | 'moved' | 'unreachable' };

const TIMEOUT_MS = 10_000;
const MAX_REDIRECTS = 4;
const MAX_BYTES = 3 * 1024 * 1024;

async function isPublicAddress(host: string): Promise<boolean> {
  const found = await lookup(host, { all: true });
  return found.length > 0 && found.every((a) => !isPrivateAddress(a.address));
}

/** The first 3 MB of the page: the line sits in its head or before </body>. */
async function readPage(response: Response): Promise<string> {
  const reader = response.body?.getReader();
  if (!reader) return '';
  const decoder = new TextDecoder();
  let html = '';
  let size = 0;
  while (size < MAX_BYTES) {
    const { done, value } = await reader.read();
    if (done) return html;
    size += value.byteLength;
    html += decoder.decode(value, { stream: true });
  }
  await reader.cancel().catch(() => undefined);
  return html;
}

async function checkPage(
  host: string,
  domain: string,
  siteId: string
): Promise<'found' | 'missing' | 'moved' | 'unreachable'> {
  let url = new URL(`https://${host}/`);
  const signal = AbortSignal.timeout(TIMEOUT_MS);
  try {
    for (let hop = 0; hop <= MAX_REDIRECTS; hop++) {
      if (!(await isPublicAddress(url.hostname))) return 'unreachable';
      const response = await fetch(url, {
        redirect: 'manual',
        cache: 'no-store',
        headers: { 'User-Agent': BOT_USER_AGENT, Accept: 'text/html,*/*;q=0.8' },
        signal
      });
      const location = response.headers.get('location');
      if (response.status >= 300 && response.status < 400 && location) {
        await response.body?.cancel().catch(() => undefined);
        const next = new URL(location, url);
        if (!isSameSite(next.hostname, domain)) return 'moved';
        if (next.protocol !== 'https:' || next.port) return 'unreachable';
        url = next;
        continue;
      }
      if (!response.ok) {
        await response.body?.cancel().catch(() => undefined);
        return 'unreachable';
      }
      return hasSiteTag(await readPage(response), siteId) ? 'found' : 'missing';
    }
  } catch {
    // DNS, certificate, time-out: the address does not answer.
  }
  return 'unreachable';
}

async function checkDns(domain: string, siteId: string): Promise<boolean> {
  const resolver = new Resolver({ timeout: 4_000, tries: 1 });
  try {
    return hasDnsProof(await resolver.resolveTxt(dnsRecordName(domain)), siteId);
  } catch {
    return false;
  }
}

export async function findLinkProof(siteId: string, domain: string): Promise<LinkProof> {
  if (!isPublicHost(domain)) return { proof: null, reason: 'unreachable' };
  const [dns, bare, www] = await Promise.all([
    checkDns(domain, siteId),
    checkPage(domain, domain, siteId),
    checkPage(`www.${domain}`, domain, siteId)
  ]);
  if (bare === 'found' || www === 'found') return { proof: 'tag' };
  if (dns) return { proof: 'dns' };
  const pages = [bare, www];
  if (pages.includes('missing')) return { proof: null, reason: 'missing' };
  if (pages.includes('moved')) return { proof: null, reason: 'moved' };
  return { proof: null, reason: 'unreachable' };
}
