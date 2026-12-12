import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

// This platform-neutral ArkTS contract intentionally uses no OS APIs.
const path = new URL('../entry/src/main/ets/push/NotificationRoute.ets', import.meta.url);
const source = stripTypeScriptTypes(readFileSync(path, 'utf-8'));
const { notificationRouteFromFields, parseNotificationRoute, remoteNotificationId } = await import(
  'data:text/javascript;base64,' + Buffer.from(source).toString('base64')
);
const environmentId = 'work:relay/a';
const threadId = 't3:thread#42';
const eventId = JSON.stringify([environmentId, threadId, 'completed', 5]);

test('round-trips an OS Want tap and atomic queued route', () => {
  const expected = { environmentId, threadId, eventId };
  assert.deepEqual(notificationRouteFromFields({
    t3_environment_id: environmentId,
    t3_thread_id: threadId,
    t3_event_id: eventId,
  }), expected);
  assert.deepEqual(parseNotificationRoute(JSON.stringify(expected)), expected);
});

test('accepts existing AGC alert data and decodes URI segments individually', () => {
  assert.deepEqual(notificationRouteFromFields({
    alert_group: JSON.stringify([environmentId, threadId]),
    alert_id: eventId,
    alert_path: '/threads/' + encodeURIComponent(environmentId) + '/' + encodeURIComponent(threadId),
    alert_title: 'Finished',
  }), { environmentId, threadId, eventId });
  assert.deepEqual(notificationRouteFromFields({
    alert_path: '/threads/' + encodeURIComponent(environmentId) + '/' + encodeURIComponent(threadId),
  }), { environmentId, threadId, eventId: '' });
});

test('does not choose a target when redundant fields disagree', () => {
  assert.equal(notificationRouteFromFields({
    t3_environment_id: 'other',
    t3_thread_id: threadId,
    alert_group: JSON.stringify([environmentId, threadId]),
  }), null);
  assert.equal(notificationRouteFromFields({
    environmentId,
    threadId: 'other',
    alert_id: eventId,
  }), null);
});

test('aggregate and malformed routes do not select any thread', () => {
  assert.equal(notificationRouteFromFields({
    alert_path: '/',
    alert_id: JSON.stringify([[environmentId, threadId, 'completed', 5], ['b', 'c', 'failed', 7]]),
  }), null);
  assert.equal(notificationRouteFromFields({ alert_path: '/threads/%XX/a' }), null);
  assert.equal(parseNotificationRoute('{oops'), null);
});

test('a legacy thread-only click retains an unbound target for explicit UI feedback', () => {
  assert.deepEqual(notificationRouteFromFields({ thread_id: threadId }), {
    environmentId: '', threadId, eventId: '',
  });
});

test('remote replacements are scoped by environment, thread, and event', () => {
  const route = { environmentId, threadId, eventId };
  const id = remoteNotificationId(route);
  assert.ok(id >= 100000000 && id < 2100000000);
  assert.equal(remoteNotificationId({ ...route }), id);
  assert.notEqual(remoteNotificationId({ ...route, eventId: 'next-event' }), id);
  assert.notEqual(remoteNotificationId({ ...route, threadId: 'other' }), id);
  assert.notEqual(remoteNotificationId({ ...route, environmentId: 'other' }), id);
  assert.equal(remoteNotificationId({ ...route, eventId: '' }), undefined);
  assert.equal(remoteNotificationId({ ...route, environmentId: '' }), undefined);
});

async function testClass(relativeFile, from, to, className, globals) {
  const file = readFileSync(new URL(relativeFile, import.meta.url), 'utf-8');
  const start = file.indexOf(from);
  const end = file.indexOf(to, start);
  assert.ok(start >= 0 && end > start);
  const code = 'return ' + stripTypeScriptTypes('(class ' + className + ' {\n' + file.slice(start, end) + '})');
  return new Function(...Object.keys(globals), code)(...Object.values(globals));
}

const Index = await testClass('../entry/src/main/ets/pages/Index.ets',
  '  private finishNotificationRoute(', '  aboutToDisappear()', 'Index', { parseNotificationRoute });

function mockIndex() {
  const index = new Index();
  const opened = [];
  const errors = [];
  const pairedEnv = (id) => ({ environmentId: id, httpBaseUrl: 'https://example.invalid' });
  const setTap = (id, thread, tapSequence) => {
    index.pendingNotificationRoute = JSON.stringify({ environmentId: id, threadId: thread, tapSequence });
  };
  Object.assign(index, {
    notificationRouteReady: true, notificationRouteInFlight: false,
    phase: 'connected', activeEnv: pairedEnv('A'), threadStore: {},
    showNotificationRouteUnavailable: (error) => errors.push(error),
    setActiveEnvironment: (env) => { index.activeEnv = env; },
    restoreRecentThreads: () => {},
    handleSelectThread: async (thread) => { opened.push([index.activeEnv.environmentId, thread]); },
    scheduleNotificationRouteRetry: () => { index.retries = (index.retries ?? 0) + 1; },
  });
  return { index, opened, errors, setTap, pairedEnv };
}

test('socket failure keeps its route queued until the exact environment reconnects', async () => {
  const { index, opened, setTap, pairedEnv } = mockIndex();
  index.ensureAuthServices = () => ({
    restoreSaved: async (id) => pairedEnv(id),
    activateSaved: async () => true,
  });
  index.connectWithEnvironment = async () => { index.phase = 'disconnected'; index.threadStore = null; };
  setTap('B', 'target', 1);
  const raw = index.pendingNotificationRoute;
  await index.consumeNotificationRoute();
  assert.equal(index.pendingNotificationRoute, raw);
  assert.deepEqual(opened, []);
  Object.assign(index, { phase: 'connected', threadStore: {} });
  await index.consumeNotificationRoute();
  assert.deepEqual(opened, [['B', 'target']]);
  assert.equal(index.pendingNotificationRoute, '');
});

test('a newer tap supersedes a slow saved-credential lookup', async () => {
  const { index, opened, setTap, pairedEnv } = mockIndex();
  let finishRestore;
  const activated = [];
  index.ensureAuthServices = () => ({
    restoreSaved: () => new Promise(resolve => { finishRestore = resolve; }),
    activateSaved: async (id) => { activated.push(id); return true; },
  });
  setTap('B', 'old', 1);
  const consuming = index.consumeNotificationRoute();
  setTap('A', 'new', 2);
  finishRestore(pairedEnv('B'));
  await consuming;
  await new Promise(resolve => setImmediate(resolve));
  assert.deepEqual(activated, ['A']);
  assert.deepEqual(opened, [['A', 'new']]);
  assert.equal(index.pendingNotificationRoute, '');
});

test('missing credential terminates explicitly; a credential-store failure does not consume the tap', async () => {
  const { index, opened, errors, setTap } = mockIndex();
  index.ensureAuthServices = () => ({ restoreSaved: async () => { throw Error('transient'); } });
  setTap('B', 'target', 1);
  await index.consumeNotificationRoute();
  assert.equal(index.retries, 1);
  assert.notEqual(index.pendingNotificationRoute, '');
  index.ensureAuthServices = () => ({ restoreSaved: async () => null });
  await index.consumeNotificationRoute();
  assert.deepEqual(opened, []);
  assert.match(errors[0], /Pair with the notification/);
  assert.equal(index.pendingNotificationRoute, '');
});

test('expired B cannot change the persisted active credential away from valid A', async () => {
  const file = readFileSync(new URL('../entry/src/main/ets/auth/PairingAuth.ets', import.meta.url), 'utf-8');
  const methods = file.slice(file.indexOf('  async resume()'), file.indexOf('  /**\n   * Whether a credential')) +
    file.slice(file.indexOf('  async restoreSaved('), file.indexOf('  /** Remove a saved'));
  const code = 'return ' + stripTypeScriptTypes('(class PairingAuth {\n' + methods + '})');
  const Auth = new Function('deriveWsBaseUrl', 'DpopSigner', code)(x => x, {});
  const auth = new Auth();
  const row = (id, delta) => ({
    environmentId: id, expiresAtMs: Date.now() + delta, httpBaseUrl: 'https://example.invalid',
    accessToken: 'dummy', tokenType: 'Bearer',
  });
  const rows = [row('A', 60000), row('B', -60000)];
  let active = 'A';
  auth.store = {
    list: async () => rows,
    load: async () => rows.find(x => x.environmentId === active),
    setActive: async id => { active = id; return rows.find(x => x.environmentId === id); },
  };
  assert.equal(await auth.resumeSaved('B'), null);
  assert.equal(active, 'A');
  assert.equal((await auth.resume()).environmentId, 'A');
});

test('a reconnected socket for the exact same environment can consume the tap during persistence', async () => {
  const { index, opened, setTap } = mockIndex();
  let finishActivation;
  index.ensureAuthServices = () => ({
    activateSaved: () => new Promise(resolve => { finishActivation = resolve; }),
  });
  setTap('A', 'target', 1);
  const consuming = index.consumeNotificationRoute();
  index.threadStore = { reconnected: true };
  finishActivation(true);
  await consuming;
  assert.deepEqual(opened, [['A', 'target']]);
  assert.equal(index.pendingNotificationRoute, '');
});
