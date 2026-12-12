import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const model = readFileSync(new URL('../entry/src/main/ets/model/TestUpdateMetadata.ets', import.meta.url), 'utf8');
const moduleUrl = 'data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(model)).toString('base64');
const { readTestUpdateMetadata: read } = await import(moduleUrl);
const tags = (code, name = '0.1.31') =>
  '<meta name="t3-version" content="' + name + '" /><meta name="t3-version-code" content="' + code + '" />';
const page = (t, body = '') => '<html><head>' + t + '</head><body>' + body + '</body></html>';

test('compares by installed code and never prompts for a downgrade', () => {
  assert.deepEqual(read(page(tags(1000031)), 1000030), {
    versionName: '0.1.31', versionCode: 1000031, canUpdate: true,
  });
  assert.equal(read(page(tags(1000031)), 1000031).canUpdate, false);
  assert.equal(read(page(tags(1000031)), 1000040).canUpdate, false);
});

test('missing version, duplicate head tags, and body copy fail closed', () => {
  assert.equal(read(page('', tags(1000031)), 1000030), null);
  assert.equal(read(page(tags(1000031) + tags(1000032)), 1000030), null);
  assert.equal(read(page('<meta name="t3-version" content="0.1.31" />'), 1000030), null);
});

test('malformed or excessive input fails closed without a bogus update', () => {
  for (const html of [page(tags(-1)), page(tags(1000031, '0.1.31 beta')), page(tags(1000031), 'a'.repeat(65536))]) {
    assert.equal(read(html, 1000030), null);
  }
  assert.equal(read(page(tags(1000031)), 0), null);
});

