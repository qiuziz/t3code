import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import { test } from 'node:test';
const root = new URL('../entry/src/main/', import.meta.url);
const read = file => readFileSync(new URL(file, root), 'utf8');
const source = stripTypeScriptTypes(read('ets/model/ThreadPromptLink.ets'));
const m = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
const path = 't3code://threads/env-A/mcp%3Athread1?prompt=';
const link = { environmentId: 'env-A', threadId: 'mcp:thread1', prompt: 'Hello 你好\nhow are you?' };
test('matches only the pinned upstream app-URI prompt-only subset', () => {
  assert.deepEqual(m.decodeThreadPromptLink(path + 'Hello+%E4%BD%A0%E5%A5%BD%0Ahow%20are%20you%3F'), link);
  for (const invalid of [
    'https://app.t3.codes/env-A/test?prompt=test',
    't3code://pair?prompt=test', 't3code://new?prompt=test',
    't3code://threads/env-A/%2e%2e?prompt=test',
    't3code://threads/env-A/id%2Fname?prompt=test',
    path + 'test#fragment', path + 'test&prompt=another',
    path + 'test&branch=main', path + 'test&provider=any',
    path + 'test&model=any', path + 'test&send=1',
    path + '%C0%AF', path + '%C3', path + 'a%E2%80%8Bb', path + 'ab%E2%80%AEcd',
    path + 'a%00b', path + '%F3%A0%80%80', path + '\nx', path + 'x'.repeat(8001),
  ]) assert.equal(m.decodeThreadPromptLink(invalid), null, invalid.substring(0, 80));
  assert.equal(m.decodeThreadPromptLink(path + 'x'.repeat(8000)).prompt.length, 8000);
});
test('ephemeral safe state and exact same owner/ID, with no conflicting Want', () => {
  assert.equal(m.exactPromptLinkTarget(link, 'env-B', link.threadId), false);
  assert.equal(m.exactPromptLinkTarget(link, link.environmentId, 'mcp:foreign'), false);
  assert.equal(m.exactPromptLinkTarget(link, link.environmentId, link.threadId), true);
  const wire = JSON.stringify({ link, deadline: 50 });
  assert.deepEqual(m.decodePendingThreadPromptLink(wire, 10), link);
  assert.equal(m.decodePendingThreadPromptLink(wire, 50), null);
  assert.equal(m.decodePendingThreadPromptLink(wire, -40000), null);
  assert.equal(m.allowsThreadPromptWantFields(undefined), true);
  assert.equal(m.allowsThreadPromptWantFields({'ohos.aafwk.param.callerBundleName':'launcher'}), true);
  assert.equal(m.allowsThreadPromptWantFields({environmentId:'env-A', threadId:'else'}), false);
});
test('explicit review rechecks exact selection and refuses nonempty or stale draft before local insertion', () => {
  const index = read('ets/pages/Index.ets');
  const methods = [...index.matchAll(/  private (?:currentThreadAllowsLinkedPrompt|consumeThreadPromptLink|applyThreadPromptReview)\([^\n]*\)[^\n]* \{[\s\S]*?\n  \}/g)].map(x => x[0]).join('\n');
  const Ctor = vm.runInNewContext(stripTypeScriptTypes('class Index {\n' + methods + '\n}\nIndex;'), {
    Date: { now: () => 100 }, exactPromptLinkTarget: m.exactPromptLinkTarget,
    decodePendingThreadPromptLink: m.decodePendingThreadPromptLink,
  });
  const setup = (state = {}) => Object.assign(new Ctor(), {
    pendingThreadPromptLink: JSON.stringify({link, deadline:500}), appForeground:true,
    phase:'connected', activeEnv:{environmentId:link.environmentId,expiresAtMs:600},
    threadStore:{currentThreadId: () => link.threadId}, selectedThreadId:link.threadId,
    workspacePage:'', threadAttachments:[], unsentDraftsStore:{getThreadDraft:()=>''}, threadInitialDraftText:'',
    threadSelectionGeneration:3, connectionEpoch:2, threadSendInFlight:0, threadPromptReview:null,
    threads:[{id:link.threadId}], findThreadSummary: (rows,id)=>rows.find(x=>x.id===id) ?? null,
    showThreadPromptUnavailable(){}, ...state,
  });
  const view = setup();
  view.consumeThreadPromptLink();
  assert.equal(view.threadInitialDraftText, '');
  assert.equal(view.threadPromptReview.prompt, link.prompt);
  view.applyThreadPromptReview();
  assert.equal(view.threadInitialDraftText, link.prompt);
  assert.equal(view.threadPromptReview, null);
  assert.equal(view.pendingThreadPromptLink, '');
  for (const state of [
    {selectedThreadId:'else'},
    {activeEnv:{environmentId:'env-B',expiresAtMs:600}},
    {threadAttachments:[{}]},
    {unsentDraftsStore:{getThreadDraft:()=> 'keep me'}},
    {threadSendInFlight:1}, {workspacePage:'settings'},
  ]) {
    const blocked = setup(state);
    blocked.consumeThreadPromptLink();
    assert.equal(blocked.threadPromptReview, null);
    assert.equal(blocked.threadInitialDraftText, '');
  }
  const stale = setup(); stale.consumeThreadPromptLink(); stale.connectionEpoch++;
  stale.applyThreadPromptReview();
  assert.equal(stale.threadInitialDraftText, '');
  const changed = setup(); changed.consumeThreadPromptLink();
  changed.unsentDraftsStore = {getThreadDraft:()=> 'typed while reviewing'};
  changed.applyThreadPromptReview();
  assert.equal(changed.threadInitialDraftText, '');
  assert.doesNotMatch(methods, /handleSelectThread|handleSend|launchThread|setThreadDraftFor|request\(|setActiveEnvironment|clipboard/);
  const ability = read('ets/entryability/EntryAbility.ets');
  assert.match(ability, /allowsThreadPromptWantFields\(fields\)[\s\S]*?decodeThreadPromptLink\(uri\)/);
  assert.match(ability, /routePairingWant\(want\)[\s\S]*?onNewWant[\s\S]*?routePairingWant\(want\)/);
  assert.match(read('module.json5'), /"host": "threads"/);
  assert.match(read('ets/pages/ThreadPromptLinkReview.ets'), /Review linked prompt/);
});

