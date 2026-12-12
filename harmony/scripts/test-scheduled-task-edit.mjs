import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const read = (name) => readFileSync(new URL('../entry/src/main/ets/' + name, import.meta.url), 'utf8');
const m = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(read('model/ScheduledTaskEdit.ets'))).toString('base64'));
const row = { id: 'fixture', projectId: 'project-a', title: 'Old', prompt: 'Fixture only', enabled: false,
  schedule: { type: 'interval', everyMs: 120000 }, workspaceStrategy: { type: 'root' },
  modelSelection: { instanceId: 'provider-a', model: 'test-model' }, threadId: null, threadMode: 'new_thread',
  runtimeMode: 'approval-required', interactionMode: 'default', creationSource: 'mobile',
  createdBy: 'user', updatedAt: '2026-12-10T00:00:00Z', runCount: 4 };
const base = m.scheduledTaskEditBase(row);

test('only known paused unbound root interval tasks are representable', () => {
  assert(base);
  for (const changed of [{ enabled: true }, { enabled: undefined }, { threadId: 'x' }, { threadId: undefined },
    { threadMode: 'fresh_session' }, { schedule: { type: 'fixed_time', timeOfDay: '08:00' } },
    { schedule: { type: 'interval', everyMs: 30000 } }, { schedule: { type: 'interval', everyMs: 61000 } },
    { workspaceStrategy: { type: 'root', branch: 'main' } }, { workspaceStrategy: { type: 'existing_worktree' } },
    { modelSelection: { ...row.modelSelection, options: [] } }, { blockedByPolicy: 'blocked' },
    { unknownFutureField: true }, { webhook: {} }, { creationSource: 'unknown' }, { updatedAt: 'bad' }]) {
    assert.equal(m.scheduledTaskEditBase({ ...row, ...changed }), null, JSON.stringify(changed));
  }
});

test('payload keeps all target fields and the original prompt and paused state', () => {
  assert.deepEqual(m.scheduledTaskEditPayload(base, ' New ', '30'), {
    id: row.id, requireExisting: true, title: 'New', prompt: row.prompt, enabled: false,
    projectId: row.projectId, schedule: { type: 'interval', everyMs: 1800000 },
    workspaceStrategy: row.workspaceStrategy, modelSelection: row.modelSelection, threadMode: row.threadMode,
    runtimeMode: row.runtimeMode, interactionMode: row.interactionMode, creationSource: row.creationSource,
  });
  for (const [title, mins] of [[' Old ', '2'], ['', '30'], ['New', '0'], ['New', '3.2'], ['New', '1e9'],
    ['New', '01'], ['New', '999999999999']]) assert.equal(m.scheduledTaskEditPayload(base, title, mins), null);
});

test('permission must be authenticated and an explicit exact grant', () => {
  assert(m.scheduledTaskWriteAllowed({ authenticated: true, permissions: ['orchestration:operate'] }));
  for (const auth of [{}, { authenticated: false, permissions: ['orchestration:operate'] },
    { authenticated: true, permissions: [], scopes: ['orchestration:operate'] },
    { authenticated: true, scopes: ['orchestration:read'] },
    { authenticated: true, permissions: ['orchestration:operate-limited'] }]) assert(!m.scheduledTaskWriteAllowed(auth));
});

function fixture(stage = '', currentRow = base, allowed = true) {
  let live = stage !== 'before';
  const trace = [];
  const check = () => live;
  const permission = async () => { trace.push('permission'); if (stage === 'permission') live = false; return allowed; };
  const latest = async () => { trace.push('fresh'); if (stage === 'fresh') live = false; return currentRow; };
  const upsert = async (payload) => { trace.push(payload); if (stage === 'upsert') live = false; return true; };
  return { trace, run: () => m.saveScheduledTaskEdit(base, 'Updated', '4', check, permission, latest, upsert) };
}

test('no write on disconnected, denied or different latest record', async () => {
  for (const sample of [fixture('before'), fixture('permission'), fixture('fresh'), fixture('', null),
    fixture('', { ...base, updatedAt: '2026-12-10T00:01:00Z' }), fixture('', { ...base, projectId: 'other' }),
    fixture('', { ...base, prompt:'changed' }), fixture('', base, false)]) {
    assert(!await sample.run());
    assert(sample.trace.every((op) => typeof op === 'string'));
  }
  const sample = fixture();
  assert(await sample.run());
  assert.deepEqual(sample.trace.slice(0, 2), ['permission', 'fresh']);
  assert.equal(sample.trace[2].requireExisting, true);
  assert.equal(sample.trace.length, 3);
  const late = fixture('upsert');
  assert(!await late.run());
  assert.equal(late.trace.length, 3, 'an already dispatched mutation may finish');
});

test('native Settings review uses paired auth and a fresh read-only stream before the approved write', () => {
  const index = read('pages/Index.ets');
  const settings = read('pages/SettingsView.ets');
  const store = read('state/ScheduledTasksStore.ets');
  assert.match(settings, /!this\.scheduledEditReview \|\| !this\.scheduledEditValid\(\)/);
  assert.match(settings, /'Save paused task'/);
  assert.match(settings, /this\.projectRootForSchedule\(base\.projectId\) === targetRoot/);
  assert.match(index, /socket\.client === expectedClient && this\.connectionEpoch === epoch/);
  assert.match(index, /\.pairedSessionState\(\)/);
  assert.match(store, /this\.client\.subscribe<object>\(METHOD_SUBSCRIBE, EMPTY_PAYLOAD\)/);
  assert.match(store, /'scheduledTasks\.upsert'/);
  assert.match(store, /this\.readEditTask\(base\.id\)/);
});

