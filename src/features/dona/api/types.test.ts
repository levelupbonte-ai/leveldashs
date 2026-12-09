// Run with `bun test` (node:test API).
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { DONA_ICONS } from '../icons';
import { donaAccentHex, donaOnAccent } from './types';

describe('Dona look', () => {
  it('presets and custom colour', () => {
    assert.equal(donaAccentHex('blue', '#000000'), '#2563eb');
    assert.equal(donaAccentHex('custom', '#C8A15A'), '#c8a15a');
    assert.equal(donaAccentHex('custom', 'red'), '#7c3aed');
  });

  it('readable text on the bubble', () => {
    assert.equal(donaOnAccent('#7c3aed'), '#ffffff');
    assert.equal(donaOnAccent('#334155'), '#ffffff');
    assert.equal(donaOnAccent('#fde047'), '#111111');
    assert.equal(donaOnAccent('#ffffff'), '#111111');
  });

  it('21 icons, LevelUp first (same list as the database check)', () => {
    assert.equal(DONA_ICONS.length, 21);
    assert.equal(DONA_ICONS[0], 'dona');
  });
});
