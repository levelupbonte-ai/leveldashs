export const DONA_ACCENTS = ['violet', 'blue', 'green', 'rose', 'amber', 'slate'] as const;
export type DonaAccent = (typeof DONA_ACCENTS)[number];

export const DONA_POSITIONS = ['right', 'left'] as const;
export type DonaPosition = (typeof DONA_POSITIONS)[number];

/** One website's visitor Dona (public.dona_settings). */
export interface DonaSettings {
  enabled: boolean;
  name: string;
  accent: DonaAccent;
  position: DonaPosition;
  welcome_en: string | null;
  welcome_fr: string | null;
  notes: string | null;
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
}

export const DONA_DEFAULTS: DonaSettings = {
  enabled: false,
  name: 'Dona',
  accent: 'violet',
  position: 'right',
  welcome_en: null,
  welcome_fr: null,
  notes: null
};
