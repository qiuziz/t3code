import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PairingAuth, PairedEnvironment } from '../auth/PairingAuth';
import { CredentialStore } from '../auth/CredentialStore';
import { T3HttpClient } from '../net/HttpClient';
import { T3WebSocket } from '../net/T3WebSocket';
import { EnvironmentApi } from '../net/EnvironmentApi';
import { ThreadStore, ThreadSummary } from '../state/ThreadStore';
import { RecentThreads, RecentThreadSnapshot, RendererLoadedThreadCache } from '../state/RecentThreads';
import { checkedDurableReadString } from '../pages/components/UiDurablePrefs';
import { RendererWindowScope } from './RendererWindowScope';
import { RendererExternalRouteWitness } from './RendererExternalRouteInbox';
import { RendererRawShellLease, RendererRawShellTap } from './RendererRawShellTap';
import { HarmonyRendererShellRcp, RendererVerifiedShellReceipt, rendererStrictShellTarget } from './HarmonyRendererShellRcp';
import { buildRendererWorkspace, encodeLoadedPage, rendererSafeId } from './RendererWorkspaceView';

interface OriginalRpcEnvelope {
  ok: boolean;
  result?: Object | null;
  error?: string;
}

export class RendererWorkspaceHost {
  private readonly scope: RendererWindowScope;
  private readonly http: T3HttpClient = T3HttpClient.create();
  private readonly auth: PairingAuth;
  private readonly cache: RecentThreads;
  private owner: PairedEnvironment | null = null;
  private cached: RecentThreadSnapshot | null = null;
  private socket: T3WebSocket | null = null;
  private store: ThreadStore | null = null;
  private api: EnvironmentApi | null = null;
  private stopped: boolean = false;
  private initiated: boolean = false;
  private firstFrameSeen: boolean = false;
  private startupFailed: boolean = false;
  private status: string = 'loading';
  private readonly originalShellTap: RendererRawShellTap | null;
  private originalShellLease: RendererRawShellLease | null = null;
  private shellRefreshTimer: number | undefined = undefined;
  private shellRefreshInFlight: boolean = false;
  private shellRefreshPending: boolean = false;
  private reconnectTimer: number | undefined = undefined;

  constructor(scope: RendererWindowScope, ctx: common.UIAbilityContext, originalShellEnabled: boolean = false) {
    this.scope = scope;
    this.originalShellTap = originalShellEnabled ? new RendererRawShellTap() : null;
    this.auth = new PairingAuth(this.http, CredentialStore.create(ctx));
    this.cache = RecentThreads.create(ctx);
  }

  private active(): boolean { return this.scope.isCurrent() && !this.stopped && !this.startupFailed; }

  didDrawFrame(): boolean { return this.firstFrameSeen; }

  frameMounted(): void {
    if (!this.active() || this.firstFrameSeen) { return; }
    this.firstFrameSeen = true;
    hilog.info(0x3201, 'T3Renderer', 'RN root first layout received');
    void this.scope.firstRnFrame().then((saved: boolean): void => {
      if (!this.active()) { return; }
      // A failed disk acknowledgment leaves the durable guard in recovery.
      if (saved) { void this.startNativeOwner(); }
      else { this.status = 'recovery-pending'; }
    });
  }

  private async startNativeOwner(): Promise<void> {
    if (!this.active() || this.initiated) { return; }
    this.initiated = true;
    const read = this.auth.restoreExactRendererBinding();
    const env = read.environment;
    if (read.state !== 'ready' || env === null) {
      this.status = read.state === 'missing-active' ? 'not-paired' : 'saved-owner-unavailable';
      return;
    }
    this.owner = env;
    const disabled = checkedDurableReadString('t3DisabledEnvironmentIds');
    if (disabled === null || disabled.split(',').indexOf(env.environmentId) >= 0) {
      this.status = 'environment-disabled';
      return;
    }
    const api = new EnvironmentApi(this.http, env);
    this.api = api;
    if (this.originalShellTap === null) { this.cached = this.cache.load(env.environmentId, env.httpBaseUrl); }
    else if (rendererStrictShellTarget(env.httpBaseUrl, api.shellSnapshotTarget()) === null) {
      this.status = 'saved-owner-unavailable';
      return;
    }
    this.status = 'connecting';
    // This is the original native transport and reducer, not a new pairer or JS socket.
    const socket = new T3WebSocket({ env: env, auth: this.auth, clientSurface: 'mobile' });
    this.socket = socket;
    socket.onClose((): void => {
      if (!this.active() || this.socket !== socket) { return; }
      const keep = this.store;
      this.releaseOriginalShell();
      this.store = null;
      this.socket = null;
      keep?.close();
      this.status = 'offline';
      this.scheduleReconnect(3000);
    });
    try {
      await socket.connect(); // issues only the normal, fresh same-owner socket ticket
      if (!this.active() || this.socket !== socket) { return; }
      const store = new ThreadStore(socket.client, api, env.environmentId);
      this.store = store;
      if (!this.attachOriginalShell(store, socket, env, api)) { throw new Error('Original renderer shell source unavailable'); }
      await store.start(true); // shell only; never opens/visits a thread
      if (!this.active() || this.socket !== socket || this.store !== store) { return; }
      void store.loadMachineKind();
      this.status = 'connected';
    } catch (_caught) {
      if (!this.active() || this.socket !== socket) { return; }
      this.dropNativeConnection();
      this.status = 'offline';
    }
  }

  private attachOriginalShell(store: ThreadStore, socket: T3WebSocket, env: PairedEnvironment,
    api: EnvironmentApi): boolean {
    const tap = this.originalShellTap;
    if (tap === null) { return true; }
    const current = (): boolean => this.active() && this.firstFrameSeen && this.owner === env &&
      this.socket === socket && this.store === store && env.expiresAtMs > Date.now();
    if (!current()) { return false; }
    const lease = tap.begin(env.environmentId);
    if (lease === null) { return false; }
    this.originalShellLease = lease;
    const read = new HarmonyRendererShellRcp();
    const currentLease = (): boolean => current() && this.originalShellLease === lease;
    return store.observeOriginalRendererShell({
      loadVerifiedSeed: async (): Promise<Object | null> => {
        if (!currentLease()) { return null; }
        const receipt: RendererVerifiedShellReceipt | null = await read.read({
          environmentId: env.environmentId, pairedHttpBaseUrl: env.httpBaseUrl,
          requestedUrl: api.shellSnapshotTarget(), scheme: env.tokenType, accessToken: env.accessToken,
        }, currentLease);
        if (receipt === null || !currentLease() || !tap.offerVerifiedShell(lease, receipt)) { return null; }
        return receipt.snapshot;
      },
      snapshotRequired: (): void => {
        if (currentLease()) {
          this.releaseOriginalShell();
          this.scheduleReconnect(1200);
        }
      },
      onShellUpdated: (): void => {
        if (currentLease()) { this.scheduleShellRefresh(); }
      },
    });
  }

  private clearNativeTimers(): void {
    if (this.shellRefreshTimer !== undefined) {
      clearTimeout(this.shellRefreshTimer);
      this.shellRefreshTimer = undefined;
    }
    if (this.reconnectTimer !== undefined) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = undefined;
    }
    this.shellRefreshPending = false;
  }

  private scheduleShellRefresh(): void {
    if (!this.active() || this.originalShellTap === null || this.originalShellLease === null) { return; }
    if (this.shellRefreshInFlight) {
      this.shellRefreshPending = true;
      return;
    }
    if (this.shellRefreshTimer !== undefined) { return; }
    this.shellRefreshTimer = setTimeout((): void => {
      this.shellRefreshTimer = undefined;
      void this.runShellRefresh();
    }, 600);
  }

  private async runShellRefresh(): Promise<void> {
    const tap = this.originalShellTap;
    const lease = this.readOriginalShellLease();
    const env = this.owner;
    const api = this.api;
    if (tap === null || lease === null || env === null || api === null || this.shellRefreshInFlight) { return; }
    this.shellRefreshInFlight = true;
    this.shellRefreshPending = false;
    try {
      const stillCurrent = (): boolean => this.readOriginalShellLease() === lease && this.owner === env && this.api === api;
      const reader = new HarmonyRendererShellRcp();
      const receipt: RendererVerifiedShellReceipt | null = await reader.read({
        environmentId: env.environmentId,
        pairedHttpBaseUrl: env.httpBaseUrl,
        requestedUrl: api.shellSnapshotTarget(),
        scheme: env.tokenType,
        accessToken: env.accessToken,
      }, stillCurrent);
      if (receipt !== null && stillCurrent()) {
        tap.offerVerifiedShell(lease, receipt);
      }
    } catch (_ignored) {
    } finally {
      this.shellRefreshInFlight = false;
      if (this.shellRefreshPending && this.readOriginalShellLease() === lease) {
        this.shellRefreshPending = false;
        this.scheduleShellRefresh();
      }
    }
  }

  private scheduleReconnect(delayMs: number): void {
    if (!this.active() || !this.firstFrameSeen || this.reconnectTimer !== undefined) { return; }
    if (AppStorage.get<boolean>('t3AppForeground') === false) { return; }
    this.reconnectTimer = setTimeout((): void => {
      this.reconnectTimer = undefined;
      if (!this.active() || this.socket !== null || AppStorage.get<boolean>('t3AppForeground') === false) { return; }
      this.initiated = false;
      void this.startNativeOwner();
    }, delayMs);
  }

  private releaseOriginalShell(): void {
    const lease = this.originalShellLease;
    this.originalShellLease = null;
    if (lease !== null) { this.originalShellTap?.revoke(lease); }
  }

  private readOriginalShellLease(): RendererRawShellLease | null {
    const lease = this.originalShellLease;
    const env = this.owner;
    if (lease === null || env === null || !this.active() || !this.firstFrameSeen ||
      this.socket === null || this.store === null || env.environmentId !== lease.environmentId ||
      env.expiresAtMs <= Date.now()) { return null; }
    return lease;
  }

  originalShellBinding(): string {
    const lease = this.readOriginalShellLease();
    let label: string = this.store !== null ? this.store.environmentLabel().trim() : '';
    const owner = this.owner;
    if (label.length === 0 && owner !== null && owner.httpBaseUrl.length > 0) {
      const m: RegExpMatchArray | null = owner.httpBaseUrl.match(/^https?:\/\/([^\/:]+)/i);
      if (m !== null && m.length > 1 && m[1].length > 0) {
        label = m[1];
      }
    }
    return lease === null ? '' : this.originalShellTap?.binding(lease, label) ?? '';
  }

  readOriginalShell(environmentId: string, generation: number): string {
    const lease = this.readOriginalShellLease();
    return lease === null ? '' : this.originalShellTap?.read(lease, environmentId, generation) ?? '';
  }

  private encodeOriginalNativeWire(payload: Object, env: PairedEnvironment): string {
    const serialized: string = JSON.stringify(payload);
    if (serialized.length > 4 * 1024 * 1024 ||
      serialized.includes(env.accessToken) ||
      /"(?:authorization|accessToken|refreshToken|wsTicket|pairingUrl|dpopProof|privateKey)"\s*:/i.test(serialized)) {
      return '';
    }
    return serialized;
  }

  async readOriginalThread(environmentId: string, threadId: string): Promise<string> {
    const lease = this.readOriginalShellLease();
    const env = this.owner;
    const api = this.api;
    if (lease === null || env === null || api === null ||
      lease.environmentId !== environmentId || !rendererSafeId(threadId)) {
      return '';
    }
    try {
      const snapshot: Object = await api.threadBoundedSnapshot(threadId);
      if (this.readOriginalShellLease() !== lease || this.owner !== env || this.api !== api) {
        return '';
      }
      return this.encodeOriginalNativeWire(snapshot, env);
    } catch (_error) {
      return '';
    }
  }

  async invokeOriginalRpc(environmentId: string, method: string, payloadJson: string): Promise<string> {
    const lease = this.readOriginalShellLease();
    const env = this.owner;
    const socket = this.socket;
    if (lease === null || env === null || socket === null ||
      lease.environmentId !== environmentId ||
      typeof method !== 'string' || !/^[A-Za-z][A-Za-z0-9._-]{1,80}$/.test(method) ||
      typeof payloadJson !== 'string' || payloadJson.length > 2 * 1024 * 1024) {
      const errResp: OriginalRpcEnvelope = { ok: false, error: 'native-rpc-unavailable' }; return JSON.stringify(errResp);
    }
    let payloadObj: object = new Object();
    if (payloadJson.length > 0) {
      try {
        const parsed: Object = JSON.parse(payloadJson) as Object;
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
          const errResp: OriginalRpcEnvelope = { ok: false, error: 'invalid-rpc-payload' }; return JSON.stringify(errResp);
        }
        payloadObj = parsed as object;
      } catch (_parseErr) {
        const errResp: OriginalRpcEnvelope = { ok: false, error: 'invalid-rpc-payload' }; return JSON.stringify(errResp);
      }
    }
    try {
      const value: object = await socket.client.request(method, payloadObj);
      if (this.readOriginalShellLease() !== lease || this.owner !== env || this.socket !== socket) {
        const errResp: OriginalRpcEnvelope = { ok: false, error: 'native-rpc-stale-lease' }; return JSON.stringify(errResp);
      }
      if (method === 'orchestration.dispatchCommand') {
        this.scheduleShellRefresh();
      }
      const envelope: Record<string, Object> = { 'ok': true, 'value': value as Object };
      const encoded: string = this.encodeOriginalNativeWire(envelope, env);
      if (encoded.length === 0) {
        const errResp: OriginalRpcEnvelope = { ok: false, error: 'native-rpc-redacted' }; return JSON.stringify(errResp);
      }
      return encoded;
    } catch (caught) {
      const msg: string = caught instanceof Error && typeof caught.message === 'string' && caught.message.length > 0
        ? caught.message : 'native-rpc-failed';
      const catchResp: OriginalRpcEnvelope = { ok: false, error: msg }; return JSON.stringify(catchResp);
    }
  }

  async readOriginalThreadHistory(environmentId: string, threadId: string, cursor: string): Promise<string> {
    const lease = this.readOriginalShellLease();
    const env = this.owner;
    const api = this.api;
    if (lease === null || env === null || api === null ||
      lease.environmentId !== environmentId || !rendererSafeId(threadId) ||
      typeof cursor !== 'string' || cursor.length > 512) {
      return '';
    }
    try {
      const page: Object = await api.threadHistoryRaw(threadId, cursor);
      if (this.readOriginalShellLease() !== lease || this.owner !== env || this.api !== api) {
        return '';
      }
      return this.encodeOriginalNativeWire(page, env);
    } catch (_error) {
      return '';
    }
  }

  private dropNativeConnection(): void {
    this.clearNativeTimers();
    this.releaseOriginalShell();
    const store = this.store;
    const socket = this.socket;
    this.store = null;
    this.socket = null;
    this.api = null;
    socket?.close();
    store?.close();
  }

  onForeground(backgroundMs: number): void {
    if (!this.active()) { return; }
    if (this.socket !== null) {
      this.socket.resumeFromBackground(backgroundMs);
      if (backgroundMs >= 2000) { this.scheduleShellRefresh(); }
    } else if (this.firstFrameSeen && this.status === 'offline') {
      this.scheduleReconnect(500);
    }
  }

  snapshot(): string {
    if (!this.active()) { return ''; }
    const env = this.owner;
    if (env !== null && env.expiresAtMs <= Date.now()) {
      return buildRendererWorkspace('saved-owner-unavailable', '', [], '');
    }
    const ready = this.store?.isShellSynchronized() === true;
    const rows = ready ? this.store?.threads() ?? [] : this.cached?.threads ?? [];
    const selected = this.cachedViewport()?.threadId ?? '';
    return buildRendererWorkspace(
      this.status === 'connected' && !ready ? 'connecting' : this.status,
      env?.environmentId ?? '', rows, selected,
    );
  }

  consumeExternalNotice(): string {
    if (!this.active() || !this.firstFrameSeen || AppStorage.get<boolean>('t3AppForeground') !== true) { return ''; }
    const owner = this.owner;
    const liveOwner = owner !== null && owner.expiresAtMs > Date.now() && this.status !== 'environment-disabled';
    const readyRows: ThreadSummary[] = liveOwner && this.store?.isShellSynchronized() === true
      ? this.store?.threads() ?? [] : liveOwner ? this.cached?.threads ?? [] : [];
    const uniqueRows: string[] = readyRows.filter((row: ThreadSummary): boolean =>
      row !== null && row !== undefined && rendererSafeId(row.id)).map((row: ThreadSummary): string => row.id);
    const witness: RendererExternalRouteWitness = {
      ownerResolved: this.status !== 'loading',
      environmentId: liveOwner ? owner?.environmentId ?? '' : '',
      cachedThreadId: liveOwner ? this.cachedViewport()?.threadId ?? '' : '',
      visibleThreadIds: uniqueRows.slice(0, 120),
    };
    const notice = this.scope.consumeRoute(witness);
    return notice === null ? '' : JSON.stringify(notice);
  }

  private cachedViewport(): RendererLoadedThreadCache | null {
    const snapshot = this.cached;
    if (snapshot === null) { return null; }
    if (rendererSafeId(snapshot.selectedThreadId) && snapshot.messages.length > 0) {
      return { threadId: snapshot.selectedThreadId, messages: snapshot.messages };
    }
    const view = snapshot.rendererLoadedThread;
    if (typeof view !== 'object' || view === null || !rendererSafeId(view.threadId) ||
      !Array.isArray(view.messages) || view.messages.length > 40) { return null; }
    return view;
  }

  readCachedPage(environmentId: string, threadId: string, cursor: string): string {
    const env = this.owner;
    const record = this.cached;
    const view = this.cachedViewport();
    if (!this.active() || env === null || record === null || env.expiresAtMs <= Date.now() ||
      record.environmentId !== environmentId || env.environmentId !== environmentId || record.httpBaseUrl !== env.httpBaseUrl ||
      view === null || view.threadId !== threadId) { return ''; }
    if (this.store?.isShellSynchronized() === true &&
      this.store.threads().findIndex((row) => row.id === threadId) < 0) { return ''; }
    return encodeLoadedPage(environmentId, threadId, cursor, view.messages);
  }

  async restartInArkts(): Promise<string> {
    if (!this.scope.isCurrent()) { return 'not-current'; }
    const result = await this.scope.restart('arkts', (): Promise<boolean> => Promise.resolve(true),
      (): boolean => !this.stopped && AppStorage.get<boolean>('t3AppForeground') === true);
    return result.status;
  }

  failStartup(): void {
    this.startupFailed = true;
    this.dropNativeConnection();
    this.owner = null;
    this.cached = null;
    this.http.close();
  }

  close(): void {
    if (this.stopped) { return; }
    this.stopped = true;
    this.dropNativeConnection();
    this.http.close();
    this.owner = null;
    this.cached = null;
  }
}
