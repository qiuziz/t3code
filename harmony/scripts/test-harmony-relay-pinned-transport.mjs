import assert from 'node:assert/strict';
import { test } from 'node:test';
import { loadRcpProtocol } from './fixtures/relay-rcp-test-loader.mjs';

const origin = 'https://relay.test';
const base = {url: origin + '/v1/client/dpop-token', headers: {'content-type': 'application/x-www-form-urlencoded', dpop:'a.b.c'}, body:'synthetic'};
const registration = {url: origin + '/v1/mobile/devices', headers:{'content-type':'application/json', dpop:'d.e.f', authorization:'DPoP a.b.c'}, body:'{"fixture":true}'};

async function fixture(response) {
  const log = [];
  const mock = {
    Request: class { constructor(...args) { this.args = args; } },
    createSession(config) {
      log.push(['session', config]);
      return {
        async fetch(request) {
          log.push(['fetch', request.args]);
          return response(request.args);
        },
        close() { log.push(['closed']); },
      };
    },
  };
  const {HarmonyRelayPinnedTransport} = await loadRcpProtocol('HarmonyRelayPinnedTransport',mock);
  return { HarmonyRelayPinnedTransport, log };
}
const reply = (statusCode, value) => ({ statusCode, body: new Uint8Array(value.length).buffer, toString:() => value });
test('only stock POST paths with exact headers go over native RCP, no redirects and default TLS', async () => {
  const f = await fixture(() => reply(200, '{"ok":true}'));
  const transport = new f.HarmonyRelayPinnedTransport(origin + '/');
  for (const req of [base, registration]) assert.deepEqual(await transport.postPinned(req), {status:200,body:'{"ok":true}'});
  const config = {requestConfiguration:{transfer:{autoRedirect:false,timeout:{connectMs:4000,transferMs:8000}}}};
  assert.deepEqual(f.log, [base, registration].flatMap(req => [
    ['session', config], ['fetch', [req.url,'POST',req.headers,req.body]], ['closed'],
  ]));
});
test('reject credentialed and non-HTTPS configuration, alternate hosts, and caller-driven headers before a session', async () => {
  const f = await fixture(() => {throw Error('must not fetch');});
  for (const bad of ['http://relay.test','https://relay.test@other.test','https://relay.test:443','https://relay.test/path','https://relay.test..']) {
    assert.equal((await new f.HarmonyRelayPinnedTransport(bad).postPinned(base)).status, 0);
  }
  const transport = new f.HarmonyRelayPinnedTransport(origin);
  for (const bad of [
    {...base,url:'https://other.test/v1/client/dpop-token'}, {...base,url:base.url+'?next=x'},
    {...base,url:origin+'/v1/mobile/live-activities'}, {...base,headers:{...base.headers,authorization:'DPoP a.b.c'}},
    {...base,headers:{...base.headers,cookie:'test'}},
    {...registration,headers:{...registration.headers,authorization:'Bearer a.b.c'}},
    {...registration,headers:{...registration.headers,dpop:'bad\r\nproof'}},
  ]) assert.deepEqual(await transport.postPinned(bad), {status:0,body:''});
  assert.deepEqual(f.log, []);
});
test('307/308 responses do not decode or retry; transport exceptions and oversized bodies are redacted', async () => {
  for (const [fn, expected] of [
    ...[307,308].map(status => [() => ({statusCode:status, toString:() => assert.fail('redirect body decode')}), status]),
    [() => {throw Error('synthetic sensitive detail');},0],
    [() => ({statusCode:200,body:new ArrayBuffer(257),toString:() => assert.fail('oversized body decode')}),0],
  ]) {
    const f = await fixture(fn);
    assert.deepEqual(await new f.HarmonyRelayPinnedTransport(origin).postPinned(registration), {status:expected,body:''});
    assert.equal(f.log.filter(([key])=>key==='fetch').length,1);
    assert.deepEqual(f.log.at(-1), ['closed']);
  }
});

const revocation = {url:origin+'/v1/mobile/devices/install_01-02',headers:{authorization:'DPoP a.b.c',dpop:'d.e.f'},body:''};
test('DELETE binds one literal device segment to the stock path with no body or content-type', async () => {
  const f = await fixture(() => reply(200, '{"ok":true}'));
  const transport = new f.HarmonyRelayPinnedTransport(origin);
  assert.deepEqual(await transport.deletePinned(revocation), {status:200,body:'{"ok":true}'});
  assert.deepEqual(f.log[1], ['fetch', [revocation.url,'DELETE',revocation.headers,undefined]]);
  assert.equal(f.log[0][1].requestConfiguration.transfer.autoRedirect, false);
  assert.equal((await transport.postPinned(revocation)).status,0);
  for (const suffix of ['', '//x', 'a/b', '..', '%2e%2e', 'one%2ftwo', 'one?two', 'x#y', 'x\n', 'x\r','a'.repeat(129)]) {
    const url = origin + '/v1/mobile/devices/' + suffix;
    assert.equal((await transport.deletePinned({...revocation,url})).status,0);
  }
  for (const bad of [
    {...revocation,url:revocation.url.replace('relay.test','other.test')},
    {...revocation,body:'nonempty'},
    {...revocation,headers:{...revocation.headers,'content-type':'application/json'}},
    {...revocation,headers:{...revocation.headers,dpop:'d.e.f\n'}},
  ]) assert.equal((await transport.deletePinned(bad)).status,0);
  assert.equal(f.log.length,3);
});
test('DELETE with 308 never retries, decodes a response, or returns success', async () => {
  const f = await fixture(() => ({statusCode:308,toString:()=>assert.fail('redirect decoded')}));
  assert.deepEqual(await new f.HarmonyRelayPinnedTransport(origin).deletePinned(revocation), {status:308,body:''});
  assert.deepEqual(f.log.map(([key])=>key), ['session','fetch','closed']);
});
