export const BRAIN_SCOPES = ['all', 'studio', 'dashboard', 'portal'] as const;
export type BrainScope = (typeof BRAIN_SCOPES)[number];

/** Priority levels offered in the form (stored 0 to 100). */
export const BRAIN_PRIORITIES = [0, 50, 100] as const;

/** An instruction the LevelUp team gives its AIs (ai_brain). */
export interface BrainInstruction {
  id: string;
  title: string;
  body: string;
  scope: BrainScope;
  priority: number;
  enabled: boolean;
  updated_at: string;
}

/** The AIs whose temperature the LevelUp team sets (ai_settings). */
export const AI_TEMPERATURE_KEYS = [
  'studio_chat',
  'studio_build',
  'dona_site',
  'dona_visitor'
] as const;
export type AiTemperatureKey = (typeof AI_TEMPERATURE_KEYS)[number];
export const AI_TEMPERATURE_MAX = 1.2;

export interface AiTemperature {
  key: AiTemperatureKey;
  temperature: number;
}

export type BrainInput = Pick<
  BrainInstruction,
  'title' | 'body' | 'scope' | 'priority' | 'enabled'
>;
