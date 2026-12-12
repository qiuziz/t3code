import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/auth/HarmonyPilotEnrollmentCoordinator.ets', import.meta.url), 'utf8');
const { HarmonyPilotEnrollmentCoordinator } = await import('data:text/javascript;base64,' +
  Buffer.from(stripTypeScriptTypes(source)).toString('base64'));

const binding = { ownerId: 'owner-A', environmentId: 'env-A', installationId: 'install-A', issuer: 'https://push.example.test' };
const proof = { ...binding, kind: 'dedicated-push-pilot', ticket: 't'.repeat(43), binder: 'b'.repeat(43), pushToken: 'synthetic-push-token' };
const grant = 'g'.repeat(43);

function fixture(opts = {}) {
  const seen = [];
  let permission = 'granted';
  let saved = opts.saved;
  const rest = {
    async load() { seen.push('load'); return saved ? { status: 'loaded', secrets: saved } : { status: 'missing' }; },
    async storeAfterRegistration(secrets) {
      seen.push('store'); if (opts.storeFail) return 'unavailable';
      saved = secrets; return 'stored';
    },
    async clearAfterConfirmedRevocation(secrets) {
      seen.push('clear'); assert.deepEqual(secrets, saved);
      if (opts.clearFail) return 'unavailable';
      saved = undefined; return 'cleared';
    },
  };
  const wire = {
    async register(payload) { seen.push('register'); assert.deepEqual(payload, proof);
      return opts.register ? opts.register() : { outcome: 'registered', deviceGrant: grant };
    },
    async activate(payload) { seen.push('activate');
      assert.deepEqual(payload, {...binding, kind: 'dedicated-push-pilot', binder: proof.binder, deviceGrant: grant});
      return opts.activate ? opts.activate() : { outcome: 'active' };
    },
    async status(payload) { seen.push('status');
      assert.deepEqual(payload, {...binding, kind: 'dedicated-push-pilot', binder: proof.binder, deviceGrant: grant});
      return opts.status ? opts.status() : { outcome: 'active' };
    },
    async revoke(payload) { seen.push('revoke');
      assert.deepEqual(payload, {...binding, kind: 'dedicated-push-pilot', binder: proof.binder, deviceGrant: grant});
      return opts.revoke ? opts.revoke() : { outcome: 'revoked' };
    },
  };
  const permissions = { async read() { return permission; } };
  const coordinator = new HarmonyPilotEnrollmentCoordinator(binding, wire, rest, permissions);
  return { coordinator, seen, setPermission: value => { permission = value; },
    readSaved: () => saved, rest, wire, permissions };
}

test('no OS permission, unknown permission, or wrong binding does not send a registration', async () => {
  const f = fixture();
  for (const mismatch of [{ownerId:'other'}, {environmentId:'other'}, {installationId:'other'}, {issuer:'https://other.test'}]) {
    assert.equal(await f.coordinator.enroll({...proof, ...mismatch}), 'invalid-binding');
  }
  for (const status of ['denied', 'unknown']) {
    f.setPermission(status);
    assert.equal(await f.coordinator.enroll(proof), 'permission-required');
  }
  assert.deepEqual(f.seen, []);
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
});

test('exact confirmed persistence and binding suppress only one local fallback; explicit disable drops readiness immediately', async () => {
  const f = fixture();
  assert.equal(await f.coordinator.enroll(proof), 'registered');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), true);
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'denied'), false);
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'unknown'), false);
  assert.equal(f.coordinator.hasConfirmedRemote({...binding, environmentId:'other'}, 'granted'), false);
  assert.equal(f.coordinator.hasConfirmedRemote({...binding, installationId:'other'}, 'granted'), false);
  assert.equal(await f.coordinator.disable({...binding, installationId:'other'}), 'invalid-binding');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), true);
  const disable = f.coordinator.disable(binding);
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.equal(await disable, 'revoked');
  assert.deepEqual(f.seen, ['load', 'register', 'store', 'activate', 'load', 'revoke', 'load', 'clear']);
});

test('known grant is revoked if OS permission shuts off during registration', async () => {
  let f;
  f = fixture({ register: () => {
    f.setPermission('denied');
    return { outcome: 'registered', deviceGrant: grant };
  }});
  assert.equal(await f.coordinator.enroll(proof), 'revoked');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.deepEqual(f.seen, ['load', 'register', 'store', 'revoke', 'load', 'clear']);
});

test('explicit disable wins over in-flight enrollment, even when OS permission remains on', async () => {
  let resolve, started;
  const called = new Promise(r => started = r);
  const f = fixture({ register: () => new Promise(r => { resolve = r; started(); }) });
  const pending = f.coordinator.enroll(proof);
  await called;
  assert.equal(await f.coordinator.enroll(proof), 'busy');
  assert.equal(await f.coordinator.disable(binding), 'busy');
  resolve({ outcome: 'registered', deviceGrant: grant });
  assert.equal(await pending, 'revoked');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
});

test('lost stage reply permits only exact explicit retry; before activation remains safe for local', async () => {
  let attempt = 0;
  const f = fixture({ register: () => ({ outcome: ++attempt === 1 ? 'unconfirmed' : 'registered', deviceGrant: grant }) });
  assert.equal(await f.coordinator.enroll(proof), 'unconfirmed');
  assert.equal(f.coordinator.canUseLocalFallback(binding), true);
  assert.equal(await f.coordinator.enroll({...proof, ticket:'w'.repeat(43)}), 'unconfirmed');
  assert.equal(await f.coordinator.enroll(proof), 'registered');
  assert.deepEqual(f.seen, ['load', 'register', 'load', 'register', 'store', 'activate']);
});

test('activation holds exact fallback synchronously before sending; ambiguous result survives until authoritative readback', async () => {
  let f;
  f = fixture({ activate: () => {
    assert.equal(f.coordinator.canUseLocalFallback(binding), false);
    assert.equal(f.coordinator.canUseLocalFallback({...binding, environmentId:'other'}), true);
    assert.ok(f.readSaved(), 'persist before activation');
    return { outcome: 'unconfirmed' };
  }});
  assert.equal(await f.coordinator.enroll(proof), 'unconfirmed');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.equal(f.coordinator.canUseLocalFallback(binding), false);
  assert.equal(await f.coordinator.reconcile(binding, true), 'registered');
  assert.equal(f.coordinator.canUseLocalFallback(binding), false);
});

test('restart initially holds local; staged readback alone cannot reopen it if revoke is ambiguous', async () => {
  let attempt = 0;
  const f = fixture({ saved:{binder:proof.binder, deviceGrant:grant}, status: () => ({ outcome: 'staged' }),
    revoke: () => ({ outcome: ++attempt === 1 ? 'unconfirmed' : 'revoked' }) });
  const restart = new HarmonyPilotEnrollmentCoordinator(binding, f.wire, f.rest, f.permissions);
  assert.equal(restart.canUseLocalFallback(binding), false);
  assert.equal(await restart.reconcile(binding, true), 'unconfirmed');
  assert.equal(restart.canUseLocalFallback(binding), false);
  assert.equal(await restart.disable(binding), 'revoked');
  assert.equal(restart.canUseLocalFallback(binding), true);
});

test('restart with previously opted-out Settings choice revokes, never restores active UI', async () => {
  const f = fixture({ saved:{binder:proof.binder, deviceGrant:grant} });
  assert.equal(await f.coordinator.reconcile(binding, false), 'revoked');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.deepEqual(f.seen, ['load','revoke','load','clear']);
});

test('failed secure save rolls back; ambiguous revocation keeps an exact retry proof and blocks enable', async () => {
  let retries = 0;
  const f = fixture({ storeFail: true, revoke: () => ({ outcome: retries++ === 0 ? 'unconfirmed' : 'revoked' }) });
  assert.equal(await f.coordinator.enroll(proof), 'unconfirmed');
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.equal(await f.coordinator.enroll(proof), 'unconfirmed');
  assert.equal(await f.coordinator.disable(binding), 'revoked');
  assert.deepEqual(f.seen, ['load', 'register', 'store', 'revoke', 'revoke', 'load']);
});

test('old secure record does not show remote active on restart or permit overwrite', async () => {
  const f = fixture({ saved:{binder:proof.binder, deviceGrant:grant} });
  assert.equal(f.coordinator.hasConfirmedRemote(binding, 'granted'), false);
  assert.equal(await f.coordinator.enroll(proof), 'unconfirmed');
  assert.deepEqual(f.seen, ['load']);
  assert.equal(await f.coordinator.disable(binding), 'revoked');
});

test('lost revoke reply preserves stored proof; remote ack alone cannot claim local cleanup', async () => {
  let retries = 0;
  const f = fixture({ clearFail: true, revoke: () => ({ outcome: retries++ === 0 ? 'unconfirmed' : 'revoked' }) });
  assert.equal(await f.coordinator.enroll(proof), 'registered');
  assert.equal(await f.coordinator.disable(binding), 'unconfirmed');
  assert.ok(f.readSaved());
  assert.equal(await f.coordinator.disable(binding), 'cleanup-required');
  assert.ok(f.readSaved());
});

test('form mutation during a permission read cannot substitute another proof or binding', async () => {
  const f = fixture();
  const submitted = {...proof};
  const pending = f.coordinator.enroll(submitted);
  submitted.ownerId = 'different';
  submitted.binder = 'w'.repeat(43);
  assert.equal(await pending, 'registered');
  assert.deepEqual(f.readSaved(), {binder:proof.binder, deviceGrant:grant});
});
