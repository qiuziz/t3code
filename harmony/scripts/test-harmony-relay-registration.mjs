import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, randomUUID, sign, verify } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/auth/HarmonyRelayRegistration.ets', import.meta.url), 'utf8');
const { registerHarmonyRelayDevice, unregisterHarmonyRelayDevice } = await import(
  'data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(source)).toString('base64')
);
const issuer = 'https://relay.test';
const session = { source: 'clerk-t3-relay', sessionKey: 'current', subjectJwt: 'fixture.account.jwt' };
const token = 'fixture.relay.jwt';
const issued = {
  access_token: token, token_type: 'DPoP', issued_token_type: 'urn:ietf:params:oauth:token-type:access_token',
  scope: 'mobile:registration', expires_in: 60,
};
const device = {
  deviceId: 'harmony-fixture', label: 'Harmony fixture', appVersion: '0.1.32', pushToken: 'synthetic-agc',
  pushPermissionGranted: true,
  notifyOnApproval: true, notifyOnInput: true, notifyOnCompletion: true, notifyOnFailure: false,
};
function fakePort() {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
  const key = publicKey.export({ format: 'jwk' });
  const log = [];
  let current = session.sessionKey;
  const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
  const decode = (value) => JSON.parse(Buffer.from(value, 'base64url').toString());
  const hash = (value) => createHash('sha256').update(value).digest('base64url');
  const port = {
    currentRelayAccount: async () => session,
    currentSessionKey: () => current,
    async signRelayPost(url, accessToken, method = 'POST') {
      const h = encode({typ: 'dpop+jwt', alg: 'ES256', jwk: key});
      const p = encode({htm: method, htu: url, jti: randomUUID(), iat: Math.floor(Date.now() / 1000), ...(accessToken ? {ath: hash(accessToken)} : {})});
      const signed = sign('sha256', Buffer.from(h + '.' + p), {key: privateKey, dsaEncoding: 'ieee-p1363'});
      return h + '.' + p + '.' + signed.toString('base64url');
    },
    async signRelayDelete(url, accessToken) {
      return this.signRelayPost(url, accessToken, 'DELETE');
    },
    async deletePinned(request) {
      const [h, p, signature] = request.headers.dpop.split('.');
      assert.ok(verify('sha256', Buffer.from(h + '.' + p), {key: publicKey, dsaEncoding: 'ieee-p1363'}, Buffer.from(signature, 'base64url')));
      const proof = decode(p);
      assert.deepEqual(decode(h).jwk, key);
      assert.equal(proof.htm, 'DELETE');
      assert.equal(proof.htu, issuer + '/v1/mobile/devices/' + device.deviceId);
      assert.equal(proof.ath, hash(token));
      assert.equal(request.headers.authorization, 'DPoP ' + token);
      assert.equal(request.body, '');
      log.push({request, proof});
      return {status: 200, body: JSON.stringify({ok: true})};
    },
    async postPinned(request) {
      const [h, p, signature] = request.headers.dpop.split('.');
      assert.ok(verify('sha256', Buffer.from(h + '.' + p), {key: publicKey, dsaEncoding: 'ieee-p1363'}, Buffer.from(signature, 'base64url')));
      assert.deepEqual(decode(h).jwk, key);
      const proof = decode(p);
      assert.equal(proof.htm, 'POST');
      assert.equal(proof.htu, request.url);
      log.push({request, proof});
      if (request.url.endsWith('/dpop-token')) {
        assert.equal(request.headers.authorization, undefined);
        const body = new URLSearchParams(request.body);
        assert.equal(body.get('subject_token'), session.subjectJwt);
        assert.equal(body.get('scope'), 'mobile:registration');
        assert.equal(body.get('resource'), issuer);
        assert.equal(body.get('client_id'), 't3-mobile');
        assert.equal(proof.ath, undefined);
        return {status: 200, body: JSON.stringify(issued)};
      }
      assert.equal(request.url, issuer + '/v1/mobile/devices');
      assert.equal(proof.ath, hash(token));
      assert.equal(request.headers.authorization, 'DPoP ' + token);
      assert.notEqual(log[0].proof.jti, proof.jti);
      const body = JSON.parse(request.body);
      assert.equal(body.platform, 'harmonyos');
      assert.equal(body.pushToken, device.pushToken);
      assert.equal(body.preferences.liveActivitiesEnabled, false);
      assert.equal(body.preferences.notifyOnFailure, false);
      assert.ok(!('pushToStartToken' in body) && !('apsEnvironment' in body) && !('androidApiLevel' in body));
      assert.ok(!request.body.includes(session.subjectJwt));
      return {status: 200, body: '{"ok":true}'};
    },
  };
  return { port, log, signOut: () => { current = ''; } };
}
test('synthetic Clerk subject exchanges narrowly, then the same ES256 key proves only AGC registration', async () => {
  const f = fakePort();
  assert.equal(await registerHarmonyRelayDevice(issuer, device, f.port), 'registered');
  assert.equal(f.log.length, 2);
});
test('cross-origin/credential-bearing issuer, no permission, and Desktop pairing source never contact transport', async () => {
  const f = fakePort();
  for (const bad of ['http://relay.test', 'https://relay.test@wrong.test', 'https://relay.test/foo', 'https://relay.test?next=wrong']) {
    assert.equal(await registerHarmonyRelayDevice(bad, device, f.port), 'invalid-input');
  }
  assert.equal(await registerHarmonyRelayDevice(issuer, {...device, pushPermissionGranted: false}, f.port), 'invalid-input');
  f.port.currentRelayAccount = async () => ({...session, source: 'desktop-bootstrap'});
  assert.equal(await registerHarmonyRelayDevice(issuer, device, f.port), 'account-required');
  assert.equal(f.log.length, 0);
});
test('unexpected token scope, redirect, and account change never POST a registration', async () => {
  for (const options of [{scope: 'environment:connect mobile:registration'}, {token_type: 'Bearer'}, {redirect: true}, {switchAccount: true}]) {
    const f = fakePort();
    const original = f.port.postPinned;
    f.port.postPinned = async (request) => {
      await original(request);
      if (options.switchAccount) f.signOut();
      return {status: options.redirect ? 307 : 200, body: JSON.stringify({...issued, ...options})};
    };
    const actual = await registerHarmonyRelayDevice(issuer, device, f.port);
    assert.equal(actual, options.switchAccount ? 'account-changed' : 'exchange-rejected');
    assert.equal(f.log.length, 1);
  }
});

test('revocation uses a fresh same-key DELETE proof and no Push Kit token', async () => {
  const f = fakePort();
  assert.equal(await unregisterHarmonyRelayDevice(issuer, {sessionKey: session.sessionKey, deviceId: device.deviceId}, f.port), 'unregistered');
  assert.equal(f.log.length, 2);
  assert.notEqual(f.log[0].proof.jti, f.log[1].proof.jti);
  assert.ok(!f.log[1].request.body.includes(device.pushToken));
});

test('revocation refuses another session and rejects non-installation paths without network', async () => {
  const f = fakePort();
  assert.equal(await unregisterHarmonyRelayDevice(issuer, {sessionKey: 'previous', deviceId: device.deviceId}, f.port), 'account-changed');
  assert.equal(await unregisterHarmonyRelayDevice(issuer, {sessionKey: session.sessionKey, deviceId: '../other'}, f.port), 'invalid-input');
  assert.deepEqual(f.log, []);
});

test('revocation stops before sending when sign-out wins the proof race', async () => {
  const f = fakePort();
  const signDelete = f.port.signRelayDelete.bind(f.port);
  f.port.signRelayDelete = async (...args) => {
    const proof = await signDelete(...args);
    f.signOut();
    return proof;
  };
  assert.equal(await unregisterHarmonyRelayDevice(issuer, {sessionKey: session.sessionKey, deviceId: device.deviceId}, f.port), 'account-changed');
  assert.equal(f.log.length, 1);
});

test('an ambiguous delete or redirect does not report notifications disabled', async () => {
  const f = fakePort();
  f.port.deletePinned = async () => ({status: 307, body: JSON.stringify({ok: true})});
  assert.equal(await unregisterHarmonyRelayDevice(issuer, {sessionKey: session.sessionKey, deviceId: device.deviceId}, f.port), 'unregistration-rejected');
});
