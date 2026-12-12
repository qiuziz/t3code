import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';

const source = readFileSync(new URL('../entry/src/main/ets/pages/ThreadList.ets', import.meta.url), 'utf8');

function view() {
  // ArkUI builders cannot execute under Node; exercise actual policy/watcher methods.
  const policy = source.match(/  private swipeActionsEnabled\(\): boolean \{[\s\S]*?\n  \}/)?.[0];
  const watcher = source.match(/  private onSwipePreferenceChanged\(\): void \{[\s\S]*?\n  \}/)?.[0] ?? '';
  assert.ok(policy);
  return vm.runInNewContext(stripTypeScriptTypes(`
    class ThreadList {
      ${policy}
      ${watcher}
    }
    ThreadList.prototype.closeSwipeActions = function() { this.listScroller.closeAllSwipeActions(); };
    ThreadList.prototype.rebuildListData = function() {};
    new ThreadList();
  `), { });
}

test('screen and fixed sidebar follow preference; a floating drawer keeps its dismissal gesture', () => {
  const list = view();
  for (const [pane, sidebarIsFixed, enabled, expected] of [
    ['screen', false, true, true], ['screen', false, false, false],
    ['sidebar', false, true, false], ['sidebar', false, false, false],
    ['sidebar', true, true, true], ['sidebar', true, false, false],
    ['unknown', true, true, false],
  ]) {
    Object.assign(list, { pane, sidebarIsFixed, swipeGesturesEnabled: enabled });
    assert.equal(list.swipeActionsEnabled(), expected, `${pane} / fixed=${sidebarIsFixed} / enabled=${enabled}`);
  }
});

test('the storage watch closes an already open row when disabling swipes', () => {
  assert.match(source, /@StorageProp\('t3SwipeGesturesEnabled'\) @Watch\('onSwipePreferenceChanged'\)/);
  const list = view();
  let closes = 0;
  Object.assign(list, { pane: 'screen', listScroller: { closeAllSwipeActions() { closes++; } } });
  for (const enabled of [true, false, true]) {
    list.swipeGesturesEnabled = enabled;
    list.onSwipePreferenceChanged();
  }
  assert.equal(closes, 1);
});

test('cached row registration is rebuilt across transport and capability changes', () => {
  for (const prop of ['threadSettlementSupported', 'threadSnoozeSupported', 'threadSwipeAuthorization', 'pane', 'sidebarIsFixed']) {
    assert.match(source, new RegExp("@Prop @Watch\\('onSwipeAvailabilityChanged'\\) " + prop + ':'));
  }
  assert.match(source, /private onSwipeAvailabilityChanged\(\): void \{[\s\S]*?this\.rebuildListData\(\);\n  \}/);
  assert.match(source, /entry\.swipePresentation = this\.threadSwipePolicy\(entry\)/);
  assert.match(source, /entry\.renderKey = threadSwipeRenderKey\(entry\.renderKey, entry\.swipePresentation\)/);
  assert.match(source, /else if \(entry\.swipePresentation !== undefined && entry\.swipePresentation\.primary !== null\)/);
  assert.match(source, /this\.ThreadEndSwipeActions\(entry\);/);
  assert.match(source, /private invokeThreadSwipe\([\s\S]*?const policy: ThreadSwipePolicy = this\.threadSwipePolicy\(entry\)/);
});

function reconnectView() {
  const names = ['swipeActionsEnabled', 'threadSwipePolicy', 'canUseSnoozeAction', 'invokeThreadSwipe', 'commitSnoozeAction'];
  const functions = names.map((name) =>
    source.match(new RegExp('  private ' + name + '\\([^\\n]*\\)[^\\n]* \\{[\\s\\S]*?\\n  \\}'))?.[0]);
  assert.ok(functions.every(Boolean), 'all live guards must be available');
  return vm.runInNewContext(stripTypeScriptTypes('class View {\n' + functions.join('\n') + '\n} new View()'), {
    resolveThreadSwipePolicy: (input) => input.authorization === 'read-only'
      ? { primary: null, secondary: null } : { primary: 'settle', secondary: 'snooze' },
    canShowThreadSnoozeSwipe: () => true,
  });
}

test('reconnect keeps existing native row presentation but offline or revoked actions never dispatch', () => {
  assert.doesNotMatch(source, /@Watch\('onSwipeAvailabilityChanged'\) disconnected:/);
  assert.match(source, /interactionEnabled: !this\.disconnected/);
  assert.match(source, /\.enabled\(this\.interactionEnabled\)/);
  const list = reconnectView();
  const calls = [];
  const thread = { id: 'fixture' };
  const row = { thread, metadata: { rawStatus: 'ready', isSnoozed: false }, variant: 'card' };
  Object.assign(list, {
    pane: 'screen', swipeGesturesEnabled: true, disconnected: false, threadSnoozeSupported: true,
    threadSwipeAuthorization: 'operate', listScroller: { closeAllSwipeActions() {} },
    onSettleThread: () => calls.push('settle'), onUnsettleThread: () => calls.push('unsettle'),
    onUnsnoozeThread: () => calls.push('wake'), onArchiveThread: () => calls.push('archive'),
    openSnoozeSheet: () => calls.push('snooze-sheet'), onSnoozeThread: () => calls.push('snooze-write'),
    closeActionSheet() { this.actionTargetThread = null; },
  });
  const visible = JSON.stringify(list.threadSwipePolicy(row));
  list.disconnected = true;
  assert.equal(JSON.stringify(list.threadSwipePolicy(row)), visible, 'transport phase cannot rekey the current row');
  for (const action of ['settle', 'unsettle', 'unsnooze', 'archive', 'snooze']) list.invokeThreadSwipe(row, action);
  list.actionTargetThread = thread;
  list.commitSnoozeAction('2026-12-10T16:00:00Z');
  assert.deepEqual(calls, []);
  list.disconnected = false;
  list.invokeThreadSwipe(row, 'settle');
  list.invokeThreadSwipe(row, 'snooze');
  list.actionTargetThread = thread;
  list.commitSnoozeAction('2026-12-10T16:00:00Z');
  assert.deepEqual(calls, ['settle', 'snooze-sheet', 'snooze-write']);
  list.threadSwipeAuthorization = 'read-only';
  assert.equal(list.threadSwipePolicy(row).primary, null);
  list.invokeThreadSwipe(row, 'settle');
  list.actionTargetThread = thread;
  list.commitSnoozeAction('2026-12-10T16:00:00Z');
  assert.deepEqual(calls, ['settle', 'snooze-sheet', 'snooze-write']);
  assert.equal((source.match(/this\.onSnoozeThread\(/g) ?? []).length, 1, 'preset, quick-offset and date submit share one live guard');
});

test('only the fixed two-column GridCol opts into sidebar swipe, without changing draft gestures', () => {
  const index = readFileSync(new URL('../entry/src/main/ets/pages/Index.ets', import.meta.url), 'utf8');
  const wideBranch = index.slice(index.indexOf('} else if (this.isWideLayout()) {'));
  assert.match(wideBranch, /GridCol[\s\S]*?ThreadList\(\{[\s\S]*?pane: 'sidebar',\s*sidebarIsFixed: true,/);
  assert.equal((index.match(/sidebarIsFixed: true/g) ?? []).length, 1);
  assert.match(source, /private unsentSwipeActionsEnabled\(\): boolean \{[\s\S]*?this\.pane === 'screen'[\s\S]*?\n  \}/);
  assert.match(source, /entry\.renderKey \+= this\.unsentSwipeActionsEnabled\(\)/);
  assert.match(source, /entry\.kind === 'unsent'\) \{\s*if \(this\.unsentSwipeActionsEnabled\(\)\)/);
});
