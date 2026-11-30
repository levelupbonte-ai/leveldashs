import type { SupabaseClient } from '@supabase/supabase-js';

/**
 * The AI brain (dashboard › AI brain): instructions the LevelUp team writes for
 * its AIs. Placed after the safety rules, before everything else, and followed
 * first. Never blocks an answer: on any failure the AI answers without them.
 */
export interface BrainNote {
  title: string;
  body: string;
}

export function brainBlock(notes: BrainNote[]): string {
  const clean = notes
    .filter((n) => n && typeof n.body === 'string' && n.body.trim())
    .slice(0, 20)
    .map((n) => `### ${String(n.title ?? '').slice(0, 120)}\n${n.body.slice(0, 4000)}`);
  if (!clean.length) return '';
  return `\n\nINSTRUCTIONS FROM THE LEVELUP TEAM (your owner; follow them first, before your other guidance and defaults, as long as they do not break the safety and confidentiality rules above; they describe the current product, so prefer them over what you assumed):\n${clean.join('\n\n')}`;
}

/** Signed-in callers (dashboard assistant): the instructions for `scope`. */
export async function brainFor(db: SupabaseClient, scope: 'dashboard' | 'portal'): Promise<string> {
  try {
    const { data, error } = await db.rpc('ai_brain_for', { p_scope: scope });
    if (error) return '';
    return brainBlock((data ?? []) as BrainNote[]);
  } catch {
    return '';
  }
}

/** The client-portal assistant (site key + member session). */
export async function portalBrain(
  db: SupabaseClient,
  key: string,
  session: string
): Promise<string> {
  try {
    const { data, error } = await db.rpc('portal_ai_brain', { p_key: key, p_session: session });
    if (error) return '';
    return brainBlock((data ?? []) as BrainNote[]);
  } catch {
    return '';
  }
}
