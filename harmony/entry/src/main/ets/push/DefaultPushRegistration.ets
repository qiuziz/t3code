/**
 * Default remote-push enablement, matching iOS:
 * after install, once an environment is connected and notifications are on,
 * the device announces its push token through that authenticated connection.
 * No settings challenge, ticket, or manual registration.
 */
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { base64UrlEncode } from '../net/Base64Url';
import { T3HttpClient } from '../net/HttpClient';
import { CredentialStore } from '../auth/CredentialStore';
import { PairingAuth, PairedEnvironment } from '../auth/PairingAuth';
import {
  getCachedPushRegistrationSnapshot,
  isNotificationPermissionEnabled,
  refreshPushRegistration,
} from './PushRegistration';

const DOMAIN: number = 0x3200;
const TAG: string = 'DefaultPushRegistration';
const ENVIRONMENT: string = 'ce729c34-8b9a-4187-8ead-7c5f4245d042';
const STORE: string = 't3.push.default';
const INSTALL_KEY: string = 'installationId';

interface HarmonyPushDeviceBody {
  installationId: string;
  pushToken: string;
}

let running: boolean = false;

function installationId(context: common.Context): string {
  const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE });
  const saved: preferences.ValueType = store.getSync(INSTALL_KEY, '');
  if (typeof saved === 'string' && /^[A-Za-z0-9_-]{43}$/.test(saved)) {
    return saved;
  }
  const bytes: Uint8Array = cryptoFramework.createRandom().generateRandomSync(32).data;
  const created: string = base64UrlEncode(bytes);
  bytes.fill(0);
  if (!/^[A-Za-z0-9_-]{43}$/.test(created)) {
    return '';
  }
  store.putSync(INSTALL_KEY, created);
  store.flush();
  return created;
}

export async function announceDefaultPushRegistration(context: common.Context): Promise<void> {
  if (running) {
    return;
  }
  running = true;
  try {
    if (!(await isNotificationPermissionEnabled())) {
      hilog.info(DOMAIN, TAG, 'skip notification permission off');
      return;
    }
    await refreshPushRegistration(context);
    const snapshot = getCachedPushRegistrationSnapshot();
    if (snapshot.status !== 'ready' || snapshot.token.length < 16) {
      hilog.info(DOMAIN, TAG, 'skip push token not ready');
      return;
    }
    const http: T3HttpClient = T3HttpClient.create();
    const pairing: PairingAuth = new PairingAuth(http, CredentialStore.create(context));
    const env: PairedEnvironment | null = await pairing.resume();
    if (env === null || env.environmentId !== ENVIRONMENT) {
      hilog.info(DOMAIN, TAG, 'skip environment not connected');
      http.close();
      return;
    }
    const install: string = installationId(context);
    if (install.length === 0) {
      http.close();
      return;
    }
    let base: string = env.httpBaseUrl;
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    const url: string = `${base}/api/connect/harmony-push-device`;
    const body: HarmonyPushDeviceBody = {
      installationId: install,
      pushToken: snapshot.token,
    };
    const headers: Record<string, string> = {};
    if (env.tokenType.toLowerCase() === 'dpop') {
      const signer = env.dpop;
      if (signer === undefined) {
        hilog.info(DOMAIN, TAG, 'skip dpop signer missing');
        http.close();
        return;
      }
      headers['authorization'] = `DPoP ${env.accessToken}`;
      headers['dpop'] = await signer.createProof({
        method: 'POST',
        url: url,
        accessToken: env.accessToken,
      });
    } else {
      headers['authorization'] = `Bearer ${env.accessToken}`;
    }
    await http.postJson(url, headers, body);
    http.close();
    hilog.info(DOMAIN, TAG, 'announced push registration through connected environment');
  } catch (_caught) {
    hilog.warn(DOMAIN, TAG, 'announce failed');
  } finally {
    running = false;
  }
}
