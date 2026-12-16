// Run with `bun test` (node:test API).
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { DONA_ICONS } from '../icons';
import {
  donaAccentHex,
  donaLevelRank,
  donaLevelStatus,
  donaOnAccent,
  donaUpgradePlan
} from './types';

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

describe('Dona brain level', () => {
  it('ranks like the database', () => {
    assert.equal(donaLevelRank('fast'), 1);
    assert.equal(donaLevelRank('balanced'), 2);
    assert.equal(donaLevelRank('expert'), 3);
  });
  it('names the plan that opens a level (Pro for Dona while the site is rented)', () => {
    assert.equal(donaUpgradePlan('fast'), 'starter');
    assert.equal(donaUpgradePlan('fast', true), 'pro');
    assert.equal(donaUpgradePlan('balanced', true), 'pro');
    assert.equal(donaUpgradePlan('expert', true), 'business');
  });
  it('locks what the plan does not include', () => {
    // Essential (max 1)
    assert.equal(donaLevelStatus('fast', 'fast', 1), 'current');
    assert.equal(donaLevelStatus('balanced', 'fast', 1), 'locked');
    // Pro on balanced (max 2)
    assert.equal(donaLevelStatus('fast', 'balanced', 2), 'available');
    assert.equal(donaLevelStatus('balanced', 'balanced', 2), 'current');
    assert.equal(donaLevelStatus('expert', 'balanced', 2), 'locked');
    // Free, or an old server without the field: everything locked, nothing current.
    assert.equal(donaLevelStatus('fast', undefined, 0), 'locked');
    assert.equal(donaLevelStatus('fast', undefined, undefined), 'locked');
    // No level saved yet: fast.
    assert.equal(donaLevelStatus('fast', undefined, 3), 'current');
  });
});
