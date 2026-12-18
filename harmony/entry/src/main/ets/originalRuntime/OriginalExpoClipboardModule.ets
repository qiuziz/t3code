import { pasteboard } from '@kit.BasicServicesKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface ExpoClipboardConstants {
  isPasteButtonAvailable: boolean;
}

const MAX_CLIPBOARD_CHARS: number = 2 * 1024 * 1024;
const ALLOWED_URL_PATTERN: RegExp = /^(?:https?|t3code):\/\/\S+$/i;

function isAllowedClipboardUrl(value: string): boolean {
  const trimmed: string = value.trim();
  return trimmed.length > 0 && trimmed.length <= 4096 && ALLOWED_URL_PATTERN.test(trimmed);
}

class OriginalExpoClipboardModule extends UITurboModule {
  getConstants(): ExpoClipboardConstants {
    return { isPasteButtonAvailable: false };
  }

  async getStringAsync(_options?: Object): Promise<string> {
    try {
      const board: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      const hasPlain: boolean = await board.hasDataType(pasteboard.MIMETYPE_TEXT_PLAIN);
      if (!hasPlain) {
        return '';
      }
      const data: pasteboard.PasteData = await board.getData();
      const text: string = data.getPrimaryText();
      if (typeof text !== 'string') {
        return '';
      }
      return text.length > MAX_CLIPBOARD_CHARS ? text.slice(0, MAX_CLIPBOARD_CHARS) : text;
    } catch (_error) {
      // Match iOS 16+ expo-clipboard contract: return empty string when empty or denied.
      return '';
    }
  }

  async setStringAsync(text: string, _options?: Object): Promise<boolean> {
    if (typeof text !== 'string') {
      return false;
    }
    try {
      const bounded: string = text.length > MAX_CLIPBOARD_CHARS ? text.slice(0, MAX_CLIPBOARD_CHARS) : text;
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, bounded);
      await pasteboard.getSystemPasteboard().setData(data);
      return true;
    } catch (_error) {
      return false;
    }
  }

  async hasStringAsync(): Promise<boolean> {
    try {
      return await pasteboard.getSystemPasteboard().hasDataType(pasteboard.MIMETYPE_TEXT_PLAIN);
    } catch (_error) {
      return false;
    }
  }

  async getUrlAsync(): Promise<string | null> {
    const text: string = await this.getStringAsync();
    const trimmed: string = text.trim();
    return isAllowedClipboardUrl(trimmed) ? trimmed : null;
  }

  async setUrlAsync(url: string): Promise<void> {
    if (typeof url !== 'string' || !isAllowedClipboardUrl(url)) {
      throw new Error('E_CLIPBOARD_INVALID_URL');
    }
    const ok: boolean = await this.setStringAsync(url.trim());
    if (!ok) {
      throw new Error('E_CLIPBOARD_WRITE_FAILED');
    }
  }

  async hasUrlAsync(): Promise<boolean> {
    const url: string | null = await this.getUrlAsync();
    return url !== null;
  }
}

export function createOriginalExpoClipboardModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoClipboardModule(ctx);
}
