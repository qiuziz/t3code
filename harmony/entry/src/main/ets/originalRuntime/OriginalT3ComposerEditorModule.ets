import { pasteboard } from "@kit.BasicServicesKit";
import { UITurboModule, UITurboModuleContext } from "@rnoh/react-native-openharmony";

interface ComposerContextRecordLike {
  contextId?: string;
  screenshotContextId?: string;
}

interface ComposerContextPayloadLike {
  records?: Array<ComposerContextRecordLike>;
}

const MAX_CLIPBOARD_CHARS: number = 2 * 1024 * 1024;

function escapeHtmlText(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;");
}

function buildContextClipboardHtml(text: string, fragment: string): string {
  if (!fragment || fragment.length === 0) {
    return "";
  }
  try {
    const parsed: Object = JSON.parse(fragment) as Object;
    const payload = parsed as ComposerContextPayloadLike;
    if (!Array.isArray(payload.records) || payload.records.length === 0) {
      return "";
    }
    const selected: Array<ComposerContextRecordLike> = [];
    const screenshotIds: Set<string> = new Set<string>();
    for (let i = 0; i < payload.records.length; i++) {
      const record = payload.records[i];
      const id = typeof record?.contextId === "string" ? record.contextId : "";
      if (id.length > 0 && text.includes(`/${id})`)) {
        selected.push(record);
        if (typeof record.screenshotContextId === "string" && record.screenshotContextId.length > 0) {
          screenshotIds.add(record.screenshotContextId);
        }
      }
    }
    if (screenshotIds.size > 0) {
      for (let i = 0; i < payload.records.length; i++) {
        const record = payload.records[i];
        const id = typeof record?.contextId === "string" ? record.contextId : "";
        if (id.length > 0 && screenshotIds.has(id) && !text.includes(`/${id})`)) {
          selected.push(record);
        }
      }
    }
    if (selected.length === 0) {
      return "";
    }
    payload.records = selected;
    const encoded: string = JSON.stringify(payload);
    const attr: string = encodeURIComponent(encoded);
    return `<pre data-t3-context-fragment="${attr}">${escapeHtmlText(text)}</pre>`;
  } catch (_error) {
    return "";
  }
}

export interface ComposerLiveSelection {
  start: number;
  end: number;
}

export interface ComposerLiveState {
  value: string;
  selection: ComposerLiveSelection;
  eventCount: number;
  pasteEventCount: number;
}

const composerLiveStates: Map<number, ComposerLiveState> = new Map<number, ComposerLiveState>();

export function updateOriginalComposerLiveState(
  tag: number,
  value: string,
  start: number,
  end: number,
  eventCount: number,
  pasteEventCount: number,
): void {
  composerLiveStates.set(tag, {
    value: value,
    selection: { start: start, end: end },
    eventCount: eventCount,
    pasteEventCount: pasteEventCount,
  });
}

export function clearOriginalComposerLiveState(tag: number): void {
  composerLiveStates.delete(tag);
}

class OriginalT3ComposerEditorModule extends UITurboModule {
  public async readState(tag: number): Promise<ComposerLiveState> {
    const existing = composerLiveStates.get(Number(tag));
    if (existing) {
      return existing;
    }
    return {
      value: "",
      selection: { start: 0, end: 0 },
      eventCount: 0,
      pasteEventCount: 0,
    };
  }

  public async writeContextClipboard(text: string, fragment: string): Promise<void> {
    const safeText: string = typeof text === "string"
      ? (text.length > MAX_CLIPBOARD_CHARS ? text.slice(0, MAX_CLIPBOARD_CHARS) : text)
      : "";
    const safeFragment: string = typeof fragment === "string" ? fragment : "";
    const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, safeText);
    const html: string = buildContextClipboardHtml(safeText, safeFragment);
    if (html.length > 0) {
      data.addRecord(pasteboard.createRecord(pasteboard.MIMETYPE_TEXT_HTML, html));
    }
    await pasteboard.getSystemPasteboard().setData(data);
  }
}

export function createOriginalT3ComposerEditorModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3ComposerEditorModule(ctx);
}
