import type { DonaIcon } from '../icons';

/** Preset colours; 'custom' uses accent_hex. */
export const DONA_ACCENTS = ['violet', 'blue', 'green', 'rose', 'amber', 'slate'] as const;
export type DonaAccent = (typeof DONA_ACCENTS)[number] | 'custom';

/** The preset values (same as the widget, public/sdk/v1/dona.js). */
export const DONA_ACCENT_HEX: Record<(typeof DONA_ACCENTS)[number], string> = {
  violet: '#7c3aed',
  blue: '#2563eb',
  green: '#059669',
  rose: '#e11d48',
  amber: '#d97706',
  slate: '#334155'
};

export const DONA_POSITIONS = ['right', 'left'] as const;
export type DonaPosition = (typeof DONA_POSITIONS)[number];

/** One website's visitor Dona (public.dona_settings). */
export interface DonaSettings {
  enabled: boolean;
  name: string;
  accent: DonaAccent;
  /** #rrggbb when accent is 'custom'. */
  accent_hex: string | null;
  icon: DonaIcon;
  /** The client's logo (brand bucket, orgs/<org id>/…webp): replaces the icon. */
  logo_url: string | null;
  position: DonaPosition;
  welcome_en: string | null;
  welcome_fr: string | null;
  notes: string | null;
  /** Owner's switch: Dona may search the web when the plan allows it. */
  web_search: boolean;
  /** Owner's switch: visitors may attach images (and PDFs on Premium). */
  files: boolean;
  booking: boolean;
}

/** dona_get_settings: settings (null before the first save) and this month's amount. */
export interface DonaState {
  settings: DonaSettings | null;
  /** Conversations Dona may start this month (plan or LevelUp allowance). */
  limit: number;
  used: number;
  /** LevelUp paused every visitor Dona. */
  paused: boolean;
  /** Dona shows on the website right now. */
  live: boolean;
  /** Answers with a web search this month (plan: 0 below Pro). */
  web_limit: number;
  web_used: number;
  /** Files Dona may read this month (plan: 0 below Pro), and PDFs too (Premium). */
  files_limit: number;
  files_used: number;
  files_pdf: boolean;
  booking_plan: boolean;
  booking_feature: boolean;
  /** The level Dona uses now: the chosen one, lowered to the plan. */
  level?: DonaLevel;
  /** Highest level the plan allows: 0 none, 1 fast, 2 balanced, 3 expert. */
  level_max?: number;
}

// ------------------------------------------------------------ brain level

/** Dona's brain level (dona_settings.ai_level). The plan caps it; the database checks. */
export const DONA_LEVELS = ['fast', 'balanced', 'expert'] as const;
export type DonaLevel = (typeof DONA_LEVELS)[number];

/** 1 fast, 2 balanced, 3 expert (same as private.dona_level_rank). */
export function donaLevelRank(level: DonaLevel): number {
  return DONA_LEVELS.indexOf(level) + 1;
}

/** The smallest plan that opens a level. */
export const DONA_LEVEL_PLAN: Record<DonaLevel, 'starter' | 'pro' | 'business'> = {
  fast: 'starter',
  balanced: 'pro',
  expert: 'business'
};

/**
 * The plan that opens a level. While the site is rented, Essential does not
 * include the visitor Dona: the first level comes with Pro.
 */
export function donaUpgradePlan(level: DonaLevel, renting = false): 'starter' | 'pro' | 'business' {
  return renting && DONA_LEVEL_PLAN[level] === 'starter' ? 'pro' : DONA_LEVEL_PLAN[level];
}

/** How a level card shows: the one in use, one the plan allows, or one behind a bigger plan. */
export function donaLevelStatus(
  level: DonaLevel,
  current: DonaLevel | undefined,
  max: number | undefined
): 'current' | 'available' | 'locked' {
  if (donaLevelRank(level) > (max ?? 0)) return 'locked';
  return level === (current ?? 'fast') ? 'current' : 'available';
}

export const DONA_DEFAULTS: DonaSettings = {
  enabled: false,
  name: 'Dona',
  accent: 'violet',
  accent_hex: null,
  icon: 'dona',
  logo_url: null,
  position: 'right',
  welcome_en: null,
  welcome_fr: null,
  notes: null,
  web_search: true,
  files: true,
  booking: true
};

/** The bubble's colour. */
export function donaAccentHex(accent: DonaAccent, hex: string | null): string {
  if (accent === 'custom')
    return hex && /^#[0-9a-f]{6}$/i.test(hex) ? hex.toLowerCase() : DONA_ACCENT_HEX.violet;
  return DONA_ACCENT_HEX[accent] ?? DONA_ACCENT_HEX.violet;
}

function lin(c: number): number {
  const v = c / 255;
  return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
}

/** Text and icon colour readable on the bubble (same rule as the widget). */
export function donaOnAccent(hex: string): '#ffffff' | '#111111' {
  const n = Number.parseInt(hex.slice(1), 16);
  const l = 0.2126 * lin((n >> 16) & 255) + 0.7152 * lin((n >> 8) & 255) + 0.0722 * lin(n & 255);
  // Contrast with white vs. with near-black: pick the larger.
  return 1.05 / (l + 0.05) >= (l + 0.05) / 0.0556 ? '#ffffff' : '#111111';
}
