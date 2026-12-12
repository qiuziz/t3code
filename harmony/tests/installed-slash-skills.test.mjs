import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
const ets = new URL('../entry/src/main/ets/', import.meta.url);
const read = p => readFileSync(new URL(p, ets), 'utf8');
const src = read('state/ThreadStore.ets');
const catalog = src.slice(src.indexOf('function buildSlashMenuItems('), src.indexOf('/** Favorites keys'));
const build = Function('trimmedText', stripTypeScriptTypes(catalog) + '\nreturn buildSlashMenuItems')(
  value => typeof value === 'string' ? value.trim() : '');
const sku = (name, extras = {}) => ({ name, enabled: true, ...extras });
const provider = (instanceId, skills, extra = {}) => ({ instanceId, enabled: true, installed: true, skills, ...extra });

test('only exact provider and exact cwd advertise installed user-invocable skills', () => {
  const rows = build({ providers: [
    provider('other', [sku('same'), sku('only-other')]),
    provider('owner', [sku('global-but-not-worktree')], { workspaceSnapshots: [
      { cwd: '/repo-long', skills: [sku('sibling')] },
      { cwd: '/repo', skills: [sku(' Same '), sku('same'), sku('disabled', { enabled: false }), sku('agent-only', { userInvocable: false }), { name: 'unknown-enabled' }, sku('worktree')] }
    ] })
  ] }, 'owner', '/repo');
  assert.deepEqual(rows.filter(row => row.kind === 'skill').map(r => [r.name, r.providerInstanceId]), [['Same', 'owner'], ['worktree', 'owner']]);
  assert.deepEqual(rows.filter(row => row.kind === 'command').map(r => r.name), ['model','side','btw','clear']);
});

test('explicit empty snapshot does not leak provider-global skills; absent snapshot uses only exact provider', () => {
  const cfg = { providers: [provider('owner', [sku('global')], { workspaceSnapshots: [{ cwd: '/repo', skills: [] }] }), provider('other', [sku('other')])] };
  assert.deepEqual(build(cfg,'owner','/repo').filter(r => r.kind === 'skill'), []);
  assert.deepEqual(build(cfg,'owner','/no-snapshot').filter(r => r.kind === 'skill').map(r => r.name), ['global']);
  assert.deepEqual(build(cfg,'missing','/repo').filter(r => r.kind === 'skill'), []);
});

test('slash command ordering has built-ins, non-colliding provider commands then skills', () => {
  const cfg = { providers: [provider('owner', [sku('shared')], { slashCommands: [{ name:'cmd-only' }, { name:'shared' }, {name:'model'}] })] };
  assert.deepEqual(build(cfg,'owner','/repo').map(r => [r.kind,r.name]), [
    ['command','model'],['command','side'],['command','btw'],['command','clear'],['command','cmd-only'],['skill','shared']
  ]);
});

test('thread-only slash disclosure uses the same unsent $skill token, draft and dollar remain separate', () => {
  const sheet = read('pages/components/ComposerSlashSheet.ets');
  const thread = read('pages/ThreadView.ets');
  const draft = read('pages/NewTaskDraft.ets');
  assert.match(sheet, /@Prop showSkillsInSlashMenu: boolean = false/);
  assert.match(sheet, /if \(wantSkill && isCommand\)/);
  assert.match(sheet, /if \(!wantSkill && !isCommand && !this\.showSkillsInSlashMenu\)/);
  assert.match(thread, /items: this\.disconnected \? \[\] : this\.slashItems,\s*showSkillsInSlashMenu: true/);
  assert.doesNotMatch(draft, /showSkillsInSlashMenu/);
  const insertion = sheet.slice(sheet.indexOf('export function slashInsertionText('), sheet.indexOf('/** Infer popover mode'));
  const insert = Function(stripTypeScriptTypes(insertion.replaceAll('export function','function')) + '\nreturn slashInsertionText')();
  assert.equal(insert({kind:'skill',name:'safe-fixture'}), '$safe-fixture ');
  assert.equal(insert({kind:'command',name:'model'}), '/model ');
  const preserve = Function(stripTypeScriptTypes(insertion.replaceAll('export function','function'))
    + '\nreturn insertLeadingSlashSkill')();
  assert.equal(preserve('/skill:qa  existing draft', '$qa '), '$qa existing draft');
  assert.equal(preserve('/skill:qa', '$qa '), '$qa ');
  assert.match(sheet, /needle\.startsWith\('skill:'\)/);
  const pop = thread.slice(thread.indexOf('private SlashPopover('),thread.indexOf('private ModelPickerSheetBuilder('));
  assert.match(pop, /this\.emitDraftTextIfChanged\(this\.draftText\)/);
  assert.doesNotMatch(pop, /this\.(onSend|onSendDraft|submit)\(/);
});

test('refresh happens only after slash intent, verifies same thread/provider/cwd and sends no refresh flags', () => {
  const index = read('pages/Index.ets');
  const thread = read('pages/ThreadView.ets');
  assert.match(thread,/!this\.showSlashSheet && value\.startsWith\('\/'\) && !this\.disconnected/);
  assert.match(index,/store === this\.threadStore && owner === this\.activeEnv/);
  assert.match(index,/generation === this\.threadSelectionGeneration && threadId === this\.selectedThreadId/);
  assert.match(index,/currentProvider\.instanceId\.trim\(\) === instanceId/);
  assert.match(index,/cwd === \(this\.selectedThreadWorktreePath \|\| this\.selectedThreadProjectRoot\)/);
  assert.match(src,/const request: ProviderWorkspaceRefreshInput = \{ instanceId: instanceId, cwd: cwd \}/);
  assert.match(src,/request\('server\.refreshProviders', request\)/);
});
