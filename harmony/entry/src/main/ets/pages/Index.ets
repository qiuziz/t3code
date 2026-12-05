import { display } from '@kit.ArkUI';
import { WsDiagnostics } from '../net/T3WebSocket';
import { EnvironmentApi } from '../net/EnvironmentApi';
import { common } from '@kit.AbilityKit';
import { CredentialStore } from '../auth/CredentialStore';
import { PairedEnvironment, PairingAuth } from '../auth/PairingAuth';
import { T3HttpClient } from '../net/HttpClient';
import { T3WebSocket } from '../net/T3WebSocket';
import { parseOrigin } from '../net/UrlUtil';
import {
  LaunchThreadInput,
  ModelOption,
  ModelSelection,
  ProjectSummary,
  ThreadMessage,
  ThreadStore,
  ThreadSummary,
} from '../state/ThreadStore';
import { ConnectionPhase, formatErrorMessage } from '../model/ViewModels';
import {
  ModelOptionItem,
  ModelSelectionPayload,
  ProviderOptionSelection,
} from './components/ComposerModelControl';
import { Connect } from './Connect';
import { ThreadList } from './ThreadList';
import { ThreadView } from './ThreadView';
import { NewTaskDraft } from './NewTaskDraft';
import { NewTaskProjectPicker } from './NewTaskProjectPicker';

/** ThreadStore's option shape is a superset of the composer's; copy the fields it reads. */
function toModelOptionItems(options: ModelOption[]): ModelOptionItem[] {
  const out: ModelOptionItem[] = [];
  for (let i: number = 0; i < options.length; i++) {
    const option: ModelOption = options[i];
    const selection: ModelSelectionPayload = {
      instanceId: option.selection.instanceId,
      model: option.selection.model,
    };
    const item: ModelOptionItem = {
      key: option.key,
      label: option.label,
      subtitle: option.subtitle,
      providerKey: option.providerKey,
      providerLabel: option.providerLabel,
      providerDriver: option.providerDriver,
      isDefault: option.isDefault,
      isLegacy: option.isLegacy,
      isUnavailable: option.isUnavailable,
      selection: selection,
    };
    out.push(item);
  }
  return out;
}

function toSelectionPayload(selection: ModelSelection | null): ModelSelectionPayload | null {
  if (selection === null) {
    return null;
  }
  const options: ProviderOptionSelection[] = [];
  if (selection.options !== undefined) {
    for (let i: number = 0; i < selection.options.length; i++) {
      const option: ProviderOptionSelection = {
        id: selection.options[i].id,
        value: selection.options[i].value,
      };
      options.push(option);
    }
  }
  return {
    instanceId: selection.instanceId,
    model: selection.model,
    options: options.length > 0 ? options : undefined,
  };
}

@Entry
@Component
struct Index {
  @State serverUrl: string = 'https://t3.qiuz.site';
  @State pairingUrl: string = '';
  @State phase: ConnectionPhase = 'idle';
  @State statusMessage: string = '请输入 Pairing URL 或使用已保存凭据连接';
  @State errorMessage: string = '';
  @State hasSavedCredential: boolean = false;
  @State showConnectView: boolean = true;

  @State threads: ThreadSummary[] = [];
  @State selectedThreadId: string = '';
  @State selectedThreadTitle: string = 'Thread';
  @State selectedThreadProjectTitle: string = '';
  @State selectedThreadStatus: string = 'idle';
  @State messages: ThreadMessage[] = [];
  @State shellSynchronized: boolean = false;
  @State shellHasMore: boolean = false;
  @State threadLoading: boolean = false;
  @State canStopThread: boolean = false;
  @State hasMoreHistory: boolean = false;
  @State creatingThread: boolean = false;

  // The new-task flow: pick a project, pick a model, then send the first message.
  @State draftVisible: boolean = false;
  @State projectPickerVisible: boolean = false;
  @State draftProjectId: string = '';
  @State draftProjectTitle: string = '';
  @State draftProjectRoot: string = '';
  @State draftModelOptions: ModelOptionItem[] = [];
  @State draftModelInstanceId: string = '';
  @State draftModelName: string = '';
  @State draftModelLabel: string = '';
  @State draftModelProvider: string = '';
  @State draftRuntimeMode: string = 'full-access';
  @State draftSubmitting: boolean = false;

  // Model catalog and the open thread's own selection, fed to ThreadView's composer.
  @State threadModelOptions: ModelOptionItem[] = [];
  @State threadModelSelection: ModelSelectionPayload | null = null;
  @State threadRuntimeMode: string = 'full-access';

  @State currentBreakpoint: string = 'sm';
  @State isFoldableDevice: boolean = false;
  @State foldStatusLabel: string = '标准屏幕';

  private httpClient: T3HttpClient | null = null;
  private credentialStore: CredentialStore | null = null;
  private pairingAuth: PairingAuth | null = null;
  private activeEnv: PairedEnvironment | null = null;
  private webSocket: T3WebSocket | null = null;
  private threadStore: ThreadStore | null = null;
  private manualDisconnect: boolean = false;

  private readonly onFoldStatusChange: (foldStatus: display.FoldStatus | undefined) => void =
    (foldStatus: display.FoldStatus | undefined): void => {
      if (foldStatus === undefined || foldStatus === null) {
        return;
      }
      this.foldStatusLabel = this.formatFoldStatus(foldStatus);
    };

  @StorageLink('t3PendingPairingUrl') pendingPairingUrl: string = '';

  /**
   * HarmonyOS sends the system back gesture to the root page, which would drop the
   * whole app. The iOS client pops the thread first, so mirror that.
   */
  onBackPress(): boolean {
    if (this.showConnectView) {
      return false;
    }
    if (this.projectPickerVisible) {
      this.projectPickerVisible = false;
      return true;
    }
    if (this.draftVisible) {
      this.draftVisible = false;
      return true;
    }
    if (this.selectedThreadId.length > 0) {
      this.selectedThreadId = '';
      return true;
    }
    return false;
  }

  aboutToAppear(): void {
    this.syncFoldState();
    const incomingPairing: string = this.pendingPairingUrl;
    if (incomingPairing.length > 0) {
      this.pendingPairingUrl = '';
      this.pairingUrl = incomingPairing;
      this.handleConnectAction();
      return;
    }
    this.initAuthAndResume();
  }

  aboutToDisappear(): void {
    if (this.isFoldableDevice && canIUse('SystemCapability.Window.SessionManager')) {
      try {
        display.off('foldStatusChange', this.onFoldStatusChange);
      } catch (_err) {
        // Ignore listener teardown failures on unsupported devices.
      }
    }
    this.teardownSession();
    if (this.httpClient !== null) {
      this.httpClient.close();
      this.httpClient = null;
    }
  }

  private syncFoldState(): void {
    if (!canIUse('SystemCapability.Window.SessionManager')) {
      return;
    }
    try {
      const foldable: boolean = display.isFoldable();
      this.isFoldableDevice = foldable;
      if (foldable) {
        this.foldStatusLabel = this.formatFoldStatus(display.getFoldStatus());
        display.on('foldStatusChange', this.onFoldStatusChange);
      } else {
        this.foldStatusLabel = '标准屏幕';
      }
    } catch (_err) {
      this.isFoldableDevice = false;
      this.foldStatusLabel = '标准屏幕';
    }
  }

  private formatFoldStatus(foldStatus: display.FoldStatus): string {
    switch (foldStatus) {
      case display.FoldStatus.FOLD_STATUS_EXPANDED:
        return 'Expanded';
      case display.FoldStatus.FOLD_STATUS_FOLDED:
        return 'Folded';
      case display.FoldStatus.FOLD_STATUS_HALF_FOLDED:
        return 'Half-folded';
      default:
        return 'Folded';
    }
  }

  private isWideLayout(): boolean {
    return (
      this.currentBreakpoint === 'md' ||
      this.currentBreakpoint === 'lg' ||
      this.currentBreakpoint === 'xl' ||
      this.currentBreakpoint === 'xxl'
    );
  }

  private ensureAuthServices(): PairingAuth {
    if (this.httpClient === null) {
      this.httpClient = T3HttpClient.create();
    }
    if (this.credentialStore === null) {
      const hostContext: common.Context | undefined = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        throw new Error('无法获取 AbilityContext 以初始化凭据存储');
      }
      this.credentialStore = CredentialStore.create(hostContext);
    }
    if (this.pairingAuth === null) {
      this.pairingAuth = new PairingAuth(this.httpClient, this.credentialStore);
    }
    return this.pairingAuth;
  }

  private async initAuthAndResume(): Promise<void> {
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const resumed: PairedEnvironment | null = await auth.resume();
      if (resumed === null) {
        this.hasSavedCredential = false;
        return;
      }
      this.activeEnv = resumed;
      this.hasSavedCredential = true;
      this.serverUrl = resumed.httpBaseUrl;
      await this.connectWithEnvironment(resumed);
    } catch (caught) {
      this.phase = 'failed';
      this.errorMessage = formatErrorMessage(caught as Object);
      this.statusMessage = '恢复已保存凭据失败';
      this.showConnectView = true;
    }
  }

  private resolvePairingInput(): string {
    const trimmedPair: string = this.pairingUrl.trim();
    if (trimmedPair.length > 0) {
      if (trimmedPair.includes('://')) {
        return trimmedPair;
      }
      const origin: string = parseOrigin(this.serverUrl);
      if (trimmedPair.startsWith('#') || trimmedPair.startsWith('?')) {
        return `${origin}pair${trimmedPair}`;
      }
      // A scheme-less but otherwise complete pairing URL ("host/pair#token=...") must keep
      // its token; only a bare credential gets wrapped into a pairing URL.
      if (trimmedPair.includes('token=') || trimmedPair.includes('/pair')) {
        return `https://${trimmedPair}`;
      }
      return `${origin}pair#token=${encodeURIComponent(trimmedPair)}`;
    }
    const trimmedServer: string = this.serverUrl.trim();
    if (trimmedServer.includes('#token=') || trimmedServer.includes('?token=')) {
      return trimmedServer;
    }
    return '';
  }

  private async handleConnectAction(): Promise<void> {
    this.errorMessage = '';
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const pairInput: string = this.resolvePairingInput();
      if (pairInput.length > 0) {
        this.phase = 'pairing';
        this.statusMessage = '正在完成配对并换取访问凭据…';
        const env: PairedEnvironment = await auth.pair(pairInput);
        this.activeEnv = env;
        this.hasSavedCredential = true;
        this.serverUrl = env.httpBaseUrl;
        await this.connectWithEnvironment(env);
        return;
      }
      if (this.activeEnv !== null) {
        await this.connectWithEnvironment(this.activeEnv);
        return;
      }
      this.phase = 'failed';
      this.statusMessage = '缺少配对链接';
      this.errorMessage = '请粘贴 Pairing URL（例如 https://t3.qiuz.site/pair#token=XXXX）';
    } catch (caught) {
      this.phase = 'failed';
      this.statusMessage = '连接失败';
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleResumeSavedAction(): Promise<void> {
    this.errorMessage = '';
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const resumed: PairedEnvironment | null = await auth.resume();
      if (resumed === null) {
        this.hasSavedCredential = false;
        this.phase = 'failed';
        this.statusMessage = '没有可用的已保存凭据';
        this.errorMessage = '已保存凭据不存在、已过期或需要重新配对';
        return;
      }
      this.activeEnv = resumed;
      await this.connectWithEnvironment(resumed);
    } catch (caught) {
      this.phase = 'failed';
      this.statusMessage = '重连失败';
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async connectWithEnvironment(env: PairedEnvironment): Promise<void> {
    const auth: PairingAuth = this.ensureAuthServices();
    this.teardownSession();
    this.manualDisconnect = false;
    this.phase = 'connecting';
    this.statusMessage = `正在连接 WebSocket（${env.wsBaseUrl}）…`;
    this.errorMessage = '';

    const socket: T3WebSocket = new T3WebSocket({
      env: env,
      auth: auth,
      clientSurface: 'mobile',
      clientDeviceType: this.isFoldableDevice ? 'foldable' : 'phone',
    });
    this.webSocket = socket;

    socket.onClose(() => {
      if (this.webSocket !== socket || this.manualDisconnect) {
        return;
      }
      this.phase = 'disconnected';
      this.statusMessage = 'WebSocket 连接已断开';
      if (this.errorMessage.length === 0) {
        this.errorMessage = '与服务端的 WebSocket 连接已断开，请点击重连';
      }
    });

    try {
      await socket.connect();
      if (this.webSocket !== socket) {
        return;
      }
      const activeHttp: T3HttpClient | null = this.httpClient;
      const store: ThreadStore = new ThreadStore(
        socket.client,
        activeHttp === null ? undefined : new EnvironmentApi(activeHttp, env),
      );
      this.threadStore = store;
      store.onThreadsChanged(() => {
        if (this.threadStore !== store) {
          return;
        }
        this.syncThreadsFromStore(store);
      });
      store.onMessagesChanged(() => {
        if (this.threadStore !== store) {
          return;
        }
        this.syncMessagesFromStore(store);
      });
      store.onError((message: string) => {
        if (this.threadStore !== store) {
          return;
        }
        this.errorMessage = message;
      });

      await store.start();
      this.phase = 'connected';
      this.statusMessage = '已连接';
      this.showConnectView = false;

      if (this.selectedThreadId.length > 0) {
        await store.openThread(this.selectedThreadId);
        await this.loadThreadComposerState(this.selectedThreadId);
      }
    } catch (caught) {
      this.phase = this.showConnectView ? 'failed' : 'disconnected';
      this.statusMessage = 'WebSocket 连接失败';
      this.errorMessage = formatErrorMessage(caught as Object);
      this.teardownSession();
    }
  }

  private syncThreadsFromStore(store: ThreadStore): void {
    const nextThreads: ThreadSummary[] = store.threads();
    this.threads = nextThreads.slice();
    this.shellSynchronized = store.isShellSynchronized();
    if (this.selectedThreadId.length > 0) {
      for (let i: number = 0; i < nextThreads.length; i++) {
        if (nextThreads[i].id === this.selectedThreadId) {
          this.selectedThreadTitle = nextThreads[i].title;
          this.selectedThreadStatus = nextThreads[i].status;
          this.selectedThreadProjectTitle = nextThreads[i].projectTitle;
          break;
        }
      }
    }
  }

  private syncMessagesFromStore(store: ThreadStore): void {
    this.messages = store.messages().slice();
    this.threadLoading = store.isThreadLoading();
    this.selectedThreadStatus = store.currentThreadStatus();
    this.canStopThread = store.canStopCurrentThread();
    this.hasMoreHistory = store.hasMoreHistory();
  }

  private teardownSession(): void {
    this.manualDisconnect = true;
    if (this.threadStore !== null) {
      this.threadStore.close();
      this.threadStore = null;
    }
    if (this.webSocket !== null) {
      this.webSocket.close();
      this.webSocket = null;
    }
  }

  private async handleSelectThread(threadId: string): Promise<void> {
    if (this.threadStore === null) {
      this.errorMessage = '当前未连接到服务端，无法打开会话';
      return;
    }
    this.errorMessage = '';
    this.selectedThreadId = threadId;
    for (let i: number = 0; i < this.threads.length; i++) {
      if (this.threads[i].id === threadId) {
        this.selectedThreadTitle = this.threads[i].title;
        this.selectedThreadStatus = this.threads[i].status;
        this.selectedThreadProjectTitle = this.threads[i].projectTitle;
        break;
      }
    }
    try {
      await this.threadStore.openThread(threadId);
      await this.loadThreadComposerState(threadId);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /** The composer needs the catalog plus this thread's own model and runtime mode. */
  private async loadThreadComposerState(threadId: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return;
    }
    try {
      const options: ModelOption[] = await store.modelOptions();
      this.threadModelOptions = toModelOptionItems(options);
    } catch (_caught) {
      this.threadModelOptions = [];
    }
    this.threadModelSelection = toSelectionPayload(store.modelSelectionForThread(threadId));
    this.threadRuntimeMode = store.runtimeModeForThread(threadId);
  }

  private async handleThreadSelectModel(selection: object): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || this.selectedThreadId.length === 0) {
      return;
    }
    const payload: ModelSelectionPayload = selection as ModelSelectionPayload;
    this.threadModelSelection = payload;
    const options: ProviderOptionSelection[] = [];
    if (payload.options !== undefined) {
      for (let i: number = 0; i < payload.options.length; i++) {
        const option: ProviderOptionSelection = {
          id: payload.options[i].id,
          value: payload.options[i].value,
        };
        options.push(option);
      }
    }
    try {
      await store.setThreadModelSelection(this.selectedThreadId, {
        instanceId: payload.instanceId,
        model: payload.model,
        options: options.length > 0 ? options : undefined,
      });
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleThreadUpdateRuntimeMode(mode: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || this.selectedThreadId.length === 0) {
      return;
    }
    this.threadRuntimeMode = mode;
    try {
      await store.setThreadRuntimeMode(this.selectedThreadId, mode);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleLoadMoreThreads(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return;
    }
    try {
      await store.loadMoreThreads();
      this.threads = store.threads();
      this.shellHasMore = store.hasMoreThreads();
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleCreateThread(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      this.errorMessage = '当前未连接到服务端，无法新建会话';
      return;
    }
    if (this.creatingThread) {
      return;
    }
    this.errorMessage = '';
    this.creatingThread = true;
    try {
      // The catalog drives both the model control and the project's model default;
      // refresh on entry so a provider added on the desktop shows up here.
      try {
        await store.refreshModelOptions();
      } catch (_catalogError) {
        // A missing catalog must not block the draft; the dialog then offers no model.
      }
      const projectId: string | null = store.preferredProjectId();
      if (projectId === null) {
        if (!store.isShellSynchronized() && store.projects().length === 0) {
          this.errorMessage = '会话列表仍在同步，请稍候再点「新建」';
          return;
        }
        this.projectPickerVisible = true;
        return;
      }
      await this.openDraftForProject(projectId);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    } finally {
      this.creatingThread = false;
    }
  }

  /** Opens the draft composer with the project's model default already chosen. */
  private async openDraftForProject(projectId: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      throw new Error('会话存储未就绪');
    }
    const project: ProjectSummary | null = store.projectById(projectId);
    let options: ModelOption[] = [];
    try {
      options = await store.modelOptions(projectId);
    } catch (_catalogError) {
      options = [];
    }
    this.draftModelOptions = toModelOptionItems(options);
    this.draftProjectId = projectId;
    this.draftProjectTitle = project !== null ? project.title : '';
    this.draftProjectRoot = project !== null ? project.workspaceRoot : '';
    const resolved: ModelSelection | null = store.resolveNewTaskModelSelection(projectId, options);
    this.applyDraftModel(resolved);
    this.draftRuntimeMode = store.launchRuntimeMode();
    this.draftVisible = true;
    this.projectPickerVisible = false;
  }

  private applyDraftModel(selection: ModelSelection | null): void {
    if (selection === null) {
      this.draftModelInstanceId = '';
      this.draftModelName = '';
      this.draftModelLabel = '';
      this.draftModelProvider = '';
      return;
    }
    const key: string = `${selection.instanceId}:${selection.model}`;
    this.draftModelInstanceId = selection.instanceId;
    this.draftModelName = selection.model;
    let label: string = selection.model;
    let provider: string = '';
    for (let i: number = 0; i < this.draftModelOptions.length; i++) {
      const option: ModelOptionItem = this.draftModelOptions[i];
      if (option.key === key) {
        label = option.label;
        provider = option.providerLabel;
        break;
      }
    }
    this.draftModelLabel = label;
    this.draftModelProvider = provider;
  }

  private handleSelectDraftModel(selection: ModelSelectionPayload): void {
    this.applyDraftModel({ instanceId: selection.instanceId, model: selection.model });
  }

  private handleDraftRuntimeMode(mode: string): void {
    this.draftRuntimeMode = mode;
  }

  /** The environment chip names the host the draft will start on. */
  private environmentLabel(): string {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null) {
      return '本机';
    }
    const url: string = env.httpBaseUrl;
    const withoutScheme: string = url.replace(/^https?:\/\//, '');
    const slash: number = withoutScheme.indexOf('/');
    return slash > 0 ? withoutScheme.substring(0, slash) : withoutScheme;
  }

  private draftSelectionPayload(): ModelSelectionPayload | null {
    if (this.draftModelInstanceId.length === 0 || this.draftModelName.length === 0) {
      return null;
    }
    return {
      instanceId: this.draftModelInstanceId,
      model: this.draftModelName,
    };
  }

  private async handleSelectProject(project: ProjectSummary): Promise<void> {
    this.errorMessage = '';
    try {
      await this.openDraftForProject(project.id);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleSelectNoProject(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      this.errorMessage = '当前未连接到服务端，无法新建会话';
      return;
    }
    this.errorMessage = '';
    try {
      const scratchProjectId: string = await store.ensureScratchProject();
      await this.openDraftForProject(scratchProjectId);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /** The picker lists every project, including the scratch one once it exists. */
  private projectPickerProjects(): ProjectSummary[] {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return [];
    }
    const all: ProjectSummary[] = store.projects();
    const out: ProjectSummary[] = [];
    for (let i: number = 0; i < all.length; i++) {
      if (all[i].workspaceRoot.length > 0) {
        out.push(all[i]);
      }
    }
    return out;
  }

  private async handleSubmitDraft(text: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      throw new Error('会话存储未就绪');
    }
    if (this.draftModelInstanceId.length === 0 || this.draftModelName.length === 0) {
      throw new Error('请选择一个模型');
    }
    if (this.draftProjectId.length === 0) {
      throw new Error('请选择项目');
    }
    const selection: ModelSelection = {
      instanceId: this.draftModelInstanceId,
      model: this.draftModelName,
    };
    this.draftSubmitting = true;
    try {
      const launchInput: LaunchThreadInput = {
        projectId: this.draftProjectId,
        modelSelection: selection,
        text: text,
        runtimeMode: this.draftRuntimeMode,
      };
      const createdId: string = await store.launchThreadWithInitialMessage(launchInput);
      this.draftVisible = false;
      await this.handleSelectThread(createdId);
      // The shell delta for a brand-new thread arrives later; seed the composer now.
      this.threadModelOptions = this.draftModelOptions;
      this.threadModelSelection = toSelectionPayload(selection);
      this.threadRuntimeMode = this.draftRuntimeMode;
    } finally {
      this.draftSubmitting = false;
    }
  }

  private async handleReconnectAction(): Promise<void> {
    if (this.activeEnv === null) {
      this.showConnectView = true;
      return;
    }
    await this.connectWithEnvironment(this.activeEnv);
  }

  private handleSwitchConnection(): void {
    this.teardownSession();
    this.phase = 'idle';
    this.statusMessage = '可修改 Server URL 或粘贴新的 Pairing URL';
    this.errorMessage = '';
    this.showConnectView = true;
  }


  build() {
    Column() {
      GridRow({
        columns: 12,
        gutter: { x: 16, y: 12 },
        breakpoints: {
          value: ['320vp', '600vp', '840vp'],
          reference: BreakpointsReference.WindowSize,
        },
      }) {
        if (this.showConnectView) {
          GridCol({
            span: { xs: 12, sm: 12, md: 6, lg: 5 },
            offset: { xs: 0, sm: 0, md: 0, lg: 1 },
          }) {
            Scroll() {
              Connect({
                serverUrl: this.serverUrl,
                pairingUrl: this.pairingUrl,
                phase: this.phase,
                statusMessage: this.statusMessage,
                errorMessage: this.errorMessage,
                hasSavedCredential: this.hasSavedCredential,
                foldLabel: this.foldStatusLabel,
                currentBreakpoint: this.currentBreakpoint,
                wideLayout: this.isWideLayout(),
                onServerUrlChange: (value: string): void => {
                  this.serverUrl = value;
                },
                onPairingUrlChange: (value: string): void => {
                  this.pairingUrl = value;
                },
                onConnect: (): void => {
                  this.handleConnectAction();
                },
                onResumeSaved: (): void => {
                  this.handleResumeSavedAction();
                },
              });
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Auto);
          }
          .height('100%')

          if (this.isWideLayout()) {
            GridCol({
              span: { xs: 12, sm: 12, md: 6, lg: 5 },
            }) {
              Column({ space: 12 }) {
                Text('折叠屏 / 宽屏工作区')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium);
                Text('配对连接成功后，宽屏与折叠屏展开态将自动切换为左侧会话列表、右侧消息流双栏布局；折叠态保持单栏切换。')
                  .fontSize(14)
                  .fontColor('#6B7280');
                Divider();
                Text(`布局断点: ${this.currentBreakpoint}`)
                  .fontSize(14);
                Text(`屏幕形态: ${this.foldStatusLabel}`)
                  .fontSize(14);
                Text(`连接状态: ${this.phase}`)
                  .fontSize(14);
              }
              .padding(24)
              .width('100%')
              .borderRadius(16)
              .backgroundColor('#F5F6F8')
              .alignItems(HorizontalAlign.Start);
            }
          }
        } else if (this.draftVisible || this.projectPickerVisible) {
          GridCol({ span: 12 }) {
            Stack({ alignContent: Alignment.TopStart }) {
              // The draft stays mounted under the picker so a typed prompt survives a project switch.
              if (this.draftVisible) {
                NewTaskDraft({
                  projectTitle: this.draftProjectTitle,
                  projectSubtitle: this.draftProjectRoot,
                  environmentLabel: this.environmentLabel(),
                  modelOptions: this.draftModelOptions,
                  selectedModel: this.draftSelectionPayload(),
                  selectedModelLabel: this.draftModelLabel,
                  selectedModelProvider: this.draftModelProvider,
                  runtimeMode: this.draftRuntimeMode,
                  submitting: this.draftSubmitting,
                  onSelectProject: (): void => {
                    this.projectPickerVisible = true;
                  },
                  onSelectModel: (selection: ModelSelectionPayload): void => {
                    this.handleSelectDraftModel(selection);
                  },
                  onUpdateRuntimeMode: (mode: string): void => {
                    this.handleDraftRuntimeMode(mode);
                  },
                  onSubmit: (text: string): Promise<void> => {
                    return this.handleSubmitDraft(text);
                  },
                  onDismiss: (): void => {
                    this.draftVisible = false;
                  },
                });
              }
              if (this.projectPickerVisible) {
                NewTaskProjectPicker({
                  projects: this.projectPickerProjects(),
                  onSelectProject: (project: ProjectSummary): void => {
                    this.handleSelectProject(project);
                  },
                  onSelectNoProject: (): void => {
                    this.handleSelectNoProject();
                  },
                  onDismiss: (): void => {
                    this.projectPickerVisible = false;
                  },
                });
              }
            }
            .width('100%')
            .height('100%');
          }
          .height('100%')
        } else if (this.isWideLayout()) {
          GridCol({ span: { xs: 12, sm: 12, md: 4, lg: 4 } }) {
            ThreadList({
              hasMore: this.shellHasMore,
              pane: 'sidebar',
              onLoadMore: (): void => {
                this.handleLoadMoreThreads();
              },
              threads: this.threads,
              selectedThreadId: this.selectedThreadId,
              isSynchronized: this.shellSynchronized,
              disconnected: this.phase !== 'connected',
              errorMessage: this.errorMessage,
              creating: this.creatingThread,
              onSelectThread: (threadId: string): void => {
                this.handleSelectThread(threadId);
              },
              onCreateThread: (): void => {
                this.handleCreateThread();
              },
              onReconnect: (): void => {
                this.handleReconnectAction();
              },
              onSwitchConnection: (): void => {
                this.handleSwitchConnection();
              },
            });
          }
          .height('100%')

          GridCol({ span: { xs: 12, sm: 12, md: 8, lg: 8 } }) {
            if (this.selectedThreadId.length > 0) {
              ThreadView({
                threadId: this.selectedThreadId,
                threadTitle: this.selectedThreadTitle,
                threadStatus: this.selectedThreadStatus,
                projectLabel: this.selectedThreadProjectTitle,
                hostLabel: this.environmentLabel(),
                messages: this.messages,
                loading: this.threadLoading,
                canStop: this.canStopThread,
                hasMoreHistory: this.hasMoreHistory,
                disconnected: this.phase !== 'connected',
                errorMessage: this.errorMessage,
                showBackButton: false,
                modelOptions: this.threadModelOptions,
                currentModelSelection: this.threadModelSelection,
                runtimeMode: this.threadRuntimeMode,
                onSelectModel: (selection: object): void => {
                  this.handleThreadSelectModel(selection);
                },
                onUpdateRuntimeMode: (mode: string): void => {
                  this.handleThreadUpdateRuntimeMode(mode);
                },
                onCreateThread: (): void => {
                  this.handleCreateThread();
                },
                onSendMessage: async (text: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('会话存储未就绪');
                  }
                  await this.threadStore.sendMessage(text);
                },
                onStopThread: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('会话存储未就绪');
                  }
                  await this.threadStore.stopThread();
                },
                onLoadOlderHistory: async (): Promise<void> => {
                  if (this.threadStore !== null) {
                    await this.threadStore.loadOlderHistory();
                  }
                },
                onReconnect: (): void => {
                  this.handleReconnectAction();
                },
              });
            } else {
              Column({ space: 8 }) {
                Text('Select a thread')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#374151');
                Text(`${this.foldStatusLabel} · ${this.currentBreakpoint}`)
                  .fontSize(12)
                  .fontColor('#9CA3AF');
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .backgroundColor('#F9FAFB')
              .borderRadius(12);
            }
          }
          .height('100%')
        } else {
          GridCol({ span: 12 }) {
            if (this.selectedThreadId.length > 0) {
              ThreadView({
                threadId: this.selectedThreadId,
                threadTitle: this.selectedThreadTitle,
                threadStatus: this.selectedThreadStatus,
                projectLabel: this.selectedThreadProjectTitle,
                hostLabel: this.environmentLabel(),
                messages: this.messages,
                loading: this.threadLoading,
                canStop: this.canStopThread,
                hasMoreHistory: this.hasMoreHistory,
                disconnected: this.phase !== 'connected',
                errorMessage: this.errorMessage,
                showBackButton: true,
                modelOptions: this.threadModelOptions,
                currentModelSelection: this.threadModelSelection,
                runtimeMode: this.threadRuntimeMode,
                onSelectModel: (selection: object): void => {
                  this.handleThreadSelectModel(selection);
                },
                onUpdateRuntimeMode: (mode: string): void => {
                  this.handleThreadUpdateRuntimeMode(mode);
                },
                onCreateThread: (): void => {
                  this.handleCreateThread();
                },
                onBack: (): void => {
                  this.selectedThreadId = '';
                },
                onSendMessage: async (text: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('会话存储未就绪');
                  }
                  await this.threadStore.sendMessage(text);
                },
                onStopThread: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('会话存储未就绪');
                  }
                  await this.threadStore.stopThread();
                },
                onLoadOlderHistory: async (): Promise<void> => {
                  if (this.threadStore !== null) {
                    await this.threadStore.loadOlderHistory();
                  }
                },
                onReconnect: (): void => {
                  this.handleReconnectAction();
                },
              });
            } else {
              ThreadList({
                  hasMore: this.shellHasMore,
                pane: 'screen',
                onLoadMore: (): void => {
                  this.handleLoadMoreThreads();
                },
                threads: this.threads,
                selectedThreadId: this.selectedThreadId,
                isSynchronized: this.shellSynchronized,
                disconnected: this.phase !== 'connected',
                errorMessage: this.errorMessage,
                creating: this.creatingThread,
                onSelectThread: (threadId: string): void => {
                  this.handleSelectThread(threadId);
                },
                onCreateThread: (): void => {
                  this.handleCreateThread();
                },
                onReconnect: (): void => {
                  this.handleReconnectAction();
                },
                onSwitchConnection: (): void => {
                  this.handleSwitchConnection();
                },
              });
            }
          }
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
      .onBreakpointChange((breakpoint: string): void => {
        this.currentBreakpoint = breakpoint;
      });
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF');
  }
}
