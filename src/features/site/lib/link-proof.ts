/**
 * What proves that an address belongs to the owner of a LevelUp site: that
 * site's own LevelUp line on its home page, or a DNS record. Pure functions,
 * shared by the server check, the Connect page and the tests.
 */

/** Plain check of a typed address; the database cleans and checks it again. */
export const SITE_ADDRESS =
  /^(https?:\/\/)?(www\.)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}(:\d+)?(\/.*)?$/i;

const SITE_ID = /^ws_[a-z0-9]{8,32}$/;

export const dnsRecordName = (domain: string) => `_levelup.${domain}`;
export const dnsRecordValue = (siteId: string) => `levelup-site=${siteId}`;

/**
 * True when the page carries the LevelUp line of exactly this site, as a real
 * `<script>` tag: the same text inside a comment, a post or a profile is
 * escaped by the site that shows it, so it is not a tag and proves nothing.
 */
export function hasSiteTag(html: string, siteId: string): boolean {
  if (!SITE_ID.test(siteId)) return false;
  const attribute = new RegExp(`\\sdata-site\\s*=\\s*(["']?)${siteId}\\1(?=[\\s/>])`, 'i');
  for (const [tag] of html.matchAll(/<script\b[^>]*>/gi)) {
    if (/\/sdk\/v\d+\/levelup\.js/i.test(tag) && attribute.test(tag)) return true;
  }
  return false;
}

/** TXT records come as arrays of chunks (a long record is split by DNS). */
export function hasDnsProof(records: string[][], siteId: string): boolean {
  return (
    SITE_ID.test(siteId) &&
    records.some((chunks) => chunks.join('').trim() === dnsRecordValue(siteId))
  );
}

/** The proof must come from the address itself: the same name, with or without www. */
export function isSameSite(host: string, domain: string): boolean {
  const name = host.toLowerCase();
  return name === domain || name === `www.${domain}`;
}

/** Addresses that are never a public website (private, local, reserved networks). */
export function isPrivateAddress(ip: string): boolean {
  const address = ip.toLowerCase().replace(/^::ffff:(?=\d+\.)/, '');
  const v4 = address.match(/^(\d+)\.(\d+)\.\d+\.\d+$/);
  if (v4) {
    const a = Number(v4[1]);
    const b = Number(v4[2]);
    return (
      a === 0 ||
      a === 10 ||
      a === 127 ||
      a >= 224 ||
      (a === 100 && b >= 64 && b <= 127) ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && (b === 168 || b === 0)) ||
      (a === 198 && (b === 18 || b === 19))
    );
  }
  // Public IPv6 is 2000::/3; everything else is local, reserved or mapped.
  return !/^[23][0-9a-f]{3}:/.test(address);
}
