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

export type BrainInput = Pick<
  BrainInstruction,
  'title' | 'body' | 'scope' | 'priority' | 'enabled'
>;
