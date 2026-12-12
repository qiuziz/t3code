import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const src = readFileSync(new URL('../entry/src/main/ets/auth/HarmonyPilotOwnerBootstrap.ets', import.meta.url), 'utf8');

test('private owner UI surfaces only the install binding and binder hash; applies durable exact consent', async () => {
  const calls = [];
  const assets = new Map();
  const bits = new Map();
  let entropy = 0;
  class Store {
    constructor(binding, seed = false) {
      this.key = JSON.stringify([binding, seed]);
      calls.push(['store', binding, seed]);
    }
    async load() {
      return assets.has(this.key) ? { status: 'loaded', secrets: assets.get(this.key) } : { status: 'missing' };
    }
    async storeAfterRegistration(pair) { assets.set(this.key, pair); return 'stored'; }
  }
  class Coordinator {
    async enroll(proof) { calls.push(['enroll', proof]); return 'registered'; }
    async disable(binding) { calls.push(['disable', binding]); return 'revoked'; }
    async reconcile(binding, desired) { calls.push(['reconcile', binding, desired]); return 'unverified'; }
    canUseLocalFallback() { return false; }
  }
  const peek = { status: 'ready', token: 'vendor-token-internal' };
  const mock = {
    preferences: { getPreferencesSync: () => ({
      putSync: (key, bit) => bits.set(key, bit),
      getSync: (key, fallback) => bits.get(key) ?? fallback,
      flush: async () => { calls.push(['flush']); },
    }) },
    cryptoFramework: { createRandom: () => ({ generateRandomSync: (n) => ({data: new Uint8Array(n).fill(++entropy)}) }) },
    base64UrlEncode: (bytes) => Buffer.from(bytes).toString('base64url'),
    sha256: async (bytes) => new Uint8Array(createHash('sha256').update(bytes).digest()),
    getCachedPushRegistrationSnapshot: () => peek,
    isNotificationPermissionEnabled: async () => true,
    HarmonyPilotAssetStore: Store, HarmonyPilotEnrollmentCoordinator: Coordinator, HarmonyPilotEnrollmentWire: class {},
  };
  globalThis.__pilotOwnerDeps = mock;
  try {
    async function load(configured, salt) {
      let input = src.replace(/^import .*;\n/gm, '');
      if (configured) input = input.replace("const ISSUER: string = '';", "const ISSUER: string = 'https://push.example.test';")
        .replace("const OWNER: string = '';", "const OWNER: string = 'owner-test';")
        .replace("const ENVIRONMENT: string = '';", "const ENVIRONMENT: string = 'env-test';");
      const inject = 'const {' + Object.keys(mock).join(',') + '} = globalThis.__pilotOwnerDeps;\n';
      return import('data:text/javascript;base64,' + Buffer.from(inject + stripTypeScriptTypes(input) + '\n// ' + salt).toString('base64'));
    }
    const closed = await load(false, 'closed');
    assert.equal(await closed.ownerPilotBootstrap.challenge('env-test'), '');
    assert.equal(await closed.ownerPilotBootstrap.reconcile({}), 'busy');
    assert.equal(closed.ownerPilotBootstrap.allowsLocal('env-test'), true);
    assert.equal(calls.length, 0);
    const opened = await load(true, 'open');
    assert.equal(await opened.ownerPilotBootstrap.challenge('env-other'), '');
    assert.equal(await opened.ownerPilotBootstrap.submit({}, 'env-test', 'a'.repeat(43)), 'unverified');
    assert.equal(entropy, 0);
    const challenge = await opened.ownerPilotBootstrap.challenge('env-test');
    const values = JSON.parse(challenge);
    const {binder, deviceGrant: installationId} = Array.from(assets.values())[0];
    assert.equal(values.installationId, installationId);
    assert.equal(values.binderHash, createHash('sha256').update(binder).digest('hex'));
    assert.ok(!challenge.includes(binder));
    assert.ok(!challenge.includes(peek.token));
    assert.equal(await opened.ownerPilotBootstrap.challenge('env-test'), challenge);
    assert.equal(entropy, 2);
    assert.equal(await opened.ownerPilotBootstrap.submit({}, 'env-test', 'a'.repeat(43)), 'registered');
    assert.equal(bits.get(installationId), true);
    assert.equal(calls.at(-2)[0], 'flush');
    assert.equal(calls.at(-1)[0], 'enroll');
    const restart = await load(true, 'restart');
    assert.equal(await restart.ownerPilotBootstrap.challenge('env-test'), challenge);
    assert.equal(await restart.ownerPilotBootstrap.reconcile({}), 'unverified');
    assert.equal(calls.at(-1)[2], true);
    assert.equal(await restart.ownerPilotBootstrap.reconcile({}, true), 'revoked');
    assert.equal(bits.get(installationId), false);
    assert.equal(restart.ownerPilotBootstrap.allowsLocal('env-other'), true);
  } finally { delete globalThis.__pilotOwnerDeps; }
});
