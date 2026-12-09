import { describe, expect, test } from 'bun:test';
import { DONA_ICONS } from '../icons';
import { donaAccentHex, donaOnAccent } from './types';

describe('Dona look', () => {
  test('presets and custom colour', () => {
    expect(donaAccentHex('blue', '#000000')).toBe('#2563eb');
    expect(donaAccentHex('custom', '#C8A15A')).toBe('#c8a15a');
    expect(donaAccentHex('custom', 'red')).toBe('#7c3aed');
  });

  test('readable text on the bubble', () => {
    expect(donaOnAccent('#7c3aed')).toBe('#ffffff');
    expect(donaOnAccent('#334155')).toBe('#ffffff');
    expect(donaOnAccent('#fde047')).toBe('#111111');
    expect(donaOnAccent('#ffffff')).toBe('#111111');
  });

  test('21 icons, LevelUp first (same list as the database check)', () => {
    expect(DONA_ICONS).toHaveLength(21);
    expect(DONA_ICONS[0]).toBe('dona');
  });
});
