import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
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

interface PendingPreviewSession {
  names: string[];
  selectedIndex: number;
  opened: boolean;
}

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

function resolveUtdType(ext: string): string {
  try {
    const id = utd.getUniformDataTypeByFilenameExtension(`.${ext}`);
    if (id && id.length > 0) return id;
  } catch (_) {}
  return utd.UniformDataType.FILE;
}

class OriginalT3NativeControlsModule extends UITurboModule {
  public is24HourFormat(): boolean {
    try {
      return i18n.System.is24HourClock();
    } catch (_error) {
      return true;
    }
  }

  private readonly activePreviews: Set<string> = new Set();
  private readonly pendingSessions: Map<string, PendingPreviewSession> = new Map();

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

  private async openPreviewInternal(
    uri: string,
    title: string,
    identifier: string,
    fallbackMime: string
  ): Promise<void> {
    if (!uri) {
      return;
    }
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!context) {
      return;
    }
    const ext = inferExtension(uri, fallbackMime);
    const mimeType = inferMimeType(ext, fallbackMime);
    const displayTitle = (title && title.trim().length > 0) ? title.trim() : `Preview.${ext}`;
    const targetUri = this.toSandboxUri(uri);
    const key = identifier || targetUri;
    this.activePreviews.add(key);

    try {
      if (!isRemoteHttpUri(targetUri)) {
        try {
          const canOpen: boolean = await filePreview.canPreview(context, targetUri);
          if (canOpen) {
            const info: filePreview.PreviewInfo = {
              title: displayTitle,
              uri: targetUri,
              mimeType: mimeType,
            };
            await filePreview.openPreview(context, info);
            return;
          }
        } catch (_previewErr) {
          // Fall through to system viewData ability
        }
      }

      const want: Want = {
        action: "ohos.want.action.viewData",
        uri: targetUri,
        type: mimeType,
        flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
      };
      try {
        await context.startAbility(want);
        return;
      } catch (_viewErr) {
        if (!isRemoteHttpUri(uri)) {
          await this.shareFileFromSource(uri, displayTitle, "");
        }
      }
    } finally {
      this.activePreviews.delete(key);
    }
  }

  public isFilePreviewFinished(identifier: string): boolean {
    if (!identifier) {
      return true;
    }
    return !this.activePreviews.has(identifier) && !this.pendingSessions.has(identifier);
  }

  public async presentVideo(
    uri: string,
    title: string,
    _sourceIdentifier: string,
    identifier: string
  ): Promise<void> {
    await this.openPreviewInternal(uri, title, identifier, "video/mp4");
  }

  public async presentFile(
    uri: string,
    name: string,
    _sourceIdentifier: string,
    identifier: string,
    _webLink?: boolean
  ): Promise<void> {
    await this.openPreviewInternal(uri, name, identifier, "application/octet-stream");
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
    if (typeof chosenUri === "string" && chosenUri.length > 0) {
      await this.openPreviewInternal(chosenUri, chosenName, identifier, "image/png");
      return;
    }
    // URI has not finished downloading yet; hold session until updateFile delivers it.
    if (identifier) {
      this.pendingSessions.set(identifier, {
        names: safeNames,
        selectedIndex: idx,
        opened: false,
      });
    }
  }

  public async updateFile(identifier: string, index: number, uri: string | null): Promise<void> {
    if (!identifier || typeof uri !== "string" || uri.length === 0) {
      return;
    }
    const session = this.pendingSessions.get(identifier);
    if (!session || session.opened) {
      return;
    }
    if (index === session.selectedIndex || session.selectedIndex < 0) {
      session.opened = true;
      this.pendingSessions.delete(identifier);
      const name = session.names[index] ?? "Preview";
      await this.openPreviewInternal(uri, name, identifier, "image/png");
    }
  }

  public async dismissFile(identifier: string): Promise<void> {
    if (identifier) {
      this.activePreviews.delete(identifier);
      this.pendingSessions.delete(identifier);
    }
    const context = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!context) {
      return;
    }
    try {
      await filePreview.closePreview(context);
    } catch (_) {}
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
