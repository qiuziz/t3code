import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const base = new URL('../entry/src/main/ets/', import.meta.url);
const model = readFileSync(new URL('pages/components/ProjectSourceModel.ets', base), 'utf8');
const store = readFileSync(new URL('state/ThreadStore.ets', base), 'utf8');
const index = readFileSync(new URL('pages/Index.ets', base), 'utf8');
const picker = readFileSync(new URL('pages/NewTaskProjectPicker.ets', base), 'utf8');
const loadNative = (source) => import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(source)).toString('base64'));
const { projectSourcePath, projectSourceRemote, projectSourceProblem, projectCloneUpdateFor } = await loadNative(model);
const method = store.slice(store.indexOf('  async addProjectSource('),store.indexOf('  /**\n   * The server\'s "no project" scratch project'));
const { Mock } = await loadNative(model + '\nlet id = 0; const randomUuidV4 = () => "request-" + (++id);\nexport class Mock {\n' + method + '\n}');
test('folder validation normalizes only benign absolute Desktop paths', () => {
  assert.equal(projectSourcePath('/tmp/demo//folder/'), '/tmp/demo/folder');
  for (const value of ['/', './foo', '~/foo', '/tmp/../etc', '/tmp/bad\nfolder']) assert.equal(projectSourcePath(value), '');
  assert.equal(projectSourceProblem({ mode: 'fake', path: '/tmp/demo', remoteUrl: '' }), 'Select a project source.');
});
test('clone accepts HTTPS repository paths only, not inline credentials or transport helpers', () => {
  assert.equal(projectSourceRemote('https://example.invalid/a/repo.git'), 'https://example.invalid/a/repo.git');
  for (const value of ['file:///tmp/demo', 'ext::anything', 'git@example.invalid:a/r', 'https://u:p@example.invalid/a/r',
    'https://example.invalid/a/r?token=secret', 'https://example.invalid/a/r#fragment', 'https://example.invalid/a/../r']) {
    assert.equal(projectSourceRemote(value), '');
  }
});
test('registered folder uses mutation without mkdir; new folder opts in; clone uses tracked clone only', async () => {
  const c = new Mock();
  const calls = [];
  c.closed = false;
  c.client = { request: async (name, payload) => {
    calls.push({ name, payload });
    return name === 'projectClone.start' ? { projectId: payload.projectId } : { id: payload.projectId };
  }};
  await c.addProjectSource({ mode: 'existing', path:'/tmp/fixture', remoteUrl:'' });
  await c.addProjectSource({ mode: 'create', path:'/tmp/fixture', remoteUrl:'' });
  const clone = await c.addProjectSource({ mode: 'clone', path:'/tmp/fixture', remoteUrl:'https://example.invalid/a/r.git' });
  assert.equal(clone.cloneStarted, true);
  assert.deepEqual(calls.map(call => call.name), ['projects.mutate','projects.mutate','projectClone.start']);
  assert.equal(calls[0].payload.createWorkspaceRootIfMissing, false);
  assert.equal(calls[1].payload.createWorkspaceRootIfMissing, true);
  assert.equal(calls[2].payload.destinationPath, '/tmp/fixture');
});
test('invalid, closed, wrong-owner UI, and wrong acknowledgment guards', async () => {
  const c = new Mock();
  let requests = 0;
  c.client = { request: async () => { requests++; return { id: 'wrong' }; } };
  await assert.rejects(c.addProjectSource({ mode: 'clone', path:'/tmp/fixture', remoteUrl:'file:///tmp/r' }));
  c.closed = true;
  await assert.rejects(c.addProjectSource({ mode: 'existing', path:'/tmp/fixture', remoteUrl:'' }));
  assert.equal(requests, 0);
  c.closed = false;
  await assert.rejects(c.addProjectSource({ mode: 'existing', path:'/tmp/fixture', remoteUrl:'' }), /not confirmed/);
  assert.match(index, /this\.threadStore !== store \|\| this\.activeEnv\?\.environmentId !== owner/);
  assert.match(picker, /!this\.canAddProject \|\| this\.sourceSubmitting/);
  assert.match(picker, /Clone started on the Desktop/);
});

test('clone progress is scoped to its exact project and ignores remote strings', () => {
  assert.deepEqual(projectCloneUpdateFor([{ projectId: 'other', phase: 'done', percent: 100 },
    {projectId: 'ours', phase: 'running', percent: 16, error: 'do-not-expose'}], 'ours'),
    {phase: 'running', percent: 16});
  assert.equal(projectCloneUpdateFor([{projectId: 'other', phase: 'done'}], 'ours'), null);
  assert.deepEqual(projectCloneUpdateFor([{projectId: 'ours', phase: 'failed', percent: -14}], 'ours'),
    {phase: 'failed', percent: -1});
});
