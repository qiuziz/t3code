import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const ets = new URL('../entry/src/main/ets/', import.meta.url);
const load = (rel, dropImports = true) => {
  let src = readFileSync(new URL(rel, ets), 'utf8');
  if (dropImports) src = src.replace(/^import[^;]*;\s*$/gm, '');
  src = 'const IosTheme = new Proxy({}, { get: () => "#000" });\n' + src;
  return import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(src)).toString('base64'));
};
const listModel = () => load('pages/components/ThreadListModel.ets').catch(() => null);
const theme = 'const IosTheme = new Proxy({}, { get: () => "#000" });\n';

const ENV1 = '8436aed5';
const ENV2 = 'ce729c34';

test('new-thread draft launches on the environment picked in its Environment control', async () => {
  const { draftLaunchEnvironmentId, matchProjectOnEnvironment } = await load('pages/components/DraftEnvironmentSelection.ets');
  assert.equal(draftLaunchEnvironmentId('', ENV1), ENV1);
  assert.equal(draftLaunchEnvironmentId(ENV1, ENV1), ENV1);
  assert.equal(draftLaunchEnvironmentId(ENV2, ENV1), ENV2);
  assert.equal(draftLaunchEnvironmentId(ENV1, ENV2), ENV1);
  const onEnv2 = [{ id: 'p-a', title: 'Other', workspaceRoot: '/srv/other' }, { id: 'p-b', title: 't3code', workspaceRoot: '/srv/t3code/' }];
  assert.equal(matchProjectOnEnvironment(onEnv2, '/Users/qiuz/work/t3code', 'x').id, 'p-b');
  assert.equal(matchProjectOnEnvironment(onEnv2, '/nope', 'Other').id, 'p-a');
  assert.equal(matchProjectOnEnvironment(onEnv2, '/nope', 'nope').id, 'p-a');
  // Index wires the picked environment into the draft store used by submit.
  const index = readFileSync(new URL('pages/Index.ets', ets), 'utf8');
  assert.match(index, /const createdId: string = await store\.launchThreadWithInitialMessage\(launchInput\);/);
  assert.match(index, /const store: ThreadStore \| null = this\.draftStore\(\);[\s\S]{0,4000}launchThreadWithInitialMessage/);
});

test('child thread stack: back unwinds one level at a time to the parent', async () => {
  const { pushThreadOverThread, popThreadStack, threadBelow } = await load('pages/components/ThreadNavStack.ets');
  const parent = { environmentId: ENV1, threadId: 'parent' };
  const child = { environmentId: ENV1, threadId: 'child' };
  const grand = { environmentId: ENV1, threadId: 'grand' };
  let stack = pushThreadOverThread([], parent, child);
  assert.deepEqual(threadBelow(stack), parent);
  stack = pushThreadOverThread(stack, child, grand);
  assert.deepEqual(threadBelow(stack), child);
  stack = popThreadStack(stack);
  assert.deepEqual(threadBelow(stack), parent);
  stack = popThreadStack(stack);
  assert.equal(threadBelow(stack), null);
  // Opening the thread directly below pops instead of stacking it again (android-workspace-navigation.ts:43-57).
  let s2 = pushThreadOverThread([], parent, child);
  s2 = pushThreadOverThread(s2, child, parent);
  assert.equal(threadBelow(s2), null);
  // Opened from the list: nothing below.
  assert.deepEqual(pushThreadOverThread([], null, parent), []);
});

const baseThread = (over = {}) => ({
  id: 't1', title: 'Thread', updatedAt: '2026-12-15T10:00:00.000Z', status: 'completed', projectId: 'p', projectTitle: 'P',
  environmentId: ENV1, environmentLabel: 'Mac', branch: '', pinnedAt: '', settledOverride: '', settledAt: '',
  snoozedUntil: '', snoozedAt: '', archivedAt: '', lastVisitedAt: '', latestUserMessageAt: '', lastError: '',
  lastErrorClass: '', runtimeStatus: 'completed', blockedOnThreadWait: false, activeRunId: '', latestRunId: 'r1',
  latestRunStatus: 'completed', latestRunRequestedAt: '', latestRunStartedAt: '', latestRunCompletedAt: '2026-12-15T10:00:00.000Z',
  activityRunStartedAt: '', pendingRuntimeRequestKind: '', pendingRuntimeRequestCreatedAt: '', pendingGuestMessageCount: 0,
  interactionMode: 'default', hasActionableProposedPlan: false, ...over,
});

test('snoozed row shows time until wake (iOS snoozeWakeLabel), not last activity', async () => {
  const { snoozeWakeLabel, extractThreadMetadata } = await listModel();
  const now = Date.parse('2026-12-15T11:45:00.000Z'); // 19:45 +08
  assert.equal(snoozeWakeLabel('2026-12-16T02:00:00.000Z', now), '15h'); // tomorrow 10:00 +08
  assert.equal(snoozeWakeLabel('2026-12-16T01:00:00.000Z', now), '14h');
  assert.equal(snoozeWakeLabel('2026-12-15T12:10:00.000Z', now), '25m');
  assert.equal(snoozeWakeLabel('2026-12-18T11:45:00.000Z', now), '3d');
  assert.equal(snoozeWakeLabel('9999-12-31T23:59:59.000Z', now), '∞');
  const meta = extractThreadMetadata(baseThread({ snoozedUntil: '2026-12-16T02:00:00.000Z', snoozedAt: '2026-12-15T11:37:44.833Z' }), now);
  assert.equal(meta.isSnoozed, true);
});

test('snooze presets follow the server snoozePresets setting (Tomorrow 10:00)', async () => {
  const { buildSnoozePresetOptions } = await listModel();
  const settings = [
    { kind: 'at', day: 'today', time: '18:00' }, { kind: 'after', minutes: 60 }, { kind: 'after', minutes: 180 },
    { kind: 'after', minutes: 300 }, { kind: 'at', day: 'tomorrow', time: '10:00' }, { kind: 'at', day: 'monday', time: '10:00' },
  ];
  const now = new Date(2026, 11, 15, 19, 45, 0).getTime(); // Tue
  const presets = buildSnoozePresetOptions(now, settings);
  const tomorrow = presets.find((p) => p.label === 'Tomorrow');
  assert.ok(tomorrow, JSON.stringify(presets));
  const wake = new Date(tomorrow.snoozedUntil);
  assert.equal(wake.getHours(), 10);
  assert.equal(wake.getMinutes(), 0);
  assert.equal(wake.getDate(), 16);
  assert.equal(tomorrow.id, 'at:tomorrow:10:00');
  const monday = presets.find((p) => p.id === 'at:monday:10:00');
  assert.equal(new Date(monday.snoozedUntil).getHours(), 10);
  assert.ok(presets.some((p) => p.id === 'after:300'));
  assert.equal(presets[presets.length - 1].id, 'indefinite');
  // Default when the environment has not reported settings: Tomorrow 09:00.
  const defaults = buildSnoozePresetOptions(now);
  assert.equal(new Date(defaults.find((p) => p.label === 'Tomorrow').snoozedUntil).getHours(), 9);
});

test('thread waiting on subagents is Waiting and stays in the Working shelf', async () => {
  const { extractThreadMetadata, buildThreadListEntries, resolveRowTrailingSlot } = await listModel();
  const now = Date.parse('2026-12-15T11:45:00.000Z');
  // Store parks such a thread at runtime idle (shellRuntime parkAtIdle).
  const waiting = baseThread({ id: 'mcp:launch:53a2', title: 'USER-30032 收藏关注回归修复、Gemini 网页版编排与补充 MR', runtimeStatus: 'idle', backgroundWorkHoldsCompletion: true });
  const meta = extractThreadMetadata(waiting, now);
  assert.equal(meta.status, 'waiting');
  const slot = resolveRowTrailingSlot(meta, now);
  assert.ok(slot.timeText.startsWith('Waiting'), slot.timeText);
  const built = buildThreadListEntries({
    threads: [waiting, baseThread({ id: 'done', runtimeStatus: 'completed' })], selectedThreadId: '', selectedEnvironmentKey: '',
    selectedProjectKey: '', searchQuery: '', settledLimit: 20, workingExpanded: true, snoozedExpanded: true, settledExpanded: true,
    pane: 'screen', nowMs: now,
  });
  const rows = built.entries.filter((e) => e.kind === 'thread');
  const row = rows.find((e) => e.thread.id === waiting.id);
  assert.ok(row, JSON.stringify(built.entries.map((e) => [e.kind, e.sectionKind])));
  assert.equal(row.sectionKind, 'working');
  const store = readFileSync(new URL('state/ThreadStore.ets', ets), 'utf8');
  assert.match(store, /const runtimeStatus: string = holdsCompletion \? 'idle'/);
});

test('foreground HMS push shows the relay alert title (thread title) and body (status: project)', async () => {
  const route = readFileSync(new URL('push/NotificationRoute.ets', ets), 'utf8');
  const notifier = readFileSync(new URL('push/PushLocalNotifier.ets', ets), 'utf8').replace(/^import[^;]*;\s*$/gm, '');
  const { localPushContentFromReceiveData } = await import('data:text/javascript;base64,' +
    Buffer.from(stripTypeScriptTypes(route + String.fromCharCode(10) + notifier)).toString('base64'));
  const data = {
    t3_kind: 'agent_activity', active: 'false', activity_title: 'Agent work completed',
    activity_body: 'Completed: USER-30032 · t3code',
    alert_id: JSON.stringify([ENV1, 'thread-1', 'completed', '2026-12-15T11:00:00Z']),
    alert_group: JSON.stringify([ENV1, 'thread-1']),
    alert_title: 'USER-30032 收藏关注回归修复',
    alert_body: 'Completed: t3code',
    alert_path: '/threads/' + ENV1 + '/thread-1',
  };
  const content = localPushContentFromReceiveData(JSON.stringify(data));
  assert.equal(content.title, 'USER-30032 收藏关注回归修复');
  assert.equal(content.body, 'Completed: t3code');
  assert.equal(content.threadId, 'thread-1');
  const wrapped = localPushContentFromReceiveData(JSON.stringify({ notification: { title: 'Thread A', body: 'Failed: proj' } }));
  assert.equal(wrapped.title, 'Thread A');
  assert.equal(wrapped.body, 'Failed: proj');
});
