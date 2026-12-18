import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import {
  MCP_APP_PROTOCOL_VERSION,
  MCP_HOST_DOCUMENT_START_SCRIPT,
  McpRpcCaller,
  McpToolCallSnapshot,
  jsonRpcError,
  jsonRpcNotification,
  jsonRpcResult,
  messageId,
  messageMethod,
  messageParams,
  normalizeToolResultJson,
  objectJson,
  paramObject,
  paramString,
  readMessage,
  storedToolCallFromTurnItem,
  toolInfoFlags,
  uiMessageText,
} from './McpAppHostBridge';

class HarmonyMcpProxy {
  private readonly handler: (payload: string) => void;

  constructor(handler: (payload: string) => void) {
    this.handler = handler;
  }

  post(payload: string): void {
    this.handler(payload);
  }
}

interface McpRpcTarget {
  threadId: string;
  itemId: string;
}

class McpToolInfoPayload {
  threadId: string = '';
  itemId: string = '';
  name: string = '';
}

class McpCallToolPayload {
  threadId: string = '';
  itemId: string = '';
  name: string = '';
  arguments: Record<string, Object> = {};
}

class McpReadResourcePayload {
  threadId: string = '';
  itemId: string = '';
  uri: string = '';
}

class McpTurnItemPayload {
  threadId: string = '';
  itemId: string = '';
  revision: string = '';
}

const CONFIRM_NONE: string = '';
const CONFIRM_TOOL: string = 'tool';
const CONFIRM_LINK: string = 'link';
const CONFIRM_MESSAGE: string = 'message';

const DEFAULT_HTML_HEIGHT: number = 240;
const MIN_HTML_HEIGHT: number = 80;
const MAX_HTML_HEIGHT: number = 640;

/** Pull a JSON string field from a loosely stringified tool detail body. */
export function extractJsonStringField(detail: string, key: string): string {
  const needle: string = `"${key}"`;
  const idx: number = detail.indexOf(needle);
  if (idx < 0) {
    return '';
  }
  const after: string = detail.substring(idx + needle.length);
  const colon: number = after.indexOf(':');
  if (colon < 0) {
    return '';
  }
  let cursor: number = colon + 1;
  while (cursor < after.length && (after.charAt(cursor) === ' ' || after.charAt(cursor) === '\n' ||
    after.charAt(cursor) === '\r' || after.charAt(cursor) === '\t')) {
    cursor += 1;
  }
  if (cursor >= after.length || after.charAt(cursor) !== '"') {
    return '';
  }
  cursor += 1;
  let out: string = '';
  while (cursor < after.length) {
    const ch: string = after.charAt(cursor);
    if (ch === '\\' && cursor + 1 < after.length) {
      const next: string = after.charAt(cursor + 1);
      if (next === '"' || next === '\\' || next === '/') {
        out += next;
        cursor += 2;
        continue;
      }
      if (next === 'n') {
        out += '\n';
        cursor += 2;
        continue;
      }
      if (next === 't') {
        out += '\t';
        cursor += 2;
        continue;
      }
      out += next;
      cursor += 2;
      continue;
    }
    if (ch === '"') {
      break;
    }
    out += ch;
    cursor += 1;
  }
  return out.trim();
}

export function extractJsonNumberField(detail: string, key: string, fallback: number): number {
  const needle: string = `"${key}"`;
  const idx: number = detail.indexOf(needle);
  if (idx < 0) {
    return fallback;
  }
  const after: string = detail.substring(idx + needle.length);
  const colon: number = after.indexOf(':');
  if (colon < 0) {
    return fallback;
  }
  let cursor: number = colon + 1;
  while (cursor < after.length && (after.charAt(cursor) === ' ' || after.charAt(cursor) === '\n' ||
    after.charAt(cursor) === '\r' || after.charAt(cursor) === '\t')) {
    cursor += 1;
  }
  let numText: string = '';
  while (cursor < after.length) {
    const ch: string = after.charAt(cursor);
    if ((ch >= '0' && ch <= '9') || ch === '.' || ch === '-') {
      numText += ch;
      cursor += 1;
      continue;
    }
    break;
  }
  const parsed: number = Number(numText);
  if (!Number.isFinite(parsed)) {
    return fallback;
  }
  return parsed;
}

export function clampHtmlPreviewHeight(height: number): number {
  if (height < MIN_HTML_HEIGHT) {
    return MIN_HTML_HEIGHT;
  }
  if (height > MAX_HTML_HEIGHT) {
    return MAX_HTML_HEIGHT;
  }
  return Math.floor(height);
}

export function htmlRenderAttachmentIdFromDetail(detail: string): string {
  return extractJsonStringField(detail, 'attachmentId');
}

export function htmlRenderHeightFromDetail(detail: string): number {
  return clampHtmlPreviewHeight(extractJsonNumberField(detail, 'height', DEFAULT_HTML_HEIGHT));
}

/** Prefer a heights[[w,h],...] pair near widthHint when the agent shipped breakpoints. */
export function htmlRenderPreferredHeight(detail: string, widthHint: number): number {
  const heightsIdx: number = detail.indexOf('"heights"');
  if (heightsIdx >= 0) {
    const slice: string = detail.substring(heightsIdx, Math.min(detail.length, heightsIdx + 480));
    const pairRe: RegExp = /\[\s*(\d+(?:\.\d+)?)\s*,\s*(\d+(?:\.\d+)?)\s*\]/g;
    let bestH: number = 0;
    let bestDist: number = Number.MAX_VALUE;
    let match: RegExpExecArray | null = pairRe.exec(slice);
    while (match !== null) {
      const w: number = Number(match[1]);
      const h: number = Number(match[2]);
      if (Number.isFinite(w) && Number.isFinite(h)) {
        const dist: number = Math.abs(w - widthHint);
        if (dist < bestDist) {
          bestDist = dist;
          bestH = h;
        }
      }
      match = pairRe.exec(slice);
    }
    if (bestH > 0) {
      return clampHtmlPreviewHeight(bestH);
    }
  }
  return htmlRenderHeightFromDetail(detail);
}

export function mcpResourceUriFromDetail(detail: string): string {
  const uri: string = extractJsonStringField(detail, 'resourceUri');
  if (uri.length > 0) {
    return uri;
  }
  // Some tool dumps put the uri bare.
  const uiIdx: number = detail.indexOf('ui://');
  if (uiIdx >= 0) {
    let end: number = uiIdx;
    while (end < detail.length) {
      const ch: string = detail.charAt(end);
      if (ch === '"' || ch === "'" || ch === ' ' || ch === '\n' || ch === '\r' || ch === ',') {
        break;
      }
      end += 1;
    }
    return detail.substring(uiIdx, end);
  }
  return '';
}

export function isHttpOrHttpsUrl(url: string): boolean {
  const lower: string = url.trim().toLowerCase();
  return lower.indexOf('http://') === 0 || lower.indexOf('https://') === 0;
}

/** http(s) preview URL some MCP dumps include alongside ui://. */
export function mcpHttpPreviewUrlFromDetail(detail: string): string {
  const keys: string[] = ['previewUrl', 'url', 'iframeUrl', 'src'];
  for (let i: number = 0; i < keys.length; i++) {
    const value: string = extractJsonStringField(detail, keys[i]);
    if (isHttpOrHttpsUrl(value)) {
      return value.trim();
    }
  }
  return '';
}

const FIT_HEIGHT_SCRIPT: string =
  '(function(){try{var d=document.documentElement,b=document.body;' +
  'var h=Math.max(d?d.scrollHeight:0,d?d.offsetHeight:0,b?b.scrollHeight:0,b?b.offsetHeight:0);' +
  'return String(h||0);}catch(e){return "0";}})();';

/**
 * iOS HtmlRenderWebView / McpAppWebView stand-in: mint attachment URL then host a Web.
 * MCP ui:// hosts still need the desktop relay — those stay on the summary card
 * unless the tool also shipped an http(s) preview URL we can open directly.
 * HTML frames measure content height after load (fit-height).
 */
@Component
export struct ThreadHtmlWebPreview {
  @Prop title: string = 'HTML preview';
  @Prop pending: boolean = false;
  @Prop @Watch('onDetailChanged') detail: string = '';
  /** `html-render` | `mcp-app` */
  @Prop mode: string = 'html-render';
  @Prop httpBaseUrl: string = '';
  /** Parent resolves attachmentId → absolute URL (FilesStore + resolveAssetUrl). */
  resolveAttachmentUrl: (attachmentId: string, fileName: string) => Promise<string | null> =
    async (_attachmentId: string, _fileName: string): Promise<string | null> => null;
  /** WS RPC passthrough (mcpApps.*, orchestration.getTurnItem); null disables the tool bridge. */
  mcpRpc: McpRpcCaller | null = null;
  @Prop mcpThreadId: string = '';
  @Prop mcpItemId: string = '';
  /** Sends a chat message requested by the app (ui/message) after the user confirms. */
  mcpSendMessage: (text: string) => Promise<void> =
    async (_text: string): Promise<void> => {
      throw new Error('Sending messages from MCP apps is not available here.');
    };

  @State private previewUrl: string = '';
  @State private loadError: string = '';
  @State private loading: boolean = false;
  @State private previewHeight: number = DEFAULT_HTML_HEIGHT;
  @State private fullscreenOpen: boolean = false;
  private controller: webview.WebviewController = new webview.WebviewController();
  private fullscreenController: webview.WebviewController = new webview.WebviewController();
  private requestEpoch: number = 0;
  private fitEpoch: number = 0;
  private mcpProxy: HarmonyMcpProxy = new HarmonyMcpProxy((payload: string): void => {
    void this.handleMcpMessage(payload);
  });
  private mcpInitialized: boolean = false;
  private mcpToolCallSent: boolean = false;
  private mcpStoredCall: McpToolCallSnapshot | null = null;
  private mcpDocumentScripts: Array<ScriptItem> = [
    { script: MCP_HOST_DOCUMENT_START_SCRIPT, scriptRules: ['*'] },
  ];
  @State private mcpBridgeStatus: string = '';
  @State private mcpConfirmKind: string = CONFIRM_NONE;
  @State private mcpConfirmTitle: string = '';
  @State private mcpConfirmBody: string = '';
  private mcpConfirmResolve: ((allowed: boolean) => void) | null = null;

  aboutToAppear(): void {
    this.previewHeight = htmlRenderPreferredHeight(this.detail, 375);
    void this.refreshPreview();
  }

  onDetailChanged(): void {
    this.previewHeight = htmlRenderPreferredHeight(this.detail, 375);
    void this.refreshPreview();
  }

  private cardKindLabel(): string {
    return this.mode === 'mcp-app' ? 'MCP app' : 'HTML preview';
  }

  private mcpResourceUriLabel(): string {
    return mcpResourceUriFromDetail(this.detail);
  }

  private fallbackHint(): string {
    if (this.pending) {
      return this.mode === 'mcp-app' ? 'Loading MCP app…' : 'Rendering HTML…';
    }
    if (this.loadError.length > 0) {
      return this.loadError;
    }
    if (this.mode === 'mcp-app') {
      const uri: string = mcpResourceUriFromDetail(this.detail);
      const attachmentId: string = htmlRenderAttachmentIdFromDetail(this.detail);
      if (uri.indexOf('ui://') === 0) {
        if (attachmentId.length > 0) {
          return `ui:// host: attachment present but mint failed. Tool bridge (callTool/readResource) still missing on Harmony.`;
        }
        return `MCP ui:// summary only — needs attachment mint or desktop relay. resourceUri=${uri}. Tool bridge not on Harmony yet.`;
      }
      if (uri.length > 0) {
        return `MCP app preview unavailable for ${uri}.`;
      }
      return 'MCP app preview unavailable (no http(s) or attachmentId).';
    }
    return 'HTML preview unavailable (no attachment URL yet).';
  }

  private async refreshPreview(): Promise<void> {
    this.requestEpoch += 1;
    const epoch: number = this.requestEpoch;
    this.loadError = '';
    this.previewUrl = '';
    this.mcpInitialized = false;
    this.mcpToolCallSent = false;
    this.mcpStoredCall = null;
    this.mcpBridgeStatus = '';
    if (this.mcpConfirmResolve !== null) {
      this.settleConfirm(false);
    }

    if (this.pending) {
      this.loading = false;
      return;
    }

    if (this.mode === 'mcp-app') {
      const httpPreview: string = mcpHttpPreviewUrlFromDetail(this.detail);
      if (httpPreview.length > 0) {
        this.previewUrl = httpPreview;
        this.loading = false;
        return;
      }
      const uri: string = mcpResourceUriFromDetail(this.detail);
      if (isHttpOrHttpsUrl(uri)) {
        this.previewUrl = uri.trim();
        this.loading = false;
        return;
      }
      // iOS hosts MCP apps from the HTML attachment even when resourceUri is ui://.
      // Harmony can mint that attachment into WebView (visual host). Tool bridge
      // (callTool / readResource / postMessage host) is still missing — interactive
      // MCP actions will not work; document the gap on the chrome row.
      const attachmentId: string = htmlRenderAttachmentIdFromDetail(this.detail);
      if (attachmentId.length > 0) {
        this.loading = true;
        try {
          const fileName: string = this.title.length > 0 ? `${this.title}.html` : 'mcp-app.html';
          const url: string | null = await this.resolveAttachmentUrl(attachmentId, fileName);
          if (epoch !== this.requestEpoch) {
            return;
          }
          if (url === null || url.length === 0) {
            this.loadError = 'Could not mint MCP app HTML attachment URL.';
            this.loading = false;
            return;
          }
          this.previewUrl = url;
          this.loading = false;
        } catch (_caught) {
          if (epoch !== this.requestEpoch) {
            return;
          }
          this.loadError = 'MCP app HTML attachment failed to load.';
          this.loading = false;
        }
        return;
      }
      // Honest gap for ui:// without attachment — keep summary card.
      this.loading = false;
      return;
    }

    const attachmentId: string = htmlRenderAttachmentIdFromDetail(this.detail);
    if (attachmentId.length === 0) {
      this.loading = false;
      return;
    }
    this.loading = true;
    try {
      const fileName: string = this.title.length > 0 ? `${this.title}.html` : 'preview.html';
      const url: string | null = await this.resolveAttachmentUrl(attachmentId, fileName);
      if (epoch !== this.requestEpoch) {
        return;
      }
      if (url === null || url.length === 0) {
        this.loadError = 'Could not mint a preview URL for this HTML attachment.';
        this.loading = false;
        return;
      }
      this.previewUrl = url;
      this.loading = false;
    } catch (caught) {
      if (epoch !== this.requestEpoch) {
        return;
      }
      this.loadError = 'HTML preview failed to load.';
      this.loading = false;
    }
  }

  private async measureAndFitHeight(): Promise<void> {
    this.fitEpoch += 1;
    const epoch: number = this.fitEpoch;
    try {
      const raw: string = await this.controller.runJavaScript(FIT_HEIGHT_SCRIPT);
      if (epoch !== this.fitEpoch) {
        return;
      }
      let cleaned: string = raw.trim();
      if (cleaned.length >= 2 && cleaned.charAt(0) === '"' && cleaned.charAt(cleaned.length - 1) === '"') {
        cleaned = cleaned.substring(1, cleaned.length - 1);
      }
      const measured: number = Number(cleaned);
      if (!Number.isFinite(measured) || measured <= 0) {
        return;
      }
      const next: number = clampHtmlPreviewHeight(measured + 8);
      if (Math.abs(next - this.previewHeight) >= 8) {
        this.previewHeight = next;
      }
    } catch (_caught) {
      // Best-effort; keep agent-declared height.
    }
  }


  private mcpBridgeEnabled(): boolean {
    return this.mode === 'mcp-app' && this.mcpRpc !== null && this.mcpThreadId.trim().length > 0 &&
      this.mcpItemId.trim().length > 0;
  }

  private mcpTarget(): McpRpcTarget {
    return { threadId: this.mcpThreadId.trim(), itemId: this.mcpItemId.trim() };
  }

  private async postToApp(messageJson: string): Promise<void> {
    try {
      await this.controller.runJavaScript(
        `window.__t3McpAppReceive&&window.__t3McpAppReceive(${messageJson});true;`,
      );
    } catch (_caught) {
      // The document may be gone; the app re-initializes on reload.
    }
  }

  private confirmFromApp(kind: string, title: string, body: string): Promise<boolean> {
    if (this.mcpConfirmResolve !== null) {
      return Promise.resolve(false);
    }
    this.mcpConfirmKind = kind;
    this.mcpConfirmTitle = title;
    this.mcpConfirmBody = body;
    return new Promise<boolean>((resolve: (allowed: boolean) => void) => {
      this.mcpConfirmResolve = resolve;
    });
  }

  private settleConfirm(allowed: boolean): void {
    const resolve: ((allowed: boolean) => void) | null = this.mcpConfirmResolve;
    this.mcpConfirmResolve = null;
    this.mcpConfirmKind = CONFIRM_NONE;
    if (resolve !== null) {
      resolve(allowed);
    }
  }

  private errorTextOf(caught: Object): string {
    if (caught instanceof Error && caught.message.trim().length > 0) {
      return caught.message;
    }
    return 'Request failed.';
  }

  private hostContextJson(): string {
    const theme: string = IosTheme.isDark ? 'dark' : 'light';
    const bg: string = IosTheme.SCREEN_BG;
    const card: string = IosTheme.CARD_BG;
    const fg: string = IosTheme.FOREGROUND;
    const muted: string = IosTheme.FOREGROUND_MUTED;
    return `{"theme":${JSON.stringify(theme)},"styles":{"variables":{` +
      `"--color-background-primary":${JSON.stringify(bg)},` +
      `"--color-background-secondary":${JSON.stringify(card)},` +
      `"--color-text-primary":${JSON.stringify(fg)},` +
      `"--color-text-secondary":${JSON.stringify(muted)}}},` +
      `"displayMode":"inline","availableDisplayModes":["inline"],` +
      `"containerDimensions":{"width":${Math.floor(this.previewHeight > 0 ? 360 : 360)},"maxHeight":${MAX_HTML_HEIGHT}},` +
      '"platform":"mobile","deviceCapabilities":{"touch":true,"hover":false}}';
  }

  private async loadStoredToolCall(): Promise<void> {
    const rpc: McpRpcCaller | null = this.mcpRpc;
    if (rpc === null || !this.mcpBridgeEnabled()) {
      return;
    }
    const target: McpRpcTarget = this.mcpTarget();
    const payload: McpTurnItemPayload = new McpTurnItemPayload();
    payload.threadId = target.threadId;
    payload.itemId = target.itemId;
    try {
      const raw: object = await rpc('orchestration.getTurnItem', payload);
      const snapshot: McpToolCallSnapshot | null = storedToolCallFromTurnItem(raw);
      if (snapshot !== null) {
        this.mcpStoredCall = snapshot;
      }
    } catch (_caught) {
      // Without the stored call the app still works through tools/call.
    }
    await this.sendStoredToolCall();
  }

  private async sendStoredToolCall(): Promise<void> {
    const call: McpToolCallSnapshot | null = this.mcpStoredCall;
    if (!this.mcpInitialized || call === null || this.mcpToolCallSent) {
      return;
    }
    this.mcpToolCallSent = true;
    await this.postToApp(jsonRpcNotification('ui/notifications/tool-input',
      `{"arguments":${call.argumentsJson.length > 0 ? call.argumentsJson : '{}'}}`));
    if (call.hasResult) {
      await this.postToApp(jsonRpcNotification('ui/notifications/tool-result', call.resultJson));
    }
  }

  private async handleMcpMessage(payload: string): Promise<void> {
    if (!this.mcpBridgeEnabled()) {
      return;
    }
    const message = readMessage(payload);
    if (message === null) {
      return;
    }
    const method: string = messageMethod(message);
    const id: string | number | null = messageId(message);
    if (method.length === 0) {
      return;
    }
    if (id === null) {
      await this.handleNotificationOnly(payload);
      return;
    }
    const params: Object | undefined = messageParams(message);
    if (method === 'ui/initialize') {
      const requested: string = paramString(params, 'protocolVersion');
      const version: string = requested === MCP_APP_PROTOCOL_VERSION ? requested : MCP_APP_PROTOCOL_VERSION;
      await this.postToApp(jsonRpcResult(id, `{"protocolVersion":${JSON.stringify(version)},` +
        '"hostInfo":{"name":"t3-code","version":"harmony"},' +
        '"hostCapabilities":{"openLinks":{},"serverTools":{},"serverResources":{},"message":{"text":{}}},' +
        `"hostContext":${this.hostContextJson()}}`));
      return;
    }
    if (method === 'ping') {
      await this.postToApp(jsonRpcResult(id, '{}'));
      return;
    }
    if (method === 'ui/notifications/initialized') {
      return;
    }
    if (method === 'tools/call') {
      await this.handleToolsCall(id, params);
      return;
    }
    if (method === 'resources/read') {
      await this.handleResourcesRead(id, params);
      return;
    }
    if (method === 'ui/open-link') {
      await this.handleOpenLink(id, params);
      return;
    }
    if (method === 'ui/message') {
      await this.handleUiMessage(id, params);
      return;
    }
    if (method === 'ui/request-display-mode') {
      await this.postToApp(jsonRpcResult(id, '{"mode":"inline"}'));
      return;
    }
    await this.postToApp(jsonRpcError(id, -32601, `Method not found: ${method}`));
  }

  private async handleNotificationOnly(payload: string): Promise<void> {
    const message = readMessage(payload);
    if (message === null) {
      return;
    }
    if (messageMethod(message) === 'ui/notifications/initialized' && messageId(message) === null) {
      if (!this.mcpInitialized) {
        this.mcpInitialized = true;
        this.mcpBridgeStatus = 'MCP host connected';
        await this.loadStoredToolCall();
      }
    }
  }

  private async handleToolsCall(id: string | number, params: Object | undefined): Promise<void> {
    const rpc: McpRpcCaller | null = this.mcpRpc;
    const name: string = paramString(params, 'name').trim();
    const args: Object | undefined = paramObject(params, 'arguments');
    if (rpc === null || name.length === 0) {
      await this.postToApp(jsonRpcError(id, -32602, 'tools/call needs a tool name and object arguments.'));
      return;
    }
    const target: McpRpcTarget = this.mcpTarget();
    const infoPayload: McpToolInfoPayload = new McpToolInfoPayload();
    infoPayload.threadId = target.threadId;
    infoPayload.itemId = target.itemId;
    infoPayload.name = name;
    let flags: string = '';
    try {
      flags = toolInfoFlags(await rpc('mcpApps.toolInfo', infoPayload));
    } catch (caught) {
      await this.postToApp(jsonRpcError(id, -32000, this.errorTextOf(caught as Object)));
      return;
    }
    if (!flags.startsWith('c')) {
      await this.postToApp(jsonRpcError(id, -32000, 'This app cannot call that tool.'));
      return;
    }
    if (flags.charAt(1) !== 'r') {
      const title: string = flags.substring(flags.indexOf('|') + 1);
      const allowed: boolean = await this.confirmFromApp(CONFIRM_TOOL,
        `Allow this MCP app to run ${title.length > 0 ? title : name}?`,
        args !== undefined ? objectJson(args) : '{}');
      if (!allowed) {
        await this.postToApp(jsonRpcError(id, -32000, 'Declined by the user.'));
        return;
      }
    }
    const callPayload: McpCallToolPayload = new McpCallToolPayload();
    callPayload.threadId = target.threadId;
    callPayload.itemId = target.itemId;
    callPayload.name = name;
    callPayload.arguments = args !== undefined ? args as Record<string, Object> : {};
    try {
      const result: object = await rpc('mcpApps.callTool', callPayload);
      await this.postToApp(jsonRpcResult(id, normalizeToolResultJson(result)));
    } catch (caught) {
      await this.postToApp(jsonRpcError(id, -32000, this.errorTextOf(caught as Object)));
    }
  }

  private async handleResourcesRead(id: string | number, params: Object | undefined): Promise<void> {
    const rpc: McpRpcCaller | null = this.mcpRpc;
    const uri: string = paramString(params, 'uri').trim();
    if (rpc === null || uri.length === 0) {
      await this.postToApp(jsonRpcError(id, -32602, 'resources/read needs a uri.'));
      return;
    }
    const target: McpRpcTarget = this.mcpTarget();
    const payload: McpReadResourcePayload = new McpReadResourcePayload();
    payload.threadId = target.threadId;
    payload.itemId = target.itemId;
    payload.uri = uri;
    try {
      const result: object = await rpc('mcpApps.readResource', payload);
      const encoded: string | undefined = JSON.stringify(result);
      await this.postToApp(jsonRpcResult(id, typeof encoded === 'string' ? encoded : '{}'));
    } catch (caught) {
      await this.postToApp(jsonRpcError(id, -32000, this.errorTextOf(caught as Object)));
    }
  }

  private async handleOpenLink(id: string | number, params: Object | undefined): Promise<void> {
    const url: string = paramString(params, 'url').trim();
    if (!isHttpOrHttpsUrl(url)) {
      await this.postToApp(jsonRpcError(id, -32602, 'Only http(s) links can be opened.'));
      return;
    }
    const allowed: boolean = await this.confirmFromApp(CONFIRM_LINK, 'Open a link from this MCP app?', url);
    if (!allowed) {
      await this.postToApp(jsonRpcError(id, -32000, 'Declined by the user.'));
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(url, { appLinkingOnly: false });
      await this.postToApp(jsonRpcResult(id, '{}'));
    } catch (_caught) {
      await this.postToApp(jsonRpcError(id, -32000, 'The link could not be opened.'));
    }
  }

  private async handleUiMessage(id: string | number, params: Object | undefined): Promise<void> {
    const role: string = paramString(params, 'role');
    const text: string = uiMessageText(params);
    if (role !== 'user' || text.length === 0) {
      await this.postToApp(jsonRpcError(id, -32602, 'Only text messages from the user role are supported.'));
      return;
    }
    const allowed: boolean = await this.confirmFromApp(CONFIRM_MESSAGE, 'Send this message from this MCP app?', text);
    if (!allowed) {
      await this.postToApp(jsonRpcError(id, -32000, 'Declined by the user.'));
      return;
    }
    try {
      await this.mcpSendMessage(text);
      await this.postToApp(jsonRpcResult(id, '{}'));
    } catch (caught) {
      await this.postToApp(jsonRpcError(id, -32000, this.errorTextOf(caught as Object)));
    }
  }

  @Builder
  FallbackCard() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        NativeIcon({
          name: this.mode === 'mcp-app' ? NativeIcons.WORK_TOOL : NativeIcons.WORK_WEB,
          glyphSize: 16,
          color: this.pending ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
        });
        Text(this.title.length > 0 ? this.title : this.cardKindLabel())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text(this.fallbackHint())
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');

      if (this.mode === 'mcp-app' && !this.pending && this.mcpResourceUriLabel().length > 0) {
        Text(this.mcpResourceUriLabel())
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .copyOption(CopyOptions.LocalDevice);
      }

      if (!this.pending && this.loadError.length > 0) {
        Text('Retry')
          .fontSize(13)
          .fontColor(IosTheme.PRIMARY)
          .onClick((): void => {
            void this.refreshPreview();
          });
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .borderWidth(1)
    .borderColor(IosTheme.BORDER)
    .margin({ top: 4, bottom: 8 })
    .accessibilityText(`${this.cardKindLabel()}: ${this.title}`);
  }

  @Builder
  private ConfirmOverlay() {
    Column() {
      Column({ space: 12 }) {
        Text(this.mcpConfirmTitle)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%');
        if (this.mcpConfirmBody.length > 0) {
          Scroll() {
            Text(this.mcpConfirmBody)
              .fontSize(12)
              .fontFamily('monospace')
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%');
          }
          .constraintSize({ maxHeight: 160 })
          .width('100%');
        }
        Row({ space: 10 }) {
          Button('Decline')
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick(() => {
              this.settleConfirm(false);
            });
          Button(this.mcpConfirmKind === 'link' ? 'Open' : (this.mcpConfirmKind === 'message' ? 'Send' : 'Allow'))
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .onClick(() => {
              this.settleConfirm(true);
            });
        }
        .width('100%');
      }
      .width('86%')
      .padding(16)
      .borderRadius(14)
      .backgroundColor(IosTheme.CARD_BG)
      .borderWidth(1)
      .borderColor(IosTheme.BORDER);
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000');
  }

  build() {
    Stack() {
    if (this.previewUrl.length === 0 || this.pending) {
      this.FallbackCard();
    } else {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          NativeIcon({
            name: this.mode === 'mcp-app' ? NativeIcons.WORK_TOOL : NativeIcons.WORK_WEB,
            glyphSize: 14,
            color: IosTheme.FOREGROUND_MUTED,
          });
          Text(this.title.length > 0 ? this.title : this.cardKindLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .layoutWeight(1);
          if (this.loading) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color(IosTheme.FOREGROUND_MUTED);
          } else if (this.previewUrl.length > 0) {
            Text('Expand')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.PRIMARY)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(8)
              .backgroundColor(IosTheme.SUBTLE_BG)
              .onClick(() => {
                this.fullscreenOpen = true;
              });
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 });

        if (this.mode === 'mcp-app') {
          Text(this.mcpBridgeEnabled()
            ? (this.mcpBridgeStatus.length > 0 ? this.mcpBridgeStatus : 'MCP host bridge ready — waiting for the app to initialize.')
            : 'Preview only — MCP tool bridge (callTool/readResource) not on Harmony yet.')
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%')
            .padding({ left: 4, right: 4, bottom: 2 });
        }

        Web({ src: this.previewUrl, controller: this.controller })
          .width('100%')
          .height(this.previewHeight)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .javaScriptProxy({
            object: this.mcpProxy,
            name: 't3HarmonyMcp',
            methodList: ['post'],
            controller: this.controller,
          })
          .javaScriptOnDocumentStart(this.mode === 'mcp-app' ? this.mcpDocumentScripts : [])
          .backgroundColor(IosTheme.SUBTLE_BG)
          .borderRadius(12)
          .clip(true)
          .onPageEnd((_event: Object) => {
            void this.measureAndFitHeight();
          })
          .onErrorReceive((_event: Object) => {
            this.loadError = 'Preview failed to load.';
            this.previewUrl = '';
          });
      }
      .width('100%')
      .padding({ left: 2, right: 2, top: 4, bottom: 8 })
      .accessibilityText(`${this.cardKindLabel()} web: ${this.title}`);
    }
      if (this.mcpConfirmKind !== '') {
        this.ConfirmOverlay();
      }
    }
    .width('100%')
    .alignContent(Alignment.Center)
    .bindSheet($$this.fullscreenOpen, this.FullscreenPreviewSheet(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.fullscreenOpen = false;
      },
    });
  }

  @Builder
  private FullscreenPreviewSheet() {
    Column() {
      Row({ space: 10 }) {
        Text(this.title.length > 0 ? this.title : this.cardKindLabel())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Text('Close')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .onClick(() => {
            this.fullscreenOpen = false;
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 10 });
      Divider().strokeWidth('1px').color(IosTheme.BORDER_SUBTLE);
      if (this.previewUrl.length > 0) {
        Web({ src: this.previewUrl, controller: this.fullscreenController })
          .width('100%')
          .layoutWeight(1)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .backgroundColor(IosTheme.SCREEN_BG);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
