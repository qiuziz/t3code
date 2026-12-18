import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface SharingOptions {
  mimeType?: string;
  UTI?: string;
  dialogTitle?: string;
}

class OriginalExpoSharingModule extends UITurboModule {
  async isAvailableAsync(): Promise<boolean> {
    return true;
  }

  private resolveUtd(url: string, options?: SharingOptions): string {
    const mime: string = options?.mimeType?.trim() ?? '';
    if (mime.length > 0) {
      const byMime: string = utd.getUniformDataTypeByMIMEType(mime);
      if (byMime && byMime.length > 0) {
        return byMime;
      }
    }
    const dotIdx: number = url.lastIndexOf('.');
    if (dotIdx >= 0 && dotIdx < url.length - 1) {
      const ext: string = url.slice(dotIdx).toLowerCase();
      const byExt: string = utd.getUniformDataTypeByFilenameExtension(ext);
      if (byExt && byExt.length > 0) {
        return byExt;
      }
    }
    return utd.UniformDataType.FILE;
  }

  async shareAsync(url: string, options?: SharingOptions): Promise<void> {
    const raw: string = typeof url === 'string' ? url.trim() : '';
    if (raw.length === 0) {
      throw new Error('E_SHARING_EMPTY_URL');
    }
    const isHttp: boolean = raw.startsWith('http://') || raw.startsWith('https://');
    let record: systemShare.SharedRecord;
    if (isHttp) {
      record = {
        utd: utd.UniformDataType.HYPERLINK,
        content: raw,
        title: options?.dialogTitle ?? '',
      };
    } else {
      const localPath: string = raw.startsWith('file://') ? raw.slice('file://'.length) : raw;
      const uri: string = raw.startsWith('file://docs') || raw.startsWith('file://media')
        ? raw
        : fileUri.getUriFromPath(localPath);
      record = {
        utd: this.resolveUtd(localPath, options),
        uri,
        title: options?.dialogTitle ?? '',
      };
    }
    const data: systemShare.SharedData = new systemShare.SharedData(record);
    const controller: systemShare.ShareController = new systemShare.ShareController(data);
    const uiContext: common.UIAbilityContext = this.ctx.uiAbilityContext;
    await controller.show(uiContext, {
      previewMode: systemShare.SharePreviewMode.DEFAULT,
      selectionMode: systemShare.SelectionMode.SINGLE,
    });
  }

  getSharedPayloads(): Array<Record<string, Object>> {
    return [];
  }

  async getResolvedSharedPayloadsAsync(): Promise<Array<Record<string, Object>>> {
    return [];
  }

  clearSharedPayloads(): void {
    // No-op when no inbound share extension payloads are queued.
  }
}

export function createOriginalExpoSharingModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoSharingModule(ctx);
}
