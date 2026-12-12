import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';

const source = readFileSync(new URL('../entry/src/main/ets/pages/Index.ets', import.meta.url), 'utf8');

function index(workspacePage, state = {}) {
  const methods = [...source.matchAll(/^  (?:private )?(?:onBackPress|isWorkspacePageVisible)\(\): boolean \{[\s\S]*?\n  \}/gm)]
    .map((match) => match[0]).join('\n');
  const index = vm.runInNewContext(stripTypeScriptTypes('class Index {\n' + methods + '\n}\nnew Index();'));
  return Object.assign(index, {
    workspacePage, selectedThreadId: 'read-only-thread', left: 0, threadPromptReview: null,
    leaveThread() { this.left++; this.selectedThreadId = ''; },
    ...state,
  });
}

test('first completed Back leaves a visible thread even with legacy Chats workspace marker', () => {
  const view = index('threads');
  assert.equal(view.onBackPress(), true);
  assert.equal(view.left, 1);
  assert.equal(view.selectedThreadId, '');
});

test('visible settings, pull requests, issues, and usage still close before the thread', () => {
  for (const page of ['settings', 'pull-requests', 'issues', 'usage']) {
    const view = index(page);
    assert.equal(view.onBackPress(), true);
    assert.equal(view.workspacePage, '');
    assert.equal(view.left, 0);
    assert.equal(view.onBackPress(), true);
    assert.equal(view.left, 1);
  }
  let settingsBack = 0;
  const view = index('settings', { settingsBackHandler: () => { settingsBack++; return true; } });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.workspacePage, 'settings');
  assert.equal(settingsBack, 1);
  assert.equal(view.left, 0);
});

test('visible file, diff and terminal overlays and a thread sheet consume Back first', () => {
  for (const visible of ['filesVisible', 'diffVisible', 'terminalVisible']) {
    const view = index('threads', { [visible]: true, syncTerminalSessionsFromStore() {} });
    assert.equal(view.onBackPress(), true);
    assert.equal(view[visible], false);
    assert.equal(view.left, 0);
  }
  const view = index('', { threadViewBackHandler: () => true });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.left, 0);
});

test('notification routing leaves the thread in the canonical Chats lane', () => {
  const route = source.split('private async consumeNotificationRoute(): Promise<void> {')[1]
    .split('aboutToDisappear(): void {')[0];
  assert.match(route, /this\.workspacePage = '';[\s\S]*?void this\.handleSelectThread\(route\.threadId\);/);
  assert.doesNotMatch(route, /this\.workspacePage = 'threads'/);
  const view = index('');
  assert.equal(view.onBackPress(), true);
  assert.equal(view.left, 1);
});

test('Back dismisses visible prompt review before any workspace or thread change', () => {
  const view = index('', { threadPromptReview: { prompt: 'draft preview' } });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.threadPromptReview, null);
  assert.equal(view.selectedThreadId, 'read-only-thread');
  assert.equal(view.left, 0);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.left, 1);
});

test('Workflows closes timeline first, then returns to Chats without leaving the primary thread', () => {
  let hasTimeline = true;
  const view = index('workflows', {
    workflowRunsBackHandler: () => {
      if (!hasTimeline) return false;
      hasTimeline = false;
      return true;
    },
  });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.workspacePage, 'workflows');
  assert.equal(hasTimeline, false);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.workspacePage, '');
  assert.equal(view.left, 0);
});
