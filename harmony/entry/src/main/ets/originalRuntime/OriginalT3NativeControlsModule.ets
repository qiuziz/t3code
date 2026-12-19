import { common } from "@kit.AbilityKit";
import { fileIo as fs, fileUri, picker } from "@kit.CoreFileKit";
import { systemShare } from "@kit.ShareKit";
import { uniformTypeDescriptor as utd } from "@kit.ArkData";
import { UITurboModule, UITurboModuleContext } from "@rnoh/react-native-openharmony";

function stripFileScheme(uri: string): string {
  if (!uri) return "";
  if (uri.startsWith("file://")) {
    return uri.slice("file://".length);
  }
  return uri;
}

function inferExtension(path: string, mimeType: string): string {
  const dot = path.lastIndexOf(".");
  if (dot >= 0 && dot < path.length - 1) {
    const ext = path.slice(dot + 1).toLowerCase();
    if (ext.length <= 6 && /^[a-z0-9]+$/.test(ext)) return ext;
  }
  const m = mimeType.toLowerCase();
  if (m.includes("png")) return "png";
  if (m.includes("jpeg") || m.includes("jpg")) return "jpg";
  if (m.includes("webp")) return "webp";
  if (m.includes("gif")) return "gif";
  if (m.includes("pdf")) return "pdf";
  return "bin";
}

function resolveUtdType(ext: string): string {
  try {
    const id = utd.getUniformDataTypeByFilenameExtension(`.${ext}`);
    if (id && id.length > 0) return id;
  } catch (_) {}
  return utd.UniformDataType.FILE;
}

class OriginalT3NativeControlsModule extends UITurboModule {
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

  public async shareFileFromSource(uri: string, title: string, _sourceIdentifier: string): Promise<void> {
    const localPath = stripFileScheme(uri);
    if (!localPath) return;
    const ext = inferExtension(localPath, "");
    const safeName = (title && title.trim().length > 0) ? title.trim() : `t3code-export.${ext}`;
    try {
      const context = this.ctx.uiAbilityContext as common.UIAbilityContext;
      const shareUri = uri.startsWith("file://") ? uri : fileUri.getUriFromPath(localPath);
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
}

export function createOriginalT3NativeControlsModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3NativeControlsModule(ctx);
}
