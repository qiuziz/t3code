import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const root = new URL('../entry/src/main/ets/', import.meta.url);
const load = (f) => readFileSync(new URL(f, root), 'utf8');
const code = stripTypeScriptTypes(load('model/WorkflowReadModel.ets'));
const { decodeWorkflowReadList, decodeWorkflowReadDetail, WORKFLOW_READ_LIST, WORKFLOW_READ_RUN } =
  await import('data:text/javascript;base64,' + Buffer.from(code).toString('base64'));
const run = { runId: 'only-this-run', workflow: 'test-flow', title: 'fixture', startedAt: '2026-12-10T00:00:00Z', status: 'running' };
const step = { name: 'step one', kind: 'agent', startedAt: run.startedAt, status: 'running', detail: null };
const snapshot = { workflows: [], runs: [run], questions: [] };
test('exact read-scoped tags, full snapshots only and safe bounded display', () => {
  assert.equal(WORKFLOW_READ_LIST, 'workflows.subscribe');
  assert.equal(WORKFLOW_READ_RUN, 'workflows.get');
  assert.deepEqual(decodeWorkflowReadList(snapshot), [run]);
  assert.equal(decodeWorkflowReadList({ runs: [run] }), null);
  assert.equal(decodeWorkflowReadList({ ...snapshot, runs: [run, run] }), null);
  const many = Array.from({ length: 170 }, (_, i) => ({ ...run, runId: String(i) }));
  assert.equal(decodeWorkflowReadList({ ...snapshot, runs: many }).length, 150);
});
test('detail refuses wrong identity, malformed rows and drops reference/payload fields', () => {
  assert.equal(decodeWorkflowReadDetail({ run, steps: [step] }, 'other'), null);
  assert.equal(decodeWorkflowReadDetail({ run, steps: [null] }, run.runId), null);
  assert.deepEqual(decodeWorkflowReadDetail({ run, steps: [step], references: [{ link: 'untrusted' }] }, run.runId), {
    run, steps: [{ ...step, detail: '' }],
  });
});
test('Settings routes to real read path, and the view fences lifecycle and never writes', () => {
  const settings = load('pages/SettingsView.ets');
  const view = load('pages/WorkflowsReadView.ets');
  assert.match(settings, /this\.page === 'workflows'[\s\S]*WorkflowsReadView\(\{/);
  assert.match(view, /client\.subscribe<object>\(WORKFLOW_READ_LIST, EMPTY_PAYLOAD\)/);
  assert.match(view, /client\.request\(WORKFLOW_READ_RUN, request\)/);
  assert.match(view, /epoch !== this\.detailEpoch/);
  assert.match(view, /stream\?\.interrupt\(\)/);
  assert.doesNotMatch(view, /workflows\.(resume|cancel|start|signal|answer)/);
});


test('workspace Workflows navigates using the single persisted tab loop and exact connected socket', () => {
  const index = load('pages/Index.ets');
  const tabs = load('pages/components/WorkspaceTabsBar.ets');
  assert.match(tabs, /ForEach\(visibleWorkspaceNavigationTabs[\s\S]*?tab === 'workflows'[\s\S]*?this\.Tab\('workflows', 'Workflows'/);
  assert.equal((tabs.match(/this\.Tab\('workflows'/g) ?? []).length, 1);
  assert.match(index, /workspacePage === 'workflows' && this\.workflowRunsBackHandler\?\.\(\) === true/);
  assert.match(index, /this\.workspacePage === 'workflows'\) \{[\s\S]*?WorkflowsReadView\(\{[\s\S]*?client: this\.phase === 'connected' \? this\.webSocket\?\.client \?\? null : null/);
});
