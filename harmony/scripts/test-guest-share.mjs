import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const root = new URL('../entry/src/main/ets/', import.meta.url);
const file = (name) => readFileSync(new URL(name, root), 'utf8');
const model = file('pages/components/GuestShareModel.ets');
const store = file('state/ThreadStore.ets');
const index = file('pages/Index.ets');
const view = file('pages/ThreadView.ets');
const methods = store.slice(store.indexOf('  private requireGuestShareOwner('),
  store.indexOf('  currentBackgroundWork():'));
const { Mock, guestShareCanManage, guestShareReviewState, validateGuestInvite } = await import('data:text/javascript;base64,' +
  Buffer.from(stripTypeScriptTypes(model + '\nconst METHOD_GET_CONFIG="server.getConfig"; const EMPTY_PAYLOAD={};\nexport class Mock {\n' + methods + '\n}')).toString('base64'));
const host = 'guest-fixture.example.invalid';
const sample = 'https://' + host + '/guest#' + 'A'.repeat(24) + '.' + 'B'.repeat(40);
const writable = {authenticated: true, permissions: ['access:write','orchestration:read']};
const result = (url = sample, hostname = host) => ({
  url, share: {host: hostname, expiresAt: new Date(Date.now() + 3600000).toISOString(), messages: []},
});
function fixture() {
  const c = new Mock();
  const trace = [];
  Object.assign(c, {closed: false, openGeneration: 3, activeThreadId: 'fixture', threadSnapshotReceived: true,
    guestShareSnapshotKnown: true, guestShareCreating: false, guestShareState: null,
    api: {
      guestShareSessionState: async () => writable,
      guestShareLinkState: async () => ({linked: true, managedTunnelActive: true, tunnelHostname: host}),
    },
    client: {request: async (method, input) => {
      trace.push([method, input]);
      return method === 'guestShare.create' ? result() : {settings: {guestSharingEnabled: true}};
    }},
  });
  return {c, trace};
}

test('exact read + access-write scopes; authoritative permission list overrides legacy scopes', () => {
  assert.equal(guestShareCanManage(writable), true);
  assert.equal(guestShareCanManage({authenticated: true, scopes: writable.permissions}), true);
  assert.equal(guestShareCanManage({...writable, permissions: [], scopes:writable.permissions}), false);
  assert.equal(guestShareCanManage({authenticated: true, permissions:['orchestration:operate']}), false);
});
test('an invite must be on the exact managed HTTPS host, exact route, and expire within the lease', () => {
  assert.equal(validateGuestInvite(result(), host, Date.now()), sample);
  for (const url of [sample.replace('https', 'http'), sample.replace(host, 'untrusted.example.invalid'),
    sample.replace('/guest#','/pair#'), sample.replace('/guest#','/guest?pair=x#'), sample + '/junk']) {
    assert.equal(validateGuestInvite(result(url), host, Date.now()), '');
  }
  assert.equal(validateGuestInvite(result(sample, 'untrusted.example.invalid'), host, Date.now()), '');
});
test('opening review only reads; explicit create uses exact checked owner and confirms the issued invite', async () => {
  const {c, trace} = fixture();
  const r = await c.reviewGuestShare('fixture');
  assert.deepEqual(r, {hostname: host, active:false, pending:false});
  assert.deepEqual(trace.map(([m])=>m), ['server.getConfig']);
  assert.equal(await c.createGuestShare('fixture', r.hostname, r.active), sample);
  assert.deepEqual(trace.at(-1), ['guestShare.create', {threadId:'fixture'}]);
  assert.equal(trace.filter(([m]) => m === 'guestShare.create').length, 1);
});
test('no invite with missing permission, disconnected/replaced tunnel, or pending guest input', async () => {
  const {c, trace} = fixture();
  c.api.guestShareSessionState = async () => ({authenticated:true, permissions:['orchestration:read']});
  await assert.rejects(c.createGuestShare('fixture', host, false), /cannot create/);
  c.api.guestShareSessionState = async () => writable;
  c.api.guestShareLinkState = async () => ({linked:true, tunnelHostname:host, managedTunnelActive:false});
  await assert.rejects(c.createGuestShare('fixture', host, false), /managed/);
  c.api.guestShareLinkState = async () => ({linked:true, tunnelHostname:host, managedTunnelActive:true});
  c.guestShareState = {...result().share, messages:[{status:'pending'}]};
  await assert.rejects(c.createGuestShare('fixture', host, true), /changed/);
  assert.equal(trace.filter(([m]) => m === 'guestShare.create').length, 0);
});
test('changing the selection during permission checks or RPC result discards the action/result', async () => {
  const {c, trace} = fixture();
  c.api.guestShareSessionState = async () => { c.openGeneration++; return writable; };
  await assert.rejects(c.createGuestShare('fixture', host, false), /original thread/);
  assert.equal(trace.length, 0);
  c.api.guestShareSessionState = async () => writable;
  c.client.request = async (m) => {
    if (m === 'guestShare.create') { c.activeThreadId = 'other'; return result(); }
    return {settings: {guestSharingEnabled: true}};
  };
  await assert.rejects(c.createGuestShare('fixture', host, false), /original thread/);
  assert.equal(c.guestShareState, null);
  assert.match(index, /epoch !== this.connectionEpoch/);
  assert.match(view, /One use, expires in 24 hours/);
  assert.doesNotMatch(view.slice(view.indexOf('private GuestShareReviewPane'), view.indexOf('@Prop backgroundWork')),
    /openURL|setPasteData|setClipboard|console\.|hilog\./);
});

test('guest invite review retains only the minimum status; guest messages and attachments are discarded', () => {
  const state = guestShareReviewState({
    expiresAt:'2026-12-10T12:00:00Z', host,
    messages:[{status:'pending', text:'not kept', attachments:['not kept']}],
  });
  assert.deepEqual(state, {expiresAt:'2026-12-10T12:00:00Z', messages:[{status:'pending'}]});
});
