import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface ShareContentInput {
  title?: string;
  message?: string;
  url?: string;
}

interface ShareResultOutput {
  action: string;
}

class OriginalShareModule extends UITurboModule {
  async share(content: ShareContentInput | null | undefined, _dialogTitle?: string): Promise<ShareResultOutput> {
    const title: string = typeof content?.title === 'string' ? content.title.trim() : '';
    const message: string = typeof content?.message === 'string' ? content.message.trim() : '';
    const url: string = typeof content?.url === 'string' ? content.url.trim() : '';
    const textParts: string[] = [];
    if (message.length > 0) { textParts.push(message); }
    if (url.length > 0 && !message.includes(url)) { textParts.push(url); }
    const combinedText: string = textParts.length > 0 ? textParts.join('\n') : title;
    if (combinedText.length === 0) {
      return { action: 'dismissedAction' };
    }
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return { action: 'dismissedAction' };
    }
    try {
      const hasOnlyUrl: boolean = url.length > 0 && message.length === 0 && /^https?:\/\//i.test(url);
      const record: systemShare.SharedRecord = hasOnlyUrl
        ? {
            utd: utd.UniformDataType.HYPERLINK,
            content: url,
            title: title.length > 0 ? title : url,
          }
        : {
            utd: utd.UniformDataType.PLAIN_TEXT,
            content: combinedText,
            title: title.length > 0 ? title : undefined,
          };
      const data: systemShare.SharedData = new systemShare.SharedData(record);
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      await controller.show(uiContext, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE,
      });
      return { action: 'sharedAction' };
    } catch (_error) {
      return { action: 'dismissedAction' };
    }
  }
}

export function createOriginalShareModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalShareModule(ctx);
}
