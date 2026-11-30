import type { SupabaseClient } from '@supabase/supabase-js';
import { toAppError } from '@/lib/supabase/rpc-error';
import type { BrainInput, BrainInstruction } from './types';

// LevelUp staff only: RLS on ai_brain allows platform admins on a two-step
// verified session (aal2); everyone else reads and writes nothing.

const COLUMNS = 'id, title, body, scope, priority, enabled, updated_at';

export async function listBrain(db: SupabaseClient): Promise<BrainInstruction[]> {
  const { data, error } = await db
    .from('ai_brain')
    .select(COLUMNS)
    .order('enabled', { ascending: false })
    .order('priority', { ascending: false })
    .order('updated_at', { ascending: false })
    .limit(200);
  if (error) throw toAppError(error);
  return (data ?? []) as BrainInstruction[];
}

export async function saveBrain(db: SupabaseClient, id: string | null, input: BrainInput) {
  const { error } = id
    ? await db.from('ai_brain').update(input).eq('id', id)
    : await db.from('ai_brain').insert(input);
  if (error) throw toAppError(error);
}

export async function setBrainEnabled(db: SupabaseClient, id: string, enabled: boolean) {
  const { error } = await db.from('ai_brain').update({ enabled }).eq('id', id);
  if (error) throw toAppError(error);
}

export async function deleteBrain(db: SupabaseClient, id: string) {
  const { error } = await db.from('ai_brain').delete().eq('id', id);
  if (error) throw toAppError(error);
}
