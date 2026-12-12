import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const files = (name) => readFileSync(new URL('../entry/src/main/ets/' + name, import.meta.url), 'utf8');
const model = await import('data:text/javascript;base64,' + Buffer.from(
  stripTypeScriptTypes(files('model/TriageDraft.ets'))).toString('base64'));
const { canPrepareTriage, sameTriageLease, triageDraftAllowed, prepareTriageDraft } = model;
const prompt = 'Read [triage-playbook.md](/tmp/fixture%20only/triage-playbook.md) and follow it. ';

test('desktop capability and authoritative auth must both grant exact operate permission', () => {
  assert.equal(canPrepareTriage({ authenticated: true, permissions: ['orchestration:operate'] }, true), true);
  assert.equal(canPrepareTriage({ authenticated: true, scopes: ['orchestration:operate'] }, true), true);
  for (const session of [{}, { authenticated: false, permissions: ['orchestration:operate'] },
    { authenticated: true, scopes: ['orchestration:operate'], permissions: [] },
    { authenticated: true, permissions: ['orchestration:read'] },
    { authenticated: true, permissions: ['orchestration:operate.xyz'] }]) {
    assert.equal(canPrepareTriage(session, true), false);
  }
  assert.equal(canPrepareTriage({ authenticated: true, permissions: ['orchestration:operate'] }, false), false);
});

test('the lease rejects owner, connection, picker and selection changes independently', () => {
  const lease = { environmentId: 'A', connectionEpoch: 1, pickerEpoch: 2, selectionEpoch: 3 };
  assert.equal(sameTriageLease(lease, { ...lease }), true);
  assert.equal(sameTriageLease(lease, null), false);
  for (const change of [{ environmentId: 'B' }, { connectionEpoch: 2 }, { pickerEpoch: 3 }, { selectionEpoch: 4 }]) {
    assert.equal(sameTriageLease(lease, { ...lease, ...change }), false);
  }
  assert.equal(triageDraftAllowed('A', 'A', true), true);
  assert.equal(triageDraftAllowed('A', 'B', true), false);
  assert.equal(triageDraftAllowed('A', 'A', false), false);
});

function harness(changeAt, loaded = true, supplied = prompt) {
  let live = true;
  const calls = [];
  const scratch = async () => { calls.push('scratch'); if (changeAt === 'scratch') live = false; return 'scratch-A'; };
  const wait = async (id) => { calls.push(['row', id]); if (changeAt === 'row') live = false; return loaded; };
  const request = async (name, input) => {
    calls.push([name, input]); if (changeAt === 'prepare') live = false; return { prompt: supplied };
  };
  return { calls, run: () => prepareTriageDraft(scratch, wait, request, () => changeAt !== 'before' && live) };
}

test('explicit flow uses scratch and its materialized row before one prepare, never launch', async () => {
  const { calls, run } = harness();
  assert.deepEqual(await run(), { projectId: 'scratch-A', prompt });
  assert.deepEqual(calls, ['scratch', ['row', 'scratch-A'], ['server.prepareTriage',
    { client: { label: 'T3 Code for HarmonyOS', surface: 'mobile', os: 'HarmonyOS' } }]]);
});

test('lost owner or missing row suppress remaining work and never stage stale results', async () => {
  for (const [stage, count] of [['before', 0], ['scratch', 1], ['row', 2], ['prepare', 3]]) {
    const { calls, run } = harness(stage);
    assert.equal(await run(), null);
    assert.equal(calls.length, count);
  }
  const missing = harness('', false);
  assert.equal(await missing.run(), null);
  assert.equal(missing.calls.length, 2);
});

test('rejects bogus prompt shape rather than inserting it into a composer', async () => {
  for (const bogus of ['', 'Triage ready', prompt + 'hijack', 'Read [notes.md](/tmp/fixture) and follow it. ']) {
    await assert.rejects(harness('', true, bogus).run(), /unsupported triage prompt/);
  }
});

test('native review pins its exact target before owner-scoped compose; auth remains read-only', () => {
  const index = files('pages/Index.ets');
  const picker = files('pages/NewTaskProjectPicker.ets');
  const domain = index.slice(index.indexOf('  private async handlePrepareTriage('),
    index.indexOf("  /** Opens the draft composer"));
  assert.match(picker, /write triage files, and clone T3 source/);
  assert.match(picker, /capturedTriageKey !== this\.triageReviewKey/);
  assert.match(picker, /\.onClick\(\(\): void => \{ void this\.confirmTriage\(\); \}\)/);
  assert.match(domain, /api\.triageSessionState\(\)/);
  assert.match(domain, /!current\(\) \|\| !canPrepareTriage/);
  assert.match(domain, /project\.workspaceRoot\.trim\(\)\.length > 0/);
  assert.match(domain, /openDraftForProject\(prepared\.projectId, false, current, prepared\.prompt, env\.environmentId\)/);
  assert.doesNotMatch(domain, /launchThread|handleSubmitDraft|handleSendThreadMessage/);
  assert.match(index, /draft\.triageEnvironmentId === environmentId/);
  assert.match(files('state/UnsentDraftsStore.ets'), /triageEnvironmentId: typeof raw\.triageEnvironmentId/);
  const api = files('net/EnvironmentApi.ets');
  assert.match(api, /createProof\(\{ method: 'GET', url: url, accessToken: this\.env\.accessToken \}\)/);
  assert.match(api, /return await this\.http\.getJson\(url, headers\)/);
});

