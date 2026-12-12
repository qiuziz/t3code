import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const page = (name) => readFileSync(new URL('../entry/src/main/ets/pages/' + name + '.ets', import.meta.url), 'utf-8');
const { resolveThreadSwipePolicy, canShowThreadSnoozeSwipe } = await import(
  'data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(page('components/ThreadListSwipePolicy'))).toString('base64')
);
const input = { variant: 'card', settlementSupported: true, snoozeSupported: true,
  snoozable: true, snoozed: false, authorization: 'operate' };
const resolve = (change = {}) => resolveThreadSwipePolicy({ ...input, ...change });

test('iOS 2.5.0 trailing rule: one primary, optional snooze, no third Archive tile', () => {
  assert.deepEqual(resolve(), { primary: 'settle', secondary: 'snooze' });
  assert.deepEqual(resolve({ variant: 'slim' }), { primary: 'unsettle', secondary: 'snooze' });
  assert.deepEqual(resolve({ settlementSupported: false }), { primary: 'archive', secondary: 'snooze' });
  assert.deepEqual(resolve({ snoozed: true }), { primary: 'unsnooze', secondary: null });
  assert.deepEqual(resolve({ snoozeSupported: false }), { primary: 'settle', secondary: null });
  assert.deepEqual(resolve({ snoozable: false }), { primary: 'settle', secondary: null });
});

test('read-only cannot swipe; triage can settle, snooze or wake but never archive fallback', () => {
  assert.deepEqual(resolve({ authorization: 'read-only' }), { primary: null, secondary: null });
  assert.deepEqual(resolve({ authorization: 'triage', settlementSupported: false }), { primary: null, secondary: null });
  assert.deepEqual(resolve({ authorization: 'triage', snoozed: true }), { primary: 'unsnooze', secondary: null });
  assert.deepEqual(resolve({ authorization: 'triage' }), { primary: 'settle', secondary: 'snooze' });
});

test('actual pending or queued shell states gate Snooze, while a user question is allowed', () => {
  const now = Date.parse('2026-12-09T06:00:00Z');
  const state = {
    pendingApproval: false, pendingRequestKind: '', pendingThreadWait: false, pendingGuestMessageCount: 0,
    runtimeStatus: '', latestUserMessageAt: '', latestRunStartedAt: '', latestRunRequestedAt: '', latestRunCompletedAt: '',
  };
  const isAllowed = (change = {}) => canShowThreadSnoozeSwipe({ ...state, ...change }, now);
  assert.equal(isAllowed(), true);
  for (const change of [{ pendingApproval: true }, { pendingRequestKind: 'approval' },
    { pendingGuestMessageCount: 1 }, { pendingThreadWait: true }, { runtimeStatus: 'queued' },
    { latestUserMessageAt: '2026-12-09T06:02:00Z' }]) assert.equal(isAllowed(change), false);
  assert.equal(isAllowed({ pendingRequestKind: 'user_input' }), true);
  assert.equal(isAllowed({ latestUserMessageAt: '2026-12-09T05:57:59Z' }), true);
  assert.equal(isAllowed({ latestUserMessageAt: '2026-12-09T05:59:59Z',
    latestRunRequestedAt: '2026-12-09T06:00:00Z' }), true);
});

test('ArkUI has trailing-only themed circle actions; displaced commands remain in the long-press menu', () => {
  const threadList = page('ThreadList');
  assert.doesNotMatch(threadList, /ThreadStartSwipeActions|ARCHIVE_SWIPE_BG/);
  assert.equal([...threadList.matchAll(/\.swipeAction\(\{\s*end:/g)].length, 2);
  assert.match(threadList, /return this\.swipeGesturesEnabled && this\.pane !== 'sidebar'/);
  assert.match(threadList, /\.width\(this\.compact \? 28 : 36\)/);
  assert.match(threadList, /\.borderRadius\(this\.compact \? 14 : 18\)/);
  assert.match(threadList, /bgColor: secondary \? IosTheme\.ROW_HOVER_BG : IosTheme\.PRIMARY/);
  const row = page('components/ThreadListComponents');
  assert.match(row, /\.bindContextMenu\(this\.RowContextMenu, ResponseType\.LongPress\)/);
  for (const label of ["'Pin'", "'Mark unread'", "'Archive'"]) assert.ok(row.includes(label));
});
