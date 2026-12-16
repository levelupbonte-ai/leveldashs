// Run with `bun test` (node:test API). Which currency the Today panel headlines.
import { describe, it as test } from 'node:test';
import assert from 'node:assert/strict';
import { mainCurrency, siteClock } from './today';

describe('mainCurrency', () => {
  test('picks the currency with the most paid today', () => {
    assert.equal(
      mainCurrency(
        [
          { currency: 'usd', amount: 1000, count: 1 },
          { currency: 'cad', amount: 5000, count: 2 }
        ],
        []
      ),
      'cad'
    );
  });
  test('falls back to last week when nothing was paid today', () => {
    assert.equal(mainCurrency([], [{ currency: 'eur', amount: 900, count: 1 }]), 'eur');
  });
  test('none when no payment at all', () => {
    assert.equal(mainCurrency([], []), null);
  });
});

describe('siteClock', () => {
  const at = Date.UTC(2026, 11, 16, 17, 5); // 17:05 UTC, winter
  test('reads the time in the site time zone', () => {
    assert.equal(siteClock(at, 'America/Toronto'), '12:05');
    assert.equal(siteClock(at, 'America/Los_Angeles'), '09:05');
  });
  test('midnight is 00, not 24', () => {
    assert.equal(siteClock(Date.UTC(2026, 11, 16, 5, 0), 'America/Toronto'), '00:00');
  });
});
