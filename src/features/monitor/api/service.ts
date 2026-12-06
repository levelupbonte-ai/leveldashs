import type { SupabaseClient } from '@supabase/supabase-js';
import { rpc } from '@/lib/supabase/rpc-error';
import type { SiteHealth } from './types';

export function getSiteHealth(db: SupabaseClient, websiteId: string) {
  return rpc<SiteHealth>(db.rpc('site_monitor_status', { p_website_id: websiteId }));
}
