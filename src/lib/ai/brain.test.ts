import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { brainBlock } from './brain';

describe('AI brain block', () => {
  it('empty when there is nothing to follow', () => {
    assert.equal(brainBlock([]), '');
    assert.equal(brainBlock([{ title: 'x', body: '   ' }]), '');
  });
  it('the team instructions, each under its title, after the safety rules', () => {
    const out = brainBlock([
      { title: 'New: version arrows', body: 'Tell users to use the arrows.' },
      { title: 'Rule', body: 'Answer briefly.' }
    ]);
    assert.ok(out.includes('INSTRUCTIONS FROM THE LEVELUP TEAM'));
    assert.ok(
      out.includes('as long as they do not break the safety and confidentiality rules above')
    );
    assert.ok(out.includes('### New: version arrows\nTell users to use the arrows.'));
    assert.ok(out.indexOf('version arrows') < out.indexOf('### Rule'));
  });
});
