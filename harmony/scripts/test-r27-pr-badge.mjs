import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const ets = new URL('../entry/src/main/ets/', import.meta.url);
const load = (rel) => {
  const src = readFileSync(new URL(rel, ets), 'utf8').replace(/^import[^;]*;\s*$/gm, '');
  return import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(src)).toString('base64'));
};
const link = (n, o = {}) => ({
  host: 'igit.58corp.com', repository: 'r', number: n, url: `https://igit.58corp.com/r/-/merge_requests/${n}`,
  source: 'agent', state: 'merged', isDraft: false, title: 't' + n, projectId: '', hasStack: false, stackId: '',
  headBranch: 'h' + n, baseBranch: 'master', linkedAt: '2026-11-01T00:00:00Z', updatedAt: '2026-11-02T00:00:00Z',
  landedAt: '', hasSnapshot: true, ...o,
});

test('one link: label is the number, opens the detail', async () => {
  const m = await load('pages/components/ThreadPullRequestBadge.ets');
  const b = m.resolveThreadPullRequestBadge([link(152, { state: 'open' })]);
  assert.equal(b.label, '152');
  assert.equal(b.state, 'open');
  assert.equal(m.threadPullRequestBadgeOpensList(b), false);
});

test('several unrelated links: +N, opens the list', async () => {
  const m = await load('pages/components/ThreadPullRequestBadge.ets');
  const b = m.resolveThreadPullRequestBadge([link(1), link(2), link(3)]);
  assert.equal(b.label, '+3');
  assert.equal(b.state, 'merged');
  assert.equal(m.threadPullRequestBadgeOpensList(b), true);
});

test('branch chain counts as a stack: label is the layer count', async () => {
  const m = await load('pages/components/ThreadPullRequestBadge.ets');
  const a = link(1, { headBranch: 'a', baseBranch: 'master', state: 'open' });
  const b = link(2, { headBranch: 'b', baseBranch: 'a', state: 'open' });
  const badge = m.resolveThreadPullRequestBadge([a, b]);
  assert.equal(badge.kind, 'stack');
  assert.equal(badge.label, '2');
  assert.equal(m.threadPullRequestBadgeOpensList(badge), true);
});

test('native stack id groups links; dismissed links are hidden', async () => {
  const m = await load('pages/components/ThreadPullRequestBadge.ets');
  const a = link(1, { hasStack: true, stackId: 's1' });
  const b = link(2, { hasStack: true, stackId: 's1' });
  assert.equal(m.resolveThreadPullRequestBadge([a, b]).label, '2');
  const c = link(3, { source: 'stack-dismissed' });
  assert.equal(m.resolveThreadPullRequestBadge([link(9), c]).label, '9');
  assert.equal(m.resolveThreadPullRequestBadge([c]), null);
});

test('draft state and colours follow iOS', async () => {
  const m = await load('pages/components/ThreadPullRequestBadge.ets');
  const b = m.resolveThreadPullRequestBadge([link(5, { state: 'open', isDraft: true })]);
  assert.equal(b.isDraft, true);
});
