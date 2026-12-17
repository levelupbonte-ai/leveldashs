export type SiteRequestSize = 'showcase' | 'business' | 'custom';
export type SiteRequestMode = 'rent' | 'buy';
export type SiteRequestStatus = 'pending' | 'accepted' | 'declined';

export interface SiteRequestRow {
  id: string;
  site_slug: string;
  site_name: string;
  size: SiteRequestSize;
  mode: SiteRequestMode;
  status: SiteRequestStatus;
  reply: string | null;
  created_at: string;
}

const SIZES = new Set<string>(['showcase', 'business', 'custom']);
const SLUG = /^[a-z0-9][a-z0-9-]{0,59}$/;

/** Query string from levelup-ecosystem.com, checked (the database checks again). */
const one = (v: string | string[] | undefined) => (Array.isArray(v) ? v[0] : v) ?? '';

export function parseSiteRequestQuery(q: Record<string, string | string[] | undefined>) {
  const site = one(q.site).trim().toLowerCase();
  const name = one(q.name).trim().replace(/\s+/g, ' ').slice(0, 120);
  const size = one(q.size);
  const mode = one(q.mode);
  if (!SLUG.test(site) || !name) return null;
  return {
    site,
    siteName: name,
    size: (SIZES.has(size) ? size : 'showcase') as SiteRequestSize,
    mode: (mode === 'buy' ? 'buy' : 'rent') as SiteRequestMode
  };
}
