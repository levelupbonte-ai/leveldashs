import 'server-only';
import { createAnonClient } from '@/lib/supabase/anon';
import { checkSite, type CheckResult } from './check';

/**
 * One round of the LevelUp Bot: the database lists the sites to check (at most
 * one round every 8 minutes, whoever calls), the bot visits them a few at a
 * time and the database saves the results, opens or closes incidents and
 * records the HQ alerts.
 */

export type MonitorResult =
  | { error: 'failed' }
  | { skipped: true }
  | { ok: true; checked: number; down: number };

const PARALLEL = 8;

export async function runSiteMonitor(key: string): Promise<MonitorResult> {
  const db = createAnonClient();
  const { data, error } = await db.rpc('site_monitor_begin', { p_key: key });
  if (error) {
    console.error('monitor: begin failed', error.code ?? '');
    return { error: 'failed' };
  }
  const begin = data as { run: boolean; sites?: { id: string; domain: string }[] };
  if (!begin.run) return { skipped: true };

  const sites = begin.sites ?? [];
  const results: CheckResult[] = [];
  for (let i = 0; i < sites.length; i += PARALLEL) {
    const batch = sites.slice(i, i + PARALLEL);
    results.push(...(await Promise.all(batch.map((s) => checkSite(s.id, s.domain)))));
  }

  const saved = await db.rpc('site_monitor_save', { p_key: key, p_results: results });
  if (saved.error) {
    console.error('monitor: save failed', saved.error.code ?? '');
    return { error: 'failed' };
  }
  return {
    ok: true,
    checked: results.length,
    down: results.filter((r) => r.state === 'down').length
  };
}
