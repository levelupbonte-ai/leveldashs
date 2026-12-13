import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { hasDnsProof, hasSiteTag, isPrivateAddress, isSameSite } from './link-proof';

const ID = 'ws_b7acae171e2689f8';
const SRC = 'https://levelup-ecosystem.com/sdk/v1/levelup.js';

describe('site link proof', () => {
  it('finds the line of this site, however the builder rewrote it', () => {
    for (const html of [
      `<head><script src="${SRC}" data-site="${ID}" defer></script></head>`,
      `<script defer data-site='${ID}' src='${SRC}?x=1'></script>`,
      `<SCRIPT\n src=${SRC}\n data-site=${ID}></SCRIPT>`,
      `<script type="text/plain" data-src="${SRC}" data-site="${ID}"/>`
    ]) {
      assert.equal(hasSiteTag(html, ID), true, html);
    }
  });

  it('refuses another site, escaped text and a lookalike id', () => {
    for (const html of [
      '',
      `<script src="${SRC}" data-site="ws_0000000000000000"></script>`,
      `<script src="${SRC}" data-site="${ID}00"></script>`,
      `<p>&lt;script src="${SRC}" data-site="${ID}"&gt;</p>`,
      `<p>${SRC} ${ID}</p>`,
      `<script src="https://evil.example/a.js" data-site="${ID}"></script>`
    ]) {
      assert.equal(hasSiteTag(html, ID), false, html);
    }
    assert.equal(hasSiteTag(`<script src="${SRC}" data-site=".*">`, '.*'), false);
  });

  it('reads the DNS record', () => {
    assert.equal(hasDnsProof([['v=spf1 -all'], ['levelup-site=', ID]], ID), true);
    assert.equal(hasDnsProof([['levelup-site=ws_0000000000000000']], ID), false);
    assert.equal(hasDnsProof([], ID), false);
  });

  it('only trusts the address itself', () => {
    assert.equal(isSameSite('www.salon.com', 'salon.com'), true);
    assert.equal(isSameSite('Salon.com', 'salon.com'), true);
    assert.equal(isSameSite('blog.salon.com', 'salon.com'), false);
    assert.equal(isSameSite('salon.com.evil.com', 'salon.com'), false);
  });

  it('never visits a private network', () => {
    for (const ip of [
      '127.0.0.1',
      '10.1.2.3',
      '172.20.0.1',
      '192.168.1.1',
      '169.254.169.254',
      '100.64.0.1',
      '0.0.0.0',
      '::1',
      'fd00::1',
      'fe80::1',
      '::ffff:10.0.0.1'
    ]) {
      assert.equal(isPrivateAddress(ip), true, ip);
    }
    for (const ip of ['76.76.21.21', '172.32.0.1', '2606:4700::1111', '::ffff:8.8.8.8']) {
      assert.equal(isPrivateAddress(ip), false, ip);
    }
  });
});
