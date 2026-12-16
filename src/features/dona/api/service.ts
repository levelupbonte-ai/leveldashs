import type { SupabaseClient } from '@supabase/supabase-js';
import { AppError } from '@/lib/errors';
import { rpc } from '@/lib/supabase/rpc-error';
import type { DonaLevel, DonaSettings, DonaState } from './types';

export async function getDonaState(db: SupabaseClient, websiteId: string): Promise<DonaState> {
  return rpc<DonaState>(db.rpc('dona_get_settings', { p_website_id: websiteId }));
}

export async function saveDonaSettings(
  db: SupabaseClient,
  websiteId: string,
  s: DonaSettings
): Promise<DonaState> {
  const { data, error } = await db.rpc('dona_save_settings', {
    p_website_id: websiteId,
    p_enabled: s.enabled,
    p_name: s.name,
    p_accent: s.accent,
    p_position: s.position,
    p_welcome_en: s.welcome_en,
    p_welcome_fr: s.welcome_fr,
    p_notes: s.notes,
    p_icon: s.icon,
    p_logo_url: s.logo_url,
    p_accent_hex: s.accent === 'custom' ? s.accent_hex : null,
    p_web_search: s.web_search,
    p_files: s.files,
    p_booking: s.booking
  });
  // Turning Dona on without a monthly amount (Free plan).
  if (error?.code === 'PT402') throw new AppError('planLimitReached', { cause: error });
  return rpc<DonaState>(Promise.resolve({ data, error }));
}

/** Change Dona's brain level (editor and up; PT402 above the plan). */
export async function setDonaLevel(
  db: SupabaseClient,
  websiteId: string,
  level: DonaLevel
): Promise<DonaState> {
  const { data, error } = await db.rpc('dona_set_level', {
    p_website_id: websiteId,
    p_level: level
  });
  if (error?.code === 'PT402') throw new AppError('planLimitReached', { cause: error });
  return rpc<DonaState>(Promise.resolve({ data, error }));
}
