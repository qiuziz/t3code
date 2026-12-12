import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const read = (path) => readFileSync(new URL('../entry/src/main/' + path, import.meta.url), 'utf8');
const source = read('ets/model/IncomingShare.ets');
const code = read('ets/model/ThreadPromptLink.ets') +
  source.replace("import { checkedPrompt } from './ThreadPromptLink';", '');
const model = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(code)).toString('base64'));
const { incomingShareText, registerIncomingShareTarget, receiveIncomingShare } = model;
const text = (content) => ({ utd: 'general.plain-text', content });

test('reads only one safe bounded text record; hyperlink content remains plain text', () => {
  assert.equal(incomingShareText([text(' 好\r\ntext ')]), '好\ntext');
  assert.equal(incomingShareText([{ utd: 'general.text', content: 'text' }]), 'text');
  assert.equal(incomingShareText([{ utd: 'general.hyperlink', content: 'https://example.com/b?a=2' }]),
    'https://example.com/b?a=2');
  for (const items of [[], [text('one'), text('two')], [text('a'.repeat(8001))],
    [text('is\u202Ehidden')], [text('  ')], [text(123)], [{ ...text('text'), uri: 'file://x' }],
    [{ utd: 'general.html', content: '<p>text</p>' }], [{ utd: 'general.hyperlink', content: 'file:///x' }]]) {
    assert.equal(incomingShareText(items), null);
  }
});

test('target is captured before decoding; older or unregistered delivery never reaches a review', async () => {
  let readCount = 0;
  let selected = 'one';
  const seen = [];
  registerIncomingShareTarget(null);
  await receiveIncomingShare(async () => { readCount++; return [text('preselected')]; });
  assert.equal(readCount, 0);
  registerIncomingShareTarget(() => { const current = selected; return (value) => seen.push([current, value]); });
  let resolveFirst;
  const first = receiveIncomingShare(() => new Promise((resolve) => { resolveFirst = resolve; }));
  selected = 'two';
  await receiveIncomingShare(async () => [text('current')]);
  resolveFirst([text('stale')]);
  await first;
  assert.deepEqual(seen, [['two', 'current']]);
  let resolveSecond;
  const second = receiveIncomingShare(() => new Promise((resolve) => { resolveSecond = resolve; }));
  registerIncomingShareTarget(null);
  resolveSecond([text('late')]);
  await second;
  assert.deepEqual(seen, [['two', 'current']]);
});

test('Share Want is isolated from every other action and existing exact-owner review alone inserts text', () => {
  const manifest = JSON.parse(read('module.json5'));
  const abilities = manifest.module.abilities.filter((ability) => ability.name === 'EntryAbility');
  const skills = abilities[0].skills.filter((skill) => skill.actions.includes(model.SHARE_SEND_DATA));
  assert.deepEqual(skills[0].uris.map((uri) => uri.utd), ['general.text', 'general.plain-text', 'general.hyperlink']);
  const ability = read('ets/entryability/EntryAbility.ets');
  assert.match(ability, /if \(want.action === SHARE_SEND_DATA\) \{[^]*?getSharedData\(want\)[^]*?return;\s*\}/);
  const index = read('ets/pages/Index.ets');
  assert.match(index, /epoch !== this.connectionEpoch\s*\|\|\s*selection !== this.threadSelectionGeneration/);
  assert.match(index, /exactPromptLinkTarget\(link, this.activeEnv.environmentId, this.selectedThreadId\)/);
  assert.match(index, /this.unsentDraftsStore.getThreadDraft\(link.threadId\).length === 0/);
  assert.match(index, /onUse: \(\): void => \{ this.applyThreadPromptReview\(\); \}/);
  assert.match(read('ets/pages/ThreadPromptLinkReview.ets'), /Text\(this.prompt\)/);
});
