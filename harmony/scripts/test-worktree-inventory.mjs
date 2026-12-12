import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = (p) => readFileSync(new URL('../entry/src/main/ets/' + p, import.meta.url), 'utf8');
const source = read('model/WorktreeInventory.ets');
const model = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(source)).toString('base64'));
const ref = (name, worktreePath) => ({ name, worktreePath });
const response = (refs, options = {}) => ({
  isRepo: true, isAtRepositoryRoot: true, nextCursor: null, refs, ...options,
});

test('only read-scoped local refs for the exact canonical project path', () => {
  assert.equal(model.CHECKOUT_REFS_RPC, 'vcs.listRefs');
  assert.deepEqual(model.checkoutRefInput('/fixture/Repo With Spaces'), {
    cwd: '/fixture/Repo With Spaces', refKind: 'local', limit: 50,
  });
  const contracts = readFileSync(new URL('../../apps/server/src/auth/RpcAuthorization.ts', import.meta.url), 'utf8');
  assert.match(contracts, /\[WS_METHODS.vcsListRefs\]: AuthOrchestrationReadScope/);
  const settings = read('pages/SettingsView.ets');
  const component = read('pages/components/WorktreeInventoryView.ets');
  assert.match(settings, /private WorktreesBody\(\)[\s\S]+?WorktreeInventoryView\(\{[\s\S]+?ownerId: this.environmentId/);
  assert.match(component, /this.resolveProject\(projectId\)[\s\S]+?workspaceRoot: string = project.workspaceRoot/);
  assert.match(component, /generation === this.generation && this.client === client && owner === this.ownerId/);
  assert.match(component, /this.permissionExpiresAt > Date.now\(\) && this.resolveProject\(projectId\)\?\.workspaceRoot === workspaceRoot/);
  assert.equal((component.match(/client.request\(/g) ?? []).length, 1);
  assert.match(component, /client.request\(CHECKOUT_REFS_RPC, checkoutRefInput\(workspaceRoot\)\)/);
});

test('branch-associated checkout rows, deduplication, and partial vs real empty', () => {
  assert.deepEqual(model.decodeCheckoutRefs(response([
    ref('main', '/fixture/root'), ref('zoom', '/fixture/checkout'), ref('no-checkout', null),
    { ...ref('origin/foreign', '/fixture/elsewhere'), isRemote: true }, ref('zoom', '/fixture/checkout'),
  ], { nextCursor: 50 })), {
    rows: [{ branch: 'main', path: '/fixture/root' }, { branch: 'zoom', path: '/fixture/checkout' }],
    hasMore: true,
  });
  assert.deepEqual(model.decodeCheckoutRefs(response([ref('no-checkout', null)])), { rows: [], hasMore: false });
  assert.deepEqual(model.decodeCheckoutRefs(response([], { nextCursor: 50 })), { rows: [], hasMore: true });
});

test('unsupported host, missing root proof, corrupt response or unbounded records never look like empty', () => {
  for (const payload of [null, {}, response([], { isAtRepositoryRoot: undefined }),
    response([], { isAtRepositoryRoot: false }), response([], { isRepo: false }),
    response([], { nextCursor: -8 }), response([ref('n', '/fixture/\u202evalue')]),
    response([ref('n', '/fixture/' + 'a'.repeat(4096))]), response(Array(51).fill(ref('n', null)))]) {
    assert.equal(model.decodeCheckoutRefs(payload), null);
  }
});
