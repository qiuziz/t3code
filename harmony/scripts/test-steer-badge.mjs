import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const file = readFileSync(new URL('../entry/src/main/ets/pages/components/ThreadViewComponents.ets', import.meta.url), 'utf-8');
const source = stripTypeScriptTypes(file.split('\n@Component')[0].replace(/^[\s\S]*?(?=interface MessageExtraFields)/, ''));
const { buildThreadTimeline } = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
const msg = (id, role, extras = {}) => ({
  id, role, itemType: role === 'assistant' ? 'assistant_message' : undefined, text: id, runId: 'run-1',
  createdAt: '2026-12-15T00:00:0' + id.length + 'Z', pending: false, status: 'completed', ...extras,
});
const options = { threadActive: false, expandedRunKeys: [], collapsedRunKeys: [], expandedGroupKeys: [], expandedRowIds: [],
  expandedThoughtIds: [], collapsedThoughtIds: [], detailLoadingIds: [], detailErrors: new Map(), detailMissingIds: [], detailAppliedIds: [] };

test('back-to-back steers badge only the first, as iOS continuesSteer (userMessage.ts:174-188, ThreadFeed.tsx:2518)', () => {
  const rows = buildThreadTimeline([
    msg('p', 'user', { runId: undefined }),
    msg('a1', 'assistant'),
    msg('s1x', 'user', { inputIntent: 'steer' }),
    msg('s2xx', 'user', { inputIntent: 'steer' }),
    msg('a2xxx', 'assistant'),
    msg('s3xxxx', 'user', { inputIntent: 'steer', createdBy: 'agent' }),
  ], options);
  const users = rows.filter((row) => row.kind === 'user').map((row) => [row.message.id, row.continuesSteer === true]);
  assert.deepEqual(users.filter(([id]) => id.startsWith('s')), [['s1x', false], ['s2xx', true], ['s3xxxx', false]]);
});
