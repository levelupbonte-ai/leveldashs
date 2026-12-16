// Run with `bun test` (node:test API). Which currency the Today panel headlines.
import { describe, it as test } from 'node:test';
import assert from 'node:assert/strict';
import { mainCurrency } from './today';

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
