import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const read = (name) => readFileSync(new URL('../entry/src/main/ets/' + name, import.meta.url), 'utf8');
const { isIssueEditableRef, sameIssueEditRef, issueEditPayload, issueTextEditAllowed, saveIssueTextEdit } =
  await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(read('model/IssueTextEdit.ets'))).toString('base64'));
const ref = { projectId: 'p', tracker: 'github', host: 'git.example.invalid', scope: 'owner/repo', key: '5' };
const value = { title: 'Original', body: 'A paragraph.' };

test('tracker identity includes every routed credential key', () => {
  assert.equal(isIssueEditableRef(ref), true);
  for (const [key, val] of Object.entries(ref)) {
    assert(!sameIssueEditRef(ref, { ...ref, [key]: val + '-different' }), key);
    if (key !== 'host') assert(!isIssueEditableRef({ ...ref, [key]: '' }), key);
  }
  assert(!isIssueEditableRef({ ...ref, tracker: 'gitHub' }));
  assert(!isIssueEditableRef({ ...ref, key: '5\n6' }));
});

test('title trim/body preservation and intentional clear, no assignment or label fields', () => {
  assert.deepEqual(issueEditPayload(ref, 'title', 'Original', ' Updated '), { ...ref, title: 'Updated' });
  assert.deepEqual(issueEditPayload(ref, 'body', value.body, ''), { ...ref, body: '' });
  assert.deepEqual(issueEditPayload(ref, 'body', value.body, ' Markdown\n\n '), { ...ref, body: ' Markdown\n\n ' });
  assert.deepEqual(issueEditPayload({ ...ref, host: '' }, 'title', 'Original', 'Updated'),
    { projectId: 'p', tracker: 'github', scope: 'owner/repo', key: '5', title: 'Updated' });
  for (const [field, prev, text] of [['title', 'Original', ' Original '], ['title', '', ' '],
    ['title', 'Original', 'x'.repeat(1025)], ['body', value.body, value.body],
    ['body', '', '1'.repeat(65537)], ['title', 'Old', '\u0000'], ['labels', '', 'ignore']]) {
    assert.equal(issueEditPayload(ref, field, prev, text), null);
  }
});

test('source control permission fails closed including authoritative empty grants', () => {
  assert(issueTextEditAllowed({ authenticated: true, permissions: ['source-control:write'] }));
  for (const auth of [{}, { authenticated: false, permissions: ['source-control:write'] },
    { authenticated: true, permissions: [], scopes: ['source-control:write'] },
    { authenticated: true, scopes: ['orchestration:operate'] },
    { authenticated: true, scopes: ['source-control:read'] }]) {
    assert(!issueTextEditAllowed(auth));
  }
});

function fixture({ stop = '', grant = true, detail = { ref, value, allowed: true } } = {}) {
  let live = stop !== 'before';
  const trace = [];
  const auth = async () => { trace.push('auth'); if (stop === 'auth') live = false; return grant; };
  const readLatest = async () => { trace.push('latest'); if (stop === 'latest') live = false; return detail; };
  const update = async (payload) => { trace.push(payload); if (stop === 'update') live = false; };
  return { trace, run: () => saveIssueTextEdit(ref, 'title', 'Original', 'Changed', () => live, auth, readLatest, update) };
}

test('permissions and exact writable current revision are validated again before one update', async () => {
  const success = fixture();
  assert(await success.run());
  assert.deepEqual(success.trace, ['auth', 'latest', { ...ref, title: 'Changed' }]);
  for (const option of [{ stop: 'before' }, { stop: 'auth' }, { stop: 'latest' }, { grant: false },
    { detail: { ref: { ...ref, host: 'wrong' }, value, allowed: true } },
    { detail: { ref, value: { ...value, title: 'Someone else edited' }, allowed: true } },
    { detail: { ref, value, allowed: false } }]) {
    const failed = fixture(option);
    assert(!await failed.run());
    assert(failed.trace.every((entry) => typeof entry === 'string'), JSON.stringify(option));
  }
  const inflight = fixture({ stop: 'update' });
  assert(!await inflight.run());
  assert.equal(inflight.trace.length, 3);
});

test('native editor reaches the store only from Save after review; store rechecks exact server rights', () => {
  const view = read('pages/IssuesView.ets');
  const store = read('state/IssuesStore.ets');
  assert.match(view, /Button\('Review edit'\)/);
  assert.match(view, /'Save to tracker'\)\.enabled\(this\.issueEditValid\(\)\)/);
  assert.match(view, /!this\.editReview \|\| !this\.issueEditValid\(\)/);
  assert.match(view, /this\.reloadKey && selection === this\.issueSelection/);
  assert.match(store, /'issues\.update'/);
  assert.match(store, /issue\.writable && issue\.editCapability && issue\.viewerPermissions\.edit/);
  assert.match(store, /this\.loadDetail\(entry, true\)/);
  assert.match(store, /api\.pairedSessionState\(\)/);
});

