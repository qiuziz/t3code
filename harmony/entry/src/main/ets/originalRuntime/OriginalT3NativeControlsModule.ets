import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { http } from '@kit.NetworkKit';
import { common, Want, wantConstant } from "@kit.AbilityKit";
import { fileIo as fs, fileUri, picker } from "@kit.CoreFileKit";
import { filePreview } from "@kit.PreviewKit";
import { systemShare } from "@kit.ShareKit";
import { photoAccessHelper } from "@kit.MediaLibraryKit";
import { uniformTypeDescriptor as utd } from "@kit.ArkData";
import { i18n } from "@kit.LocalizationKit";
import { UITurboModule, UITurboModuleContext } from "@rnoh/react-native-openharmony";
import { cryptoFramework } from "@kit.CryptoArchitectureKit";
import {
  bigintToFixed32,
  bytesToBigint,
  derSignatureToRaw,
} from "./OriginalDpopSignatureCodec";

interface PreviewSession {
  key: string;
  // pending | opening | downloading | openingKit | kit | openingExternal | external | sharing
  state: string;
  names: string[];
  selectedIndex: number;
  openedAtMs: number;
  launchBgSeq: number;
  launchFgSeq: number;
  sawBackground: boolean;
  revealed: boolean;
  finished: boolean;
  probing: boolean;
  probingSinceMs: number;
  probeTimer: number;
  externalTimer: number;
  tempPath: string;
  promise: Promise<void>;
  resolve: () => void;
  reject: (error: Error) => void;
}

interface RemotePreviewMaterial {
  uri: string;
  mimeType: string;
  ext: string;
}

export interface PreviewHostLifecycleSink {
  onHostForeground(): void;
  onHostBackground(): void;
}

/**
 * Bridges EntryAbility lifecycle into the native controls module. PreviewKit's openPreview()
 * resolves when the preview window has opened (not when the user closes it), so close detection
 * needs both hasDisplayed() polling and foreground/background transitions for external viewers.
 */
class PreviewLifecycleHub {
  private static readonly sinks: PreviewHostLifecycleSink[] = [];
  private static backgroundCount: number = 0;
  private static foregroundCount: number = 0;
  private static hostForeground: boolean = true;

  public static addSink(sink: PreviewHostLifecycleSink): void {
    if (PreviewLifecycleHub.sinks.indexOf(sink) < 0) {
      PreviewLifecycleHub.sinks.push(sink);
    }
  }

  public static removeSink(sink: PreviewHostLifecycleSink): void {
    const at: number = PreviewLifecycleHub.sinks.indexOf(sink);
    if (at >= 0) {
      PreviewLifecycleHub.sinks.splice(at, 1);
    }
  }

  public static notifyBackground(): void {
    PreviewLifecycleHub.backgroundCount += 1;
    PreviewLifecycleHub.hostForeground = false;
    const snapshot: PreviewHostLifecycleSink[] = PreviewLifecycleHub.sinks.slice();
    for (let i: number = 0; i < snapshot.length; i++) {
      try {
        snapshot[i].onHostBackground();
      } catch (_caught) {}
    }
  }

  public static notifyForeground(): void {
    PreviewLifecycleHub.foregroundCount += 1;
    PreviewLifecycleHub.hostForeground = true;
    const snapshot: PreviewHostLifecycleSink[] = PreviewLifecycleHub.sinks.slice();
    for (let i: number = 0; i < snapshot.length; i++) {
      try {
        snapshot[i].onHostForeground();
      } catch (_caught) {}
    }
  }

  public static backgroundSequence(): number {
    return PreviewLifecycleHub.backgroundCount;
  }

  public static foregroundSequence(): number {
    return PreviewLifecycleHub.foregroundCount;
  }

  public static isHostForeground(): boolean {
    return PreviewLifecycleHub.hostForeground;
  }
}

export function notifyPreviewHostBackground(): void {
  PreviewLifecycleHub.notifyBackground();
}

export function notifyPreviewHostForeground(): void {
  PreviewLifecycleHub.notifyForeground();
}

const PREVIEW_PROBE_INTERVAL_MS: number = 200;
const PREVIEW_PROBE_FAST_MS: number = 120;
const PREVIEW_OPEN_DISPLAY_GRACE_MS: number = 1500;
const PREVIEW_PROBE_FAILURE_GRACE_MS: number = 4000;
const EXTERNAL_NO_BACKGROUND_GRACE_MS: number = 1800;
const REMOTE_PREVIEW_DIR_NAME: string = 't3-preview-remote';
const REMOTE_PREVIEW_CONNECT_TIMEOUT_MS: number = 15000;
const REMOTE_PREVIEW_READ_TIMEOUT_MS: number = 60000;
const REMOTE_PREVIEW_MAX_BYTES: number = 100 * 1024 * 1024;

function stripFileScheme(uri: string): string {
  if (!uri) return "";
  if (uri.startsWith("file://")) {
    const rest = uri.slice("file://".length);
    // Handle file://com.qiuz.t3code.mobile/data/... vs file:///data/...
    if (rest.startsWith("/")) {
      return rest;
    }
    const slash = rest.indexOf("/");
    return slash >= 0 ? rest.slice(slash) : rest;
  }
  return uri;
}

function isRemoteHttpUri(uri: string): boolean {
  return uri.startsWith("http://") || uri.startsWith("https://");
}

function inferExtension(path: string, mimeType: string): string {
  const clean = path.split("?")[0].split("#")[0];
  const dot = clean.lastIndexOf(".");
  if (dot >= 0 && dot < clean.length - 1) {
    const ext = clean.slice(dot + 1).toLowerCase();
    if (ext.length <= 6 && /^[a-z0-9]+$/.test(ext)) return ext;
  }
  const m = mimeType.toLowerCase();
  if (m.includes("mp4")) return "mp4";
  if (m.includes("quicktime")) return "mov";
  if (m.includes("webm")) return "webm";
  if (m.includes("png")) return "png";
  if (m.includes("jpeg") || m.includes("jpg")) return "jpg";
  if (m.includes("webp")) return "webp";
  if (m.includes("gif")) return "gif";
  if (m.includes("pdf")) return "pdf";
  if (m.includes("wav")) return "wav";
  if (m.includes("mpeg")) return "mp3";
  if (m.includes("html")) return "html";
  if (m.includes("json")) return "json";
  if (m.includes("text")) return "txt";
  return "bin";
}

function inferMimeType(ext: string, fallback: string): string {
  switch (ext) {
    case "mp4": return "video/mp4";
    case "mov": return "video/quicktime";
    case "mkv": return "video/x-matroska";
    case "webm": return "video/webm";
    case "png": return "image/png";
    case "jpg":
    case "jpeg": return "image/jpeg";
    case "webp": return "image/webp";
    case "gif": return "image/gif";
    case "svg": return "image/svg+xml";
    case "pdf": return "application/pdf";
    case "txt":
    case "md":
    case "log":
    case "ts":
    case "tsx":
    case "js":
    case "jsx":
    case "py":
    case "rs":
    case "go":
    case "java":
    case "cpp":
    case "c":
    case "h":
    case "ets":
    case "sh":
    case "yaml":
    case "yml":
    case "toml": return "text/plain";
    case "json": return "application/json";
    case "html":
    case "htm": return "text/html";
    case "wav": return "audio/wav";
    case "mp3": return "audio/mpeg";
    case "m4a": return "audio/mp4";
    default: return fallback || "application/octet-stream";
  }
}

function normalizeMimeType(raw: string): string {
  if (!raw) return "";
  const semi: number = raw.indexOf(";");
  return (semi >= 0 ? raw.slice(0, semi) : raw).trim().toLowerCase();
}

function responseHeaderContentType(header: Object | undefined): string {
  if (!header) return "";
  try {
    const rec = header as Record<string, Object>;
    const keys: string[] = Object.keys(rec);
    for (let i: number = 0; i < keys.length; i++) {
      if (keys[i].toLowerCase() === 'content-type') {
        const value: Object = rec[keys[i]];
        if (typeof value === 'string') {
          return normalizeMimeType(value);
        }
      }
    }
  } catch (_) {}
  return "";
}

function resolveUtdType(ext: string): string {
  try {
    const id = utd.getUniformDataTypeByFilenameExtension(`.${ext}`);
    if (id && id.length > 0) return id;
  } catch (_) {}
  return utd.UniformDataType.FILE;
}

class OriginalT3NativeControlsModule extends UITurboModule implements PreviewHostLifecycleSink {
  public is24HourFormat(): boolean {
    try {
      return i18n.System.is24HourClock();
    } catch (_error) {
      return true;
    }
  }

  private readonly sessions: Map<string, PreviewSession> = new Map();
  private sessionSequence: number = 0;
  private previewDownloadSequence: number = 0;
  private lifecycleRegistered: boolean = false;
  private hostInBackground: boolean = false;

  private ensureLifecycleRegistered(): void {
    if (!this.lifecycleRegistered) {
      this.lifecycleRegistered = true;
      PreviewLifecycleHub.addSink(this);
    }
  }

  public onHostBackground(): void {
    this.hostInBackground = true;
    this.sessions.forEach((session: PreviewSession): void => {
      if (session.finished) {
        return;
      }
      if (session.state === 'openingKit' || session.state === 'kit' ||
        session.state === 'openingExternal' || session.state === 'external') {
        session.sawBackground = true;
        if (session.externalTimer >= 0) {
          clearTimeout(session.externalTimer);
          session.externalTimer = -1;
        }
      }
    });
  }

  public onHostForeground(): void {
    this.hostInBackground = false;
    const snapshot: PreviewSession[] = [];
    this.sessions.forEach((session: PreviewSession): void => {
      if (!session.finished) {
        snapshot.push(session);
      }
    });
    for (let i: number = 0; i < snapshot.length; i++) {
      const session: PreviewSession = snapshot[i];
      if (session.finished) {
        continue;
      }
      if (session.state === 'external') {
        if (session.sawBackground || PreviewLifecycleHub.backgroundSequence() > session.launchBgSeq) {
          this.completeSession(session);
        }
      } else if (session.state === 'kit') {
        if (session.probeTimer >= 0) {
          clearTimeout(session.probeTimer);
          session.probeTimer = -1;
        }
        // Returning to the foreground restarts the never-revealed grace window: the window may
        // have been blocked behind a system consent dialog while the host was backgrounded.
        session.openedAtMs = Date.now();
        // A hasDisplayed probe issued before backgrounding may never settle after freeze/unfreeze;
        // release the in-flight guard so the foreground re-probe is not dropped forever.
        session.probing = false;
        session.probingSinceMs = 0;
        const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
        if (context) {
          this.probeKitDisplayed(session, context);
        } else {
          this.completeSession(session);
        }
      }
    }
  }

  private toSandboxUri(rawUri: string): string {
    if (isRemoteHttpUri(rawUri)) {
      return rawUri;
    }
    const localPath = stripFileScheme(rawUri);
    if (!localPath) {
      return rawUri;
    }
    try {
      return fileUri.getUriFromPath(localPath);
    } catch (_) {
      return rawUri.startsWith("file://") ? rawUri : `file://${localPath}`;
    }
  }

  private async closePreviewSafe(): Promise<void> {
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!context) {
      return;
    }
    try {
      await filePreview.closePreview(context);
    } catch (_) {}
  }

  private createSession(identifier: string, names: string[], selectedIndex: number): PreviewSession {
    let resolveFn: () => void = (): void => {};
    let rejectFn: (error: Error) => void = (_error: Error): void => {};
    const promise: Promise<void> = new Promise<void>((resolve, reject): void => {
      resolveFn = resolve;
      rejectFn = reject;
    });
    const key: string = (typeof identifier === 'string' && identifier.length > 0)
      ? identifier
      : `__t3_preview_${++this.sessionSequence}`;
    const existing = this.sessions.get(key);
    if (existing !== undefined) {
      // A caller reused an identifier without unmounting the previous presentation. Release the
      // older promise so the shared modal cannot stay stuck; the singleton preview is reused.
      this.completeSession(existing);
    }
    const session: PreviewSession = {
      key: key,
      state: 'pending',
      names: names,
      selectedIndex: selectedIndex,
      openedAtMs: 0,
      launchBgSeq: PreviewLifecycleHub.backgroundSequence(),
      launchFgSeq: PreviewLifecycleHub.foregroundSequence(),
      sawBackground: false,
      revealed: false,
      finished: false,
      probing: false,
      probingSinceMs: 0,
      probeTimer: -1,
      externalTimer: -1,
      tempPath: '',
      promise: promise,
      resolve: resolveFn,
      reject: rejectFn,
    };
    this.sessions.set(key, session);
    this.ensureLifecycleRegistered();
    return session;
  }

  private clearTimers(session: PreviewSession): void {
    if (session.probeTimer >= 0) {
      clearTimeout(session.probeTimer);
      session.probeTimer = -1;
    }
    if (session.externalTimer >= 0) {
      clearTimeout(session.externalTimer);
      session.externalTimer = -1;
    }
  }

  private removeTempFile(path: string): void {
    if (!path) return;
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (_) {}
  }

  private cleanupSessionTemp(session: PreviewSession): void {
    const path: string = session.tempPath;
    session.tempPath = '';
    this.removeTempFile(path);
  }

  private ensureRemotePreviewTempDir(dirPath: string): void {
    try {
      if (!fs.accessSync(dirPath)) {
        fs.mkdirSync(dirPath, true);
      }
    } catch (_) {
      try { fs.mkdirSync(dirPath, true); } catch (_) {}
    }
  }

  private pruneRemotePreviewTempDir(dirPath: string): void {
    const active: Set<string> = new Set<string>();
    this.sessions.forEach((session: PreviewSession): void => {
      if (session.tempPath && session.tempPath.length > 0) {
        active.add(session.tempPath);
      }
    });
    try {
      const names: string[] = fs.listFileSync(dirPath);
      for (let i: number = 0; i < names.length; i++) {
        const fullPath: string = `${dirPath}/${names[i]}`;
        if (!active.has(fullPath)) {
          this.removeTempFile(fullPath);
        }
      }
    } catch (_) {}
  }

  private async downloadRemotePreview(
    session: PreviewSession,
    context: common.UIAbilityContext,
    url: string,
    fallbackMime: string
  ): Promise<RemotePreviewMaterial | null> {
    const dirPath: string = `${context.cacheDir}/${REMOTE_PREVIEW_DIR_NAME}`;
    this.ensureRemotePreviewTempDir(dirPath);
    this.pruneRemotePreviewTempDir(dirPath);
    const request = http.createHttp();
    let body: ArrayBuffer | null = null;
    let headerMimeType: string = '';
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: REMOTE_PREVIEW_CONNECT_TIMEOUT_MS,
        readTimeout: REMOTE_PREVIEW_READ_TIMEOUT_MS,
        usingCache: false,
        maxLimit: REMOTE_PREVIEW_MAX_BYTES,
      };
      const response: http.HttpResponse = await request.request(url, options);
      if (session.finished) {
        return null;
      }
      const status: number = response.responseCode;
      if (status < 200 || status >= 300) {
        throw new Error(`Remote preview download failed: HTTP ${status}`);
      }
      headerMimeType = responseHeaderContentType(response.header);
      if (response.result instanceof ArrayBuffer && response.result.byteLength > 0) {
        body = response.result;
      }
    } finally {
      try { request.destroy(); } catch (_) {}
    }
    if (session.finished) {
      return null;
    }
    if (body === null) {
      throw new Error('Remote preview download returned an empty body');
    }
    const mimeHint: string = headerMimeType.length > 0 ? headerMimeType : fallbackMime;
    let ext: string = inferExtension(url, mimeHint);
    if (ext === 'bin' && headerMimeType.length > 0) {
      ext = inferExtension('', headerMimeType);
    }
    const mimeType: string = headerMimeType.length > 0 ? headerMimeType : inferMimeType(ext, fallbackMime);
    const fileName: string = `preview-${Date.now()}-${++this.previewDownloadSequence}.${ext}`;
    const destPath: string = `${dirPath}/${fileName}`;
    session.tempPath = destPath;
    try {
      const file = fs.openSync(
        destPath,
        fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC
      );
      try {
        fs.writeSync(file.fd, body);
        fs.fsyncSync(file.fd);
      } finally {
        try { fs.closeSync(file); } catch (_) {}
      }
    } catch (error) {
      this.removeTempFile(destPath);
      session.tempPath = '';
      throw error instanceof Error ? error : new Error(String(error));
    }
    if (session.finished) {
      this.cleanupSessionTemp(session);
      return null;
    }
    let uri: string = '';
    try {
      uri = fileUri.getUriFromPath(destPath);
    } catch (_) {
      uri = `file://${destPath}`;
    }
    return {
      uri: uri,
      mimeType: mimeType,
      ext: ext,
    };
  }

  private completeSession(session: PreviewSession): void {
    if (session.finished) {
      return;
    }
    this.clearTimers(session);
    session.finished = true;
    if (this.sessions.get(session.key) === session) {
      this.sessions.delete(session.key);
    }
    this.cleanupSessionTemp(session);
    session.resolve();
  }

  private failSession(session: PreviewSession, error: Error): void {
    if (session.finished) {
      return;
    }
    this.clearTimers(session);
    session.finished = true;
    if (this.sessions.get(session.key) === session) {
      this.sessions.delete(session.key);
    }
    this.cleanupSessionTemp(session);
    session.reject(error);
  }

  private launchSession(
    session: PreviewSession,
    uri: string,
    title: string,
    fallbackMime: string
  ): void {
    if (session.finished) {
      return;
    }
    session.state = 'opening';
    this.openSessionFlow(session, uri, title, fallbackMime).catch((error: Object): void => {
      this.failSession(session, error instanceof Error ? error : new Error(String(error)));
    });
  }

  private async openSessionFlow(
    session: PreviewSession,
    uri: string,
    title: string,
    fallbackMime: string
  ): Promise<void> {
    if (!uri) {
      this.completeSession(session);
      return;
    }
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!context) {
      this.completeSession(session);
      return;
    }
    const remoteSource: boolean = isRemoteHttpUri(uri);
    let ext = inferExtension(uri, fallbackMime);
    let mimeType = inferMimeType(ext, fallbackMime);
    let targetUri = this.toSandboxUri(uri);

    if (remoteSource) {
      // PreviewKit cannot open remote http(s) URLs and the old startAbility path handed them to
      // the system browser. Download into the app cache first, then use the same local PreviewKit
      // session/close-detection flow as local attachments.
      session.state = 'downloading';
      const material: RemotePreviewMaterial | null =
        await this.downloadRemotePreview(session, context, uri, fallbackMime);
      if (session.finished) {
        return;
      }
      if (material === null) {
        this.completeSession(session);
        return;
      }
      targetUri = material.uri;
      mimeType = material.mimeType;
      ext = material.ext;
    }
    const displayTitle = (title && title.trim().length > 0) ? title.trim() : `Preview.${ext}`;

    if (!isRemoteHttpUri(targetUri)) {
      let canOpen: boolean = false;
      try {
        canOpen = await filePreview.canPreview(context, targetUri);
      } catch (_previewErr) {
        canOpen = false;
      }
      if (session.finished) {
        return;
      }
      if (canOpen) {
        const info: filePreview.PreviewInfo = {
          title: displayTitle,
          uri: targetUri,
          mimeType: mimeType,
        };
        const kitBgSeq: number = PreviewLifecycleHub.backgroundSequence();
        const kitFgSeq: number = PreviewLifecycleHub.foregroundSequence();
        session.state = 'openingKit';
        session.launchBgSeq = kitBgSeq;
        session.launchFgSeq = kitFgSeq;
        let opened: boolean = false;
        try {
          // PreviewKit resolves when the preview window has been opened, NOT when the user
          // closes it. Keep this session's promise pending until close is actually observed.
          await filePreview.openPreview(context, info);
          opened = true;
        } catch (_previewErr) {
          opened = false;
        }
        if (opened) {
          if (session.finished) {
            // The JS modal was dismissed while openPreview was in flight. The window exists
            // now, so closePreview is effective (calling it before creation is a no-op).
            await this.closePreviewSafe();
            return;
          }
          session.state = 'kit';
          session.openedAtMs = Date.now();
          session.revealed = false;
          session.sawBackground = session.sawBackground ||
            PreviewLifecycleHub.backgroundSequence() > kitBgSeq;
          this.scheduleKitProbe(session, context, 0);
          return;
        }
      }
    }
    if (session.finished) {
      return;
    }
    if (remoteSource || isRemoteHttpUri(targetUri)) {
      // Remote media must never be redirected to an external browser. If PreviewKit declined the
      // downloaded file, complete the session instead of launching startAbility.
      hilog.warn(0x0000, 'T3Preview', 'PreviewKit unavailable for remote media; refusing external viewer identifier=%{public}s',
        session.key);
      this.completeSession(session);
      return;
    }

    const want: Want = {
      action: "ohos.want.action.viewData",
      uri: targetUri,
      type: mimeType,
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
    };
    const externalBgSeq: number = PreviewLifecycleHub.backgroundSequence();
    const externalFgSeq: number = PreviewLifecycleHub.foregroundSequence();
    session.state = 'openingExternal';
    session.launchBgSeq = externalBgSeq;
    session.launchFgSeq = externalFgSeq;
    try {
      // startAbility resolves once the other ability has been launched, not when the user
      // returns. Hold the presentation until our ability backgrounds and comes back, or until
      // it becomes clear the ability stayed in the foreground (multi-window viewer).
      await context.startAbility(want);
    } catch (_viewErr) {
      if (session.finished) {
        return;
      }
      if (!isRemoteHttpUri(uri)) {
        session.state = 'sharing';
        await this.shareFileFromSource(uri, displayTitle, "");
        this.completeSession(session);
      } else {
        this.completeSession(session);
      }
      return;
    }
    if (session.finished) {
      return;
    }
    session.state = 'external';
    session.openedAtMs = Date.now();
    session.sawBackground = session.sawBackground ||
      PreviewLifecycleHub.backgroundSequence() > externalBgSeq;
    if (session.sawBackground && PreviewLifecycleHub.foregroundSequence() > externalFgSeq) {
      // The external viewer opened and was dismissed before startAbility resolved.
      this.completeSession(session);
      return;
    }
    if (!session.sawBackground) {
      session.externalTimer = setTimeout((): void => {
        session.externalTimer = -1;
        if (session.finished) {
          return;
        }
        if (!session.sawBackground && PreviewLifecycleHub.backgroundSequence() <= session.launchBgSeq) {
          // No background transition followed startAbility: the viewer did not take over our
          // ability (or was shown in another window). Do not keep the shared modal pending.
          this.completeSession(session);
        }
      }, EXTERNAL_NO_BACKGROUND_GRACE_MS);
    }
  }

  private finishKitSession(session: PreviewSession): void {
    if (session.finished) {
      return;
    }
    // Confirm the PreviewKit window is closed before releasing JS/temp cache files so the
    // viewer never loses its backing file while still on screen.
    void this.closePreviewSafe().then((): void => {
      if (!session.finished) {
        this.completeSession(session);
      }
    });
  }

  private scheduleKitProbe(
    session: PreviewSession,
    context: common.UIAbilityContext,
    delayMs: number
  ): void {
    if (session.finished) {
      return;
    }
    if (session.probeTimer >= 0) {
      clearTimeout(session.probeTimer);
      session.probeTimer = -1;
    }
    session.probeTimer = setTimeout((): void => {
      session.probeTimer = -1;
      this.probeKitDisplayed(session, context);
    }, delayMs);
  }

  private handleKitProbeFailure(session: PreviewSession, context: common.UIAbilityContext): void {
    if (session.finished) {
      return;
    }
    const now: number = Date.now();
    const hostForeground: boolean = PreviewLifecycleHub.isHostForeground();
    if (hostForeground && now - session.openedAtMs >= PREVIEW_PROBE_FAILURE_GRACE_MS) {
      const backgroundObserved: boolean = session.sawBackground ||
        PreviewLifecycleHub.backgroundSequence() > session.launchBgSeq;
      hilog.warn(0x0000, 'T3Preview', 'hasDisplayed unavailable; finishing identifier=%{public}s background=%{public}s',
        session.key, String(backgroundObserved));
      this.finishKitSession(session);
      return;
    }
    this.scheduleKitProbe(session, context, PREVIEW_PROBE_INTERVAL_MS);
  }

  private probeKitDisplayed(session: PreviewSession, context: common.UIAbilityContext): void {
    if (session.finished) {
      return;
    }
    const probeStartedAt: number = Date.now();
    if (session.probing) {
      if (probeStartedAt - session.probingSinceMs < PREVIEW_PROBE_INTERVAL_MS * 2) {
        return;
      }
      // Watchdog: a hasDisplayed promise that never settles must not wedge the session.
      session.probing = false;
    }
    session.probing = true;
    session.probingSinceMs = probeStartedAt;
    try {
      filePreview.hasDisplayed(context).then((displayed: boolean): void => {
        session.probing = false;
        if (session.finished) {
          return;
        }
        const now: number = Date.now();
        if (displayed) {
          session.revealed = true;
          this.scheduleKitProbe(session, context, PREVIEW_PROBE_INTERVAL_MS);
          return;
        }
        const hostForeground: boolean = PreviewLifecycleHub.isHostForeground();
        const backgroundObserved: boolean = session.sawBackground ||
          PreviewLifecycleHub.backgroundSequence() > session.launchBgSeq;
        // Opening PreviewKit backgrounds T3 while hipreview is still up, including its first-run
        // permission dialog. hasDisplayed can be false during that window. Completing here
        // unlinks the downloaded file before the other process reads it (fileSize 0, 预览失败).
        // Keep the session and temp file until T3 is foreground again and the preview is gone.
        if (this.hostInBackground && backgroundObserved) {
          this.scheduleKitProbe(session, context, PREVIEW_PROBE_INTERVAL_MS);
          return;
        }
        if (session.revealed) {
          hilog.info(0x0000, 'T3Preview', 'preview closed identifier=%{public}s revealed=%{public}s background=%{public}s',
            session.key, String(session.revealed), String(backgroundObserved));
          this.finishKitSession(session);
          return;
        }
        if (!hostForeground) {
          // The host is backgrounded while PreviewKit launches (or a system consent dialog is
          // up). hasDisplayed=false here only means "window not created yet", never "closed".
          this.scheduleKitProbe(session, context, PREVIEW_PROBE_FAST_MS);
          return;
        }
        if (now - session.openedAtMs >= PREVIEW_OPEN_DISPLAY_GRACE_MS) {
          // openPreview succeeded but hasDisplayed never reported the window. Finish the JS
          // presentation after a short grace and explicitly close any window that did appear.
          hilog.warn(0x0000, 'T3Preview', 'preview window never reported displayed; closing identifier=%{public}s',
            session.key);
          this.finishKitSession(session);
          return;
        }
        this.scheduleKitProbe(session, context, PREVIEW_PROBE_FAST_MS);
      }).catch((_error: Object): void => {
        session.probing = false;
        this.handleKitProbeFailure(session, context);
      });
    } catch (_caught) {
      session.probing = false;
      this.handleKitProbeFailure(session, context);
    }
  }

  public isFilePreviewFinished(identifier: string): boolean {
    if (!identifier) {
      return true;
    }
    return !this.sessions.has(identifier);
  }

  public async presentVideo(
    uri: string,
    title: string,
    _sourceIdentifier: string,
    identifier: string
  ): Promise<void> {
    const session: PreviewSession = this.createSession(identifier, [], 0);
    this.launchSession(session, uri, title, "video/mp4");
    return session.promise;
  }

  public async presentFile(
    uri: string,
    name: string,
    _sourceIdentifier: string,
    identifier: string,
    _webLink?: boolean
  ): Promise<void> {
    const session: PreviewSession = this.createSession(identifier, [], 0);
    this.launchSession(session, uri, name, "application/octet-stream");
    return session.promise;
  }

  public async presentFiles(
    uris: Array<string | null>,
    names: string[],
    selectedIndex: number,
    _sourceIdentifiers: string[],
    identifier: string
  ): Promise<void> {
    const safeUris = Array.isArray(uris) ? uris : [];
    const safeNames = Array.isArray(names) ? names : [];
    const idx = (typeof selectedIndex === "number" && selectedIndex >= 0 && selectedIndex < safeUris.length)
      ? selectedIndex
      : 0;
    const chosenUri = safeUris[idx];
    const chosenName = safeNames[idx] ?? "Preview";
    const session: PreviewSession = this.createSession(identifier, safeNames, idx);
    if (typeof chosenUri === "string" && chosenUri.length > 0) {
      this.launchSession(session, chosenUri, chosenName, "image/png");
    } else {
      // URI has not finished downloading yet; hold the presentation (and the modal open)
      // until updateFile delivers the selected image, or dismissFile releases it.
      session.state = 'pending';
    }
    return session.promise;
  }

  public async updateFile(identifier: string, index: number, uri: string | null): Promise<void> {
    if (!identifier || typeof uri !== "string" || uri.length === 0) {
      return;
    }
    const session = this.sessions.get(identifier);
    if (!session || session.finished || session.state !== 'pending') {
      return;
    }
    if (index === session.selectedIndex || session.selectedIndex < 0) {
      const name = session.names[index] ?? "Preview";
      this.launchSession(session, uri, name, "image/png");
    }
  }

  public async dismissFile(identifier: string): Promise<void> {
    if (!identifier) {
      return;
    }
    const session = this.sessions.get(identifier);
    if (!session || session.finished) {
      // Idempotent cleanup: never close a preview window owned by a newer session.
      return;
    }
    const shouldCloseWindow: boolean = session.state === 'kit';
    const tempPath: string = session.tempPath;
    session.tempPath = '';
    this.completeSession(session);
    if (shouldCloseWindow) {
      // While openPreview is still in flight, openSessionFlow closes the window once it resolves.
      await this.closePreviewSafe();
    }
    this.removeTempFile(tempPath);
  }

  private async saveViaPicker(srcPath: string, suggestedName: string): Promise<void> {
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext;
    const documentPicker = new picker.DocumentViewPicker(context);
    const saveOpts = new picker.DocumentSaveOptions();
    saveOpts.newFileNames = [suggestedName];
    const uris = await documentPicker.save(saveOpts);
    if (!uris || uris.length === 0) return;
    const destUri = uris[0];
    const srcFile = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
    const destFile = fs.openSync(destUri, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC | fs.OpenMode.CREATE);
    try {
      fs.copyFileSync(srcFile.fd, destFile.fd);
    } finally {
      fs.closeSync(srcFile);
      fs.closeSync(destFile);
    }
  }

  // Save an image/video into the Harmony media library without a permanent WRITE_IMAGEVIDEO grant:
  // showAssetsCreationDialog (API 12+) prompts the user and returns app-writable media URIs.
  // Returns false on unsupported systems, user cancel/deny, or any framework error so callers can fall back.
  private async saveViaMediaLibrary(srcPath: string, mimeType: string, fileName: string): Promise<boolean> {
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!context) return false;
    const mime = (mimeType ?? "").toLowerCase();
    const ext = inferExtension(srcPath, mimeType ?? "");
    if (!ext || ext === "bin") return false;
    const isVideo = mime.startsWith("video/") ||
      ext === "mp4" || ext === "mov" || ext === "webm" || ext === "mkv" || ext === "3gp" || ext === "m4v";
    const isImage = mime.startsWith("image/") ||
      ext === "png" || ext === "jpg" || ext === "jpeg" || ext === "gif" || ext === "webp" ||
      ext === "heic" || ext === "heif" || ext === "bmp";
    if (!isVideo && !isImage) return false;
    try {
      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      const dot = fileName.lastIndexOf(".");
      let title = dot > 0 ? fileName.slice(0, dot) : fileName;
      title = title.replace(/[\\/:*?"'`<>|{}\[\].]/g, "_").trim();
      if (title.length === 0) {
        title = isVideo ? "t3code-video" : "t3code-image";
      } else if (title.length > 120) {
        title = title.slice(0, 120);
      }
      const config: photoAccessHelper.PhotoCreationConfig = {
        title: title,
        fileNameExtension: ext,
        photoType: isVideo ? photoAccessHelper.PhotoType.VIDEO : photoAccessHelper.PhotoType.IMAGE,
      };
      const srcUri = this.toSandboxUri(srcPath);
      const destUris: Array<string> = await helper.showAssetsCreationDialog([srcUri], [config]);
      if (!destUris || destUris.length === 0) return false;
      const destUri = destUris[0];
      if (!destUri) return false;
      const srcFile = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
      const destFile = fs.openSync(destUri, fs.OpenMode.READ_WRITE);
      try {
        fs.copyFileSync(srcFile.fd, destFile.fd);
      } finally {
        fs.closeSync(srcFile);
        fs.closeSync(destFile);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  public async shareFileFromSource(uri: string, title: string, _sourceIdentifier: string): Promise<void> {
    const localPath = stripFileScheme(uri);
    if (!localPath) return;
    const ext = inferExtension(localPath, "");
    const safeName = (title && title.trim().length > 0) ? title.trim() : `t3code-export.${ext}`;
    try {
      const context = this.ctx.uiAbilityContext as common.UIAbilityContext;
      const shareUri = this.toSandboxUri(uri);
      const data = new systemShare.SharedData({
        utd: resolveUtdType(ext),
        uri: shareUri,
        title: safeName,
      });
      const controller = new systemShare.ShareController(data);
      await controller.show(context, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE,
      });
    } catch (_) {
      try {
        await this.saveViaPicker(localPath, safeName);
      } catch (_err) {}
    }
  }

  // Harmony SQLite relationalStore stores cache payloads as UTF-8 TEXT directly;
  // mobile-database.ts accepts string | Uint8Array and reads plain strings without decompression.
  public async compressText(text: string): Promise<string> {
    return typeof text === "string" ? text : "";
  }

  public async decompressText(data: Object): Promise<string | null> {
    return typeof data === "string" ? data : null;
  }

  public async isProtectedDataAvailable(): Promise<boolean> {
    return true;
  }

  public async saveImageToLibrary(uri: string, mimeType: string, name: string): Promise<void> {
    const localPath = stripFileScheme(uri);
    if (!localPath) return;
    const ext = inferExtension(localPath, mimeType ?? "");
    const baseName = (name && name.trim().length > 0) ? name.trim() : `t3code-image.${ext}`;
    const fileName = baseName.includes(".") ? baseName : `${baseName}.${ext}`;
    try {
      await this.saveViaPicker(localPath, fileName);
    } catch (_) {
      await this.shareFileFromSource(uri, fileName, "");
    }
  }

  public async saveToMediaLibrary(uri: string, mimeType: string, name: string): Promise<void> {
    const localPath = stripFileScheme(uri);
    if (!localPath) return;
    const ext = inferExtension(localPath, mimeType ?? "");
    const baseName = (name && name.trim().length > 0) ? name.trim() : `t3code-media.${ext}`;
    const fileName = baseName.includes(".") ? baseName : `${baseName}.${ext}`;
    let saved = false;
    try {
      saved = await this.saveViaMediaLibrary(localPath, mimeType ?? "", fileName);
    } catch (_) {
      saved = false;
    }
    if (saved) return;
    try {
      await this.saveViaPicker(localPath, fileName);
    } catch (_) {
      await this.shareFileFromSource(uri, fileName, "");
    }
  }

  public async hasInstalledWidget(_kind: string): Promise<boolean> {
    return false;
  }

  public async applyShowcaseOrientation(orientation: string): Promise<void> {
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext;
    if (!context) return;
    try {
      const win = await window.getLastWindow(context);
      let target = window.Orientation.AUTO_ROTATION_RESTRICTED;
      if (orientation === "portrait") {
        target = window.Orientation.PORTRAIT;
      } else if (orientation === "landscape" || orientation === "landscape-left") {
        target = window.Orientation.LANDSCAPE;
      } else if (orientation === "landscape-right") {
        target = window.Orientation.LANDSCAPE_INVERTED;
      }
      await win.setPreferredOrientation(target);
    } catch (_) {}
  }

  // NATIVE-31. iOS apps/mobile/modules/t3-native-controls/ios/T3DpopKeys.swift:
  // :7-10 generate returns 32-byte private scalar + 65-byte uncompressed public point (0x04|x|y);
  // :12-14 matches compares the public point derived from the private scalar;
  // :16-19 sign returns ES256 as raw r‖s (64 bytes).
  private dpopBytes(value: Object): Uint8Array {
    if (value instanceof Uint8Array) {
      return value;
    }
    if (value instanceof ArrayBuffer) {
      return new Uint8Array(value);
    }
    if (Array.isArray(value)) {
      return new Uint8Array(value as number[]);
    }
    if (value !== null && typeof value === 'object') {
      const rec = value as Record<string, number>;
      const len = (value as Record<string, number>)['length'];
      if (typeof len === 'number') {
        const out = new Uint8Array(len);
        for (let i = 0; i < len; i++) out[i] = rec[String(i)] & 0xff;
        return out;
      }
    }
    throw new Error('DPoP argument is not bytes.');
  }

  private dpopParams(): cryptoFramework.ECCCommonParamsSpec {
    return cryptoFramework.ECCKeyUtil.genECCCommonParamsSpec('NID_X9_62_prime256v1');
  }

  private async dpopPrivateKey(scalar: Uint8Array): Promise<cryptoFramework.PriKey> {
    if (scalar.length !== 32) {
      throw new Error('A DPoP private key is 32 bytes.');
    }
    const spec: cryptoFramework.ECCPriKeySpec = {
      params: this.dpopParams(),
      sk: bytesToBigint(scalar),
      algName: 'ECC',
      specType: cryptoFramework.AsyKeySpecType.PRIVATE_KEY_SPEC,
    };
    return await cryptoFramework.createAsyKeyGeneratorBySpec(spec).generatePriKey();
  }

  private async dpopPublicKey(point: Uint8Array): Promise<cryptoFramework.PubKey> {
    if (point.length !== 65 || point[0] !== 0x04) {
      throw new Error('A DPoP public key is an uncompressed P-256 point.');
    }
    const pk: cryptoFramework.Point = {
      x: bytesToBigint(point.slice(1, 33)),
      y: bytesToBigint(point.slice(33, 65)),
    };
    const spec: cryptoFramework.ECCPubKeySpec = {
      params: this.dpopParams(),
      pk: pk,
      algName: 'ECC',
      specType: cryptoFramework.AsyKeySpecType.PUBLIC_KEY_SPEC,
    };
    return await cryptoFramework.createAsyKeyGeneratorBySpec(spec).generatePubKey();
  }

  private async dpopSignDer(priKey: cryptoFramework.PriKey, input: Uint8Array): Promise<Uint8Array> {
    const signer = cryptoFramework.createSign('ECC256|SHA256');
    await signer.init(priKey);
    const blob: cryptoFramework.DataBlob = { data: input };
    const signed = await signer.sign(blob);
    return signed.data;
  }

  public async generateDpopKey(): Promise<Uint8Array> {
    hilog.info(0x0000, 'T3Dpop', 'generateDpopKey called');
    const pair = await cryptoFramework.createAsyKeyGenerator('ECC256').generateKeyPair();
    const sk = pair.priKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.ECC_SK_BN) as bigint;
    const x = pair.pubKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.ECC_PK_X_BN) as bigint;
    const y = pair.pubKey.getAsyKeySpec(cryptoFramework.AsyKeySpecItem.ECC_PK_Y_BN) as bigint;
    const out = new Uint8Array(97);
    out.set(bigintToFixed32(sk), 0);
    out[32] = 0x04;
    out.set(bigintToFixed32(x), 33);
    out.set(bigintToFixed32(y), 65);
    return out;
  }

  public async dpopKeyMatches(privateKey: Object, publicKey: Object): Promise<boolean> {
    hilog.info(0x0000, 'T3Dpop', 'dpopKeyMatches called, private=%{public}s public=%{public}s',
      OriginalT3NativeControlsModule.dpopKind(privateKey), OriginalT3NativeControlsModule.dpopKind(publicKey));
    const priv = this.dpopBytes(privateKey);
    const pub = this.dpopBytes(publicKey);
    if (priv.length !== 32 || pub.length !== 65 || pub[0] !== 0x04) {
      return false;
    }
    try {
      // CryptoArchitectureKit cannot derive the public point, so sign a probe and verify it
      // with the supplied public key, as the Android implementation does.
      const probe = new util.TextEncoder().encodeInto('t3code dpop key check');
      const der = await this.dpopSignDer(await this.dpopPrivateKey(priv), probe);
      const verifier = cryptoFramework.createVerify('ECC256|SHA256');
      await verifier.init(await this.dpopPublicKey(pub));
      const ok = await verifier.verify({ data: probe }, { data: der });
      hilog.info(0x0000, 'T3Dpop', 'dpopKeyMatches result=%{public}s', String(ok));
      return ok;
    } catch (err) {
      hilog.warn(0x0000, 'T3Dpop', 'dpopKeyMatches failed: %{public}s', String(err));
      return false;
    }
  }

  public async signDpop(privateKey: Object, signingInput: Object): Promise<Uint8Array> {
    hilog.info(0x0000, 'T3Dpop', 'signDpop called, private=%{public}s input=%{public}s',
      OriginalT3NativeControlsModule.dpopKind(privateKey), OriginalT3NativeControlsModule.dpopKind(signingInput));
    const priv = this.dpopBytes(privateKey);
    const input = this.dpopBytes(signingInput);
    const der = await this.dpopSignDer(await this.dpopPrivateKey(priv), input);
    const raw = derSignatureToRaw(der);
    hilog.info(0x0000, 'T3Dpop', 'signDpop ok, key=%{public}d input=%{public}d signature=%{public}d bytes',
      priv.length, input.length, raw.length);
    return raw;
  }

  private static dpopKind(value: Object): string {
    if (value === null || value === undefined) return 'null';
    if (value instanceof Uint8Array) return 'Uint8Array(' + String(value.length) + ')';
    if (value instanceof ArrayBuffer) return 'ArrayBuffer(' + String(value.byteLength) + ')';
    if (Array.isArray(value)) return 'Array(' + String(value.length) + ')';
    if (typeof value === 'object') {
      const len = (value as Record<string, number>)['length'];
      return 'object(length=' + String(len) + ')';
    }
    return typeof value;
  }

  public getInterfaceOrientation(): string {
    try {
      const win = window.findWindow("mainWindow");
      if (win) {
        const props = win.getWindowProperties();
        if (props && props.windowRect) {
          return props.windowRect.width > props.windowRect.height ? "landscape" : "portrait";
        }
      }
    } catch (_) {}
    return "portrait";
  }
}

export function createOriginalT3NativeControlsModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3NativeControlsModule(ctx);
}
