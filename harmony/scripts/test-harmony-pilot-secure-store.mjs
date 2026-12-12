import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const source = readFileSync(new URL('../entry/src/main/ets/auth/HarmonyPilotAssetStore.ets', import.meta.url), 'utf8');
const assetKeys = ('ALIAS SECRET ACCESSIBILITY REQUIRE_PASSWORD_SET SYNC_TYPE IS_PERSISTENT ' +
  'CONFLICT_RESOLUTION DATA_LABEL_NORMAL_LOCAL_1 RETURN_TYPE').split(' ');
const Tag = Object.fromEntries(assetKeys.map((k,i)=>[k, i+1]));
const ErrorCode={NOT_FOUND:24000002,DUPLICATED:24000003,STATUS_MISMATCH:24000005,SERVICE_UNAVAILABLE:24000001};
const binding={ownerId:'owner-A',environmentId:'env-A',installationId:'install-A',issuer:'https://push.example.test'};
const pair={binder:'b'.repeat(43),deviceGrant:'g'.repeat(43)};

async function fixture() {
  const state={locked:false,passwordSet:true,unavailable:false,copy:(row)=>row,log:[],record:undefined};
  const dup = map => new Map(Array.from(map,([key,value])=>[key,value instanceof Uint8Array ? new Uint8Array(value):value]));
  const mock = {
    Tag, ErrorCode, Accessibility:{DEVICE_UNLOCKED:2}, ReturnType:{ALL:0},
    SyncType:{NEVER:0}, ConflictResolution:{THROW_ERROR:1},
    async add(data) {
      state.log.push(['add',dup(data)]);
      if (state.unavailable) throw {code:ErrorCode.SERVICE_UNAVAILABLE};
      if (state.locked || !state.passwordSet) throw {code:ErrorCode.STATUS_MISMATCH};
      if (state.record) throw {code:ErrorCode.DUPLICATED};
      state.record=dup(data);
      state.record.set(Tag.IS_PERSISTENT,false);
    },
    async query(query) {
      state.log.push(['query',dup(query)]);
      if (state.unavailable) throw {code:ErrorCode.SERVICE_UNAVAILABLE};
      if (state.locked || !state.passwordSet) throw {code:ErrorCode.STATUS_MISMATCH};
      if (!state.record) throw {code:ErrorCode.NOT_FOUND};
      return state.copy([dup(state.record)]);
    },
    async remove(query) {
      state.log.push(['remove',dup(query)]);
      if (state.unavailable) throw {code:ErrorCode.SERVICE_UNAVAILABLE};
      if (state.locked || !state.passwordSet) throw {code:ErrorCode.STATUS_MISMATCH};
      if (!state.record || !Buffer.from(state.record.get(Tag.ALIAS)).equals(Buffer.from(query.get(Tag.ALIAS))) ||
        !Buffer.from(state.record.get(Tag.DATA_LABEL_NORMAL_LOCAL_1)).equals(Buffer.from(query.get(Tag.DATA_LABEL_NORMAL_LOCAL_1)))) {
        throw {code:ErrorCode.NOT_FOUND};
      }
      state.record=undefined;
    },
  };
  const key='__test_asset_'+Math.random().toString(36).slice(2);
  globalThis[key]={mock,sha256: async bytes => new Uint8Array(createHash('sha256').update(bytes).digest())};
  try {
    const text=stripTypeScriptTypes(source)
      .replace("import { asset } from '@kit.AssetStoreKit';", 'const asset=globalThis[' + JSON.stringify(key) + '].mock;')
      .replace("import { sha256 } from '../net/Crypto';", 'const sha256=globalThis[' + JSON.stringify(key) + '].sha256;');
    const {HarmonyPilotAssetStore}=await import('data:text/javascript;base64,'+Buffer.from(text).toString('base64'));
    return {state,HarmonyPilotAssetStore,store:new HarmonyPilotAssetStore(binding)};
  } finally {
    delete globalThis[key];
  }
}

test('secret pair goes in one AssetStore asset; metadata has only fixed alias, guards and nonsecret digest',async()=>{
  const {store,state}=await fixture();
  assert.deepEqual(await store.load(),{status:'missing'});
  assert.equal(await store.storeAfterRegistration({...pair,pushToken:'nope',ticket:'nope'}),'stored');
  assert.deepEqual(await store.load(),{status:'loaded',secrets:pair});
  const write=state.log.find(([op])=>op==='add')[1];
  assert.equal(write.get(Tag.SYNC_TYPE),0);
  assert.equal(write.get(Tag.ACCESSIBILITY),2);
  assert.equal(write.get(Tag.REQUIRE_PASSWORD_SET),true);
  assert.equal(write.get(Tag.CONFLICT_RESOLUTION),1);
  assert.equal(write.has(Tag.IS_PERSISTENT),false);
  assert.deepEqual(JSON.parse(Buffer.from(write.get(Tag.SECRET)).toString()),{revision:1,...binding,...pair});
  assert.deepEqual(Buffer.from(write.get(Tag.DATA_LABEL_NORMAL_LOCAL_1)),createHash('sha256').update(write.get(Tag.SECRET)).digest());
  assert.ok(!Buffer.from(write.get(Tag.ALIAS)).includes(Buffer.from(binding.ownerId)));
});

test('locked, passwordless and unavailable OS do not write/read insecurely',async()=>{
  for(const mode of [{locked:true},{passwordSet:false},{unavailable:true}]){
    const {store,state}=await fixture();
    Object.assign(state,mode);
    assert.equal(await store.storeAfterRegistration(pair),'unavailable');
    assert.deepEqual(await store.load(),{status:'unavailable'});
    assert.equal(await store.clearAfterConfirmedRevocation(pair),'unavailable');
    assert.equal(state.record,undefined);
  }
});

test('no silent overwrite; stale credential cannot clear or see a different scope',async()=>{
  const {store,state,HarmonyPilotAssetStore}=await fixture();
  assert.equal(await store.storeAfterRegistration(pair),'stored');
  for (const alt of [
    {...binding,ownerId:'other'}, {...binding,environmentId:'other'}, {...binding,installationId:'other'},
    {...binding,issuer:'https://different.example.test'},
  ]) {
    const x=new HarmonyPilotAssetStore(alt);
    assert.deepEqual(await x.load(),{status:'unavailable'});
    assert.equal(await x.clearAfterConfirmedRevocation(pair),'conflict');
  }
  assert.equal(await store.storeAfterRegistration({...pair,deviceGrant:'d'.repeat(43)}),'conflict');
  assert.equal(await store.clearAfterConfirmedRevocation({...pair,deviceGrant:'d'.repeat(43)}),'conflict');
  assert.ok(state.record);
  assert.deepEqual(await store.load(),{status:'loaded',secrets:pair});
});

test('foreground clear requires exact record digest and verifies cleared independently',async()=>{
  const {store,state}=await fixture();
  assert.equal(await store.storeAfterRegistration(pair),'stored');
  assert.equal(await store.clearAfterConfirmedRevocation(pair),'cleared');
  assert.deepEqual(await store.load(),{status:'missing'});
  const deletion=state.log.find(([kind])=>kind==='remove')[1];
  assert.deepEqual([...deletion.keys()],[Tag.ALIAS,Tag.DATA_LABEL_NORMAL_LOCAL_1]);
  assert.equal(deletion.get(Tag.DATA_LABEL_NORMAL_LOCAL_1).length,32);
  assert.equal(await store.clearAfterConfirmedRevocation(pair),'conflict');
});

test('unexpected, missing or weak protection metadata never exposes stored data',async()=>{
  for (const [tag,value] of [
    [Tag.SYNC_TYPE,1], [Tag.ACCESSIBILITY,0], [Tag.REQUIRE_PASSWORD_SET,false], [Tag.IS_PERSISTENT,true],
    [Tag.IS_PERSISTENT,undefined], [Tag.ALIAS,new Uint8Array([1])], [Tag.SECRET,new Uint8Array([1])],
    [Tag.DATA_LABEL_NORMAL_LOCAL_1,new Uint8Array(32)],
  ]) {
    const {store,state}=await fixture();
    assert.equal(await store.storeAfterRegistration(pair),'stored');
    state.record.set(tag,value);
    assert.deepEqual(await store.load(),{status:'unavailable'});
  }
  const {store,state}=await fixture();
  assert.equal(await store.storeAfterRegistration(pair),'stored');
  state.copy=rows=>rows.concat(rows);
  assert.deepEqual(await store.load(),{status:'unavailable'});
});

test('password metadata not returned on add readback never claims stored',async()=>{
  const {store,state}=await fixture();
  state.copy=rows=>{rows[0].delete(Tag.REQUIRE_PASSWORD_SET);return rows;};
  assert.equal(await store.storeAfterRegistration(pair),'unavailable');
});

test('invalid local scope or secret delimiters do not touch OS storage',async()=>{
  const {store,state,HarmonyPilotAssetStore}=await fixture();
  assert.equal(await store.storeAfterRegistration({...pair,binder:'s'.repeat(43)+'\n'}),'invalid-input');
  assert.equal(await store.clearAfterConfirmedRevocation({...pair,deviceGrant:'a.b.c'}),'invalid-input');
  const bad=new HarmonyPilotAssetStore({...binding,issuer:binding.issuer+'/url'});
  assert.deepEqual(await bad.load(),{status:'invalid-input'});
  assert.deepEqual(state.log,[]);
});
