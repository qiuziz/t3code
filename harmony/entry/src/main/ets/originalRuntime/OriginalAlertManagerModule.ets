import { promptAction } from '@kit.ArkUI';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony/ts';

interface AlertButtonEntry {
  text: string;
  color: string;
  id: number;
}

interface AlertArgsInput {
  title?: string;
  message?: string;
  buttons?: Array<Record<string, Object>>;
  cancelButtonKey?: string;
  destructiveButtonKey?: string;
}

class OriginalAlertManagerModule extends UITurboModule {
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  alertWithArgs(args: Object, callback?: (id: number, value: string) => void): void {
    const input = (args ?? {}) as AlertArgsInput;
    const title: string = typeof input.title === 'string' ? input.title : '';
    const message: string = typeof input.message === 'string' ? input.message : '';
    const cancelKey: string = typeof input.cancelButtonKey === 'string' ? input.cancelButtonKey : '';
    const destructiveKey: string = typeof input.destructiveButtonKey === 'string' ? input.destructiveButtonKey : '';
    const parsedButtons: AlertButtonEntry[] = [];

    if (Array.isArray(input.buttons)) {
      for (let i = 0; i < input.buttons.length; i++) {
        const rawBtn = input.buttons[i];
        if (!rawBtn || typeof rawBtn !== 'object') continue;
        const keys = Object.keys(rawBtn);
        if (keys.length === 0) continue;
        const k = keys[0];
        const textVal = rawBtn[k];
        const label = typeof textVal === 'string' && textVal.length > 0 ? textVal : 'OK';
        const btnId = Number.isFinite(Number(k)) ? Number(k) : i;
        let color = '#007AFF';
        if (destructiveKey.length > 0 && k === destructiveKey) {
          color = '#FF3B30';
        } else if (cancelKey.length > 0 && k === cancelKey) {
          color = '#8E8E93';
        }
        parsedButtons.push({ text: label, color: color, id: btnId });
      }
    }

    if (parsedButtons.length === 0) {
      parsedButtons.push({ text: 'OK', color: '#007AFF', id: 0 });
    }

    const dialogButtons: Array<promptAction.Button> = parsedButtons.slice(0, 3).map((b: AlertButtonEntry): promptAction.Button => ({
      text: b.text,
      color: b.color,
    }));

    try {
      promptAction.showDialog({
        title: title.length > 0 ? title : undefined,
        message: message.length > 0 ? message : undefined,
        buttons: dialogButtons,
      }).then((result: promptAction.ShowDialogSuccessResponse): void => {
        const idx = result.index;
        const chosen = idx >= 0 && idx < parsedButtons.length ? parsedButtons[idx] : undefined;
        if (callback && chosen !== undefined) {
          callback(chosen.id, '');
        }
      }).catch((): void => {
        // User dismissed dialog via back gesture or outside tap.
      });
    } catch (_) {
      // Fallback: avoid crashing JS when dialog host is unavailable.
    }
  }
}

export function createOriginalAlertManagerModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalAlertManagerModule(ctx);
}
