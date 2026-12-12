import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';

const RCP = "import { rcp } from '@kit.RemoteCommunicationKit';";
const read = name => readFileSync(new URL('../../entry/src/main/ets/auth/' + name + '.ets', import.meta.url), 'utf8');
const moduleUrl = code => 'data:text/javascript;base64,' + Buffer.from(code).toString('base64');

// This bridge exists only in fixtures. All generated module paths and input data are synthetic.
export async function loadRcpProtocol(name, mock) {
  const testKey = '__relay_rcp_fixture_' + Math.random().toString().slice(2);
  globalThis[testKey] = mock;
  try {
    const shared = moduleUrl(stripTypeScriptTypes(read('RelayRcpRequest')).replace(RCP,
      'const rcp = globalThis[' + JSON.stringify(testKey) + '];'));
    const source = stripTypeScriptTypes(read(name)).replace(RCP, '').replace("'./RelayRcpRequest'", JSON.stringify(shared));
    return await import(moduleUrl(source));
  } finally {
    delete globalThis[testKey];
  }
}
