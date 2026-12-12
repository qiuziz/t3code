import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { createInterface } from 'node:readline';
import { test } from 'node:test';

import { loadRcpProtocol } from './fixtures/relay-rcp-test-loader.mjs';

const expected = { ownerId:'owner-A', environmentId:'env-A', installationId:'install-A', issuer:'https://push.example.test' };
const official = 'https://relay.example.test';
const push = 'synthetic-vendor-token-iee';
const proof = { ...expected, kind:'dedicated-push-pilot', ticket:'t'.repeat(43), binder:'b'.repeat(43), pushToken:push };
const grant = 'a'.repeat(43);

function wire(response) {
  const log=[];
  const mock = {
    Request: class { constructor(...args) { this.args=args; } },
    createSession(cfg) {
      log.push(['config',cfg]);
      return {
        fetch: async ({args}) => {
          log.push(['send',args]);
          return response(...args);
        },
        close: () => log.push(['close']),
      };
    },
  };
  return loadRcpProtocol('HarmonyPilotEnrollmentWire',mock).then(({HarmonyPilotEnrollmentWire}) =>
    ({HarmonyPilotEnrollmentWire, transport:new HarmonyPilotEnrollmentWire(expected, official),log}));
}
const native = (statusCode, body) => ({statusCode, body:new TextEncoder().encode(body).buffer, toString:()=>body});

test('dedicated only: independently pinned exact audience, owner, env, installation and secret type', async () => {
  const f = await wire(() => assert.fail('must not send'));
  for (const bad of [
    {...proof, kind:'desktop-bootstrap'}, {...proof, kind:'clerk-t3-relay'},
    {...proof, issuer:official}, {...proof, issuer:expected.issuer+'/v1'}, {...proof, installationId:'other'},
    {...proof, ownerId:'different'}, {...proof, environmentId:'different'}, {...proof, binder:'x'},
    {...proof, binder:'x'.repeat(43)+'\n'}, {...proof, pushToken:'bad\n'}, {...proof, ticket:'a.b.c'},
  ]) assert.deepEqual(await f.transport.register(bad), {outcome:'invalid-input'});
  for (const issuer of [official, 'http://push.example.test', 'https://push.example.test:443','https://push.example.test\n']) {
    const val=new f.HarmonyPilotEnrollmentWire({...expected,issuer},official);
    assert.deepEqual(await val.register({...proof,issuer}), {outcome:'invalid-input'});
  }
  assert.deepEqual(await f.transport.revoke({...proof, deviceGrant:'a.b.c'}), {outcome:'invalid-input'});
  assert.deepEqual(f.log, []);
});

test('stock RCP mechanics are reused; exact dedicated payload and no credential blending', async () => {
  const f = await wire((url) => url.endsWith('register') ? native(200, '{"deviceGrant":"' + grant + '"}') :
    native(200, '{"revoked":true}'));
  const res = await f.transport.register({...proof, desktopBearer:'must-stay-local', officialJwt:'must-stay-local'});
  assert.deepEqual(res, {outcome:'registered',deviceGrant:grant});
  assert.deepEqual(await f.transport.revoke({...proof, deviceGrant:grant}), {outcome:'revoked'});
  const [register,revoke] = f.log.filter(([type]) => type==='send').map(([,v])=>v);
  assert.deepEqual(register.slice(0,3), [expected.issuer+'/v1/pilot/register','POST',{'content-type':'application/json'}]);
  assert.deepEqual(JSON.parse(register[3]), {...expected,ticket:proof.ticket,binder:proof.binder,pushToken:proof.pushToken});
  assert.deepEqual(revoke.slice(0,3), [expected.issuer+'/v1/pilot/revoke','POST',{'content-type':'application/json',authorization:'Bearer '+grant}]);
  assert.deepEqual(JSON.parse(revoke[3]), {...expected,binder:proof.binder});
  assert.deepEqual(f.log.filter(([type])=>type==='config'), Array(2).fill(['config',{requestConfiguration:{
    transfer:{autoRedirect:false, timeout:{connectMs:4000,transferMs:8000}},
  }}]));
});

test('redirect, inconsistent response and network errors stay unconfirmed, with no retry', async () => {
  const results = [
    [() => native(307, ''), 'unconfirmed'], [() => native(308, ''), 'unconfirmed'],
    [() => native(403, ''), 'rejected'], [() => native(200, '{"deviceGrant":"short"}'), 'unconfirmed'],
    [() => native(200, '{"revoked":true} '), 'unconfirmed'], [() => {throw Error('test-only secret');}, 'unconfirmed'],
  ];
  for (const [response,outcome] of results) {
    const f = await wire(response);
    assert.deepEqual(await f.transport.register(proof), {outcome});
    assert.deepEqual(await f.transport.revoke({...proof,deviceGrant:grant}), {outcome});
    assert.deepEqual(f.log.map(([key])=>key), ['config','send','close','config','send','close']);
  }
});

test('real Python fixture interoperates over isolated loopback (RCP mocked, native TLS untested)',
  {skip: !process.env.T3_PILOT_FIXTURE_SOURCE && !process.env.T3_STAGED_PILOT_FIXTURE_SOURCE}, async t => {
    const staged = Boolean(process.env.T3_STAGED_PILOT_FIXTURE_SOURCE);
    const fixtureSource = process.env.T3_STAGED_PILOT_FIXTURE_SOURCE ?? process.env.T3_PILOT_FIXTURE_SOURCE;
    const python = spawn('python3', [fileURLToPath(new URL('./fixtures/launch-pilot-wire-fixture.py', import.meta.url)),
      fixtureSource, staged ? 'staged' : 'classic'], {env:{...process.env,PYTHONDONTWRITEBYTECODE:'1'},stdio:['ignore','pipe','pipe']});
    const done = once(python,'exit');
    t.after(async () => {
      if (python.exitCode === null && python.signalCode === null) python.kill('SIGTERM');
      await done;
    });
    const lines = createInterface({input:python.stdout});
    const [line] = await once(lines,'line', {signal: AbortSignal.timeout(4000)});
    const {port,ticket,binder} = JSON.parse(line);
    assert.ok(Number.isInteger(port) && port>0 && port<65536);
    const lose = new Set(staged ? ['/v1/pilot/register', '/v1/pilot/activate', '/v1/pilot/revoke'] : []);
    const f = await wire((url, method, headers, body) => {
      assert.equal(new URL(url).origin, expected.issuer);
      return new Promise((resolve, reject) => {
        const request = http.request({hostname:'127.0.0.1',port,path:new URL(url).pathname,method,
          headers:{...headers,'Content-Length':Buffer.byteLength(body)},timeout:3000}, response => {
          const chunks = [];
          response.on('data', chunk => chunks.push(chunk));
          response.on('end', () => {
            if (response.statusCode === 200 && lose.delete(new URL(url).pathname)) {
              reject(new Error('synthetic_lost_response'));
            } else resolve(native(response.statusCode,Buffer.concat(chunks).toString('utf8')));
          });
          response.on('error', reject);
        });
        request.on('error',reject);
        request.on('timeout',() => request.destroy(Error('fixture_timeout')));
        request.end(body);
      });
    });
    const pinned = {...proof,ticket,binder};
    if (staged) {
      const ts = readFileSync(new URL('../entry/src/main/ets/auth/HarmonyPilotEnrollmentCoordinator.ets', import.meta.url),'utf8');
      const {HarmonyPilotEnrollmentCoordinator: Coordinator} = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(ts)).toString('base64'));
      let saved;
      let exactProof;
      const rest = {
        load: async () => saved ? {status:'loaded',secrets:saved} : {status:'missing'},
        storeAfterRegistration: async pair => {
          exactProof = {...pinned, deviceGrant: pair.deviceGrant};
          assert.deepEqual(await f.transport.status(exactProof), {outcome:'staged'});
          saved = pair;
          return 'stored';
        },
        clearAfterConfirmedRevocation: async () => { saved = undefined; return 'cleared'; },
      };
      const perm = {read: async () => 'granted'};
      const coordinator = new Coordinator(expected,f.transport,rest,perm);
      assert.equal(await coordinator.enroll(pinned),'unconfirmed'); // server staged request 1; response lost
      assert.equal(coordinator.canUseLocalFallback(expected),true);
      assert.equal(await coordinator.enroll(pinned),'unconfirmed'); // identical 2, status staged 3, activation 4 lost
      assert.equal(coordinator.canUseLocalFallback(expected),false);
      const restored = new Coordinator(expected,f.transport,rest,perm);
      assert.equal(restored.canUseLocalFallback(expected),false);
      assert.equal(await restored.reconcile(expected,true),'registered'); // status active 5
      assert.equal(await restored.disable(expected),'unconfirmed'); // revoke 6 response lost
      assert.equal(restored.canUseLocalFallback(expected),false);
      assert.ok(saved);
      const restarted = new Coordinator(expected,f.transport,rest,perm);
      assert.equal(await restarted.reconcile(expected,false),'revoked'); // exact idempotent revoke 7
      assert.equal(restarted.canUseLocalFallback(expected),true);
      assert.equal(saved,undefined);
      assert.deepEqual(await f.transport.status(exactProof),{outcome:'revoked'}); // 8
      const [exitCode] = await done;
      assert.equal(exitCode,0);
      return;
    }
    const result=await f.transport.register(pinned);
    assert.equal(result.outcome,'registered');
    assert.deepEqual(await f.transport.register(pinned), {outcome:'rejected'});
    const off={...pinned, deviceGrant:result.deviceGrant};
    assert.deepEqual(await f.transport.revoke({...off,binder:'x'.repeat(43)}), {outcome:'rejected'});
    assert.deepEqual(await f.transport.revoke(off), {outcome:'revoked'});
    assert.deepEqual(await f.transport.revoke(off), {outcome:'rejected'});
    const [exitCode] = await done;
    assert.equal(exitCode,0);
  });
