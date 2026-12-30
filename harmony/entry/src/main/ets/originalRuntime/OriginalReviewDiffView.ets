import { Descriptor, RNComponentContext, RNViewBase, Tag } from "@rnoh/react-native-openharmony";

function readOriginalRawProps(ctx: RNComponentContext, tag: Tag): Record<string, Object> {
  const desc = ctx.descriptorRegistry.getDescriptor<Descriptor>(tag);
  return (desc?.rawProps ?? {}) as Record<string, Object>;
}

function readOriginalRawString(raw: Record<string, Object>, key: string, fallback: string): string {
  const val = raw[key];
  return typeof val === "string" ? val : fallback;
}

function readOriginalRawNumber(raw: Record<string, Object>, key: string, fallback: number): number {
  const val = raw[key];
  return typeof val === "number" && Number.isFinite(val) ? val : fallback;
}

function readOriginalRawBool(raw: Record<string, Object>, key: string, fallback: boolean): boolean {
  const val = raw[key];
  return typeof val === "boolean" ? val : fallback;
}

interface DiffDebugRangePayload {
  message: string;
  firstRowIndex: number;
  lastRowIndex: number;
}

interface DiffRowsDecodedPayload {
  message: string;
  contentResetKey: string;
  rows: number;
  firstKind: string;
}

interface DiffRowsDecodeFailedPayload {
  message: string;
  error: string;
}

interface DiffFileIdPayload {
  fileId: string;
}

interface DiffPressLinePayload {
  rowId: string;
  fileId: string;
  gesture: string;
  oldLineNumber: number | null;
  newLineNumber: number | null;
  change: string;
}

interface DiffNoticePayload {
  rowId: string;
  fileId: string;
}

interface DiffCommentPayload {
  commentId: string;
}

interface DiffEmptyPayload {}

function emitOriginalCustomEvent(
  ctx: RNComponentContext,
  tag: Tag,
  eventName: string,
  payload: Object,
): void {
  ctx.rnInstance.emitComponentEvent(tag, eventName, payload);
}

interface DiffToken {
  content: string;
  color: string;
  bold: boolean;
  italic: boolean;
}

interface CommentInlineSpan {
  content: string;
  bold: boolean;
  italic: boolean;
  accent: boolean;
  underline: boolean;
}

function decodeNumericHtmlEntities(input: string): string {
  return input
    .replace(/&#x([0-9a-fA-F]+);/g, (match: string, hex: string): string => {
      const code = Number.parseInt(hex, 16);
      if (!Number.isFinite(code) || code < 0 || code > 0x10FFFF) return match;
      try {
        return String.fromCodePoint(code);
      } catch {
        return match;
      }
    })
    .replace(/&#(\d+);/g, (match: string, dec: string): string => {
      const code = Number.parseInt(dec, 10);
      if (!Number.isFinite(code) || code < 0 || code > 0x10FFFF) return match;
      try {
        return String.fromCodePoint(code);
      } catch {
        return match;
      }
    });
}

function isWordChar(ch: string): boolean {
  if (!ch) return false;
  const c = ch.charCodeAt(0);
  return (c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
}

function pushPlainCommentSpan(spans: CommentInlineSpan[], text: string): void {
  if (!text) return;
  if (spans.length > 0) {
    const prev = spans[spans.length - 1];
    if (!prev.bold && !prev.italic && !prev.accent && !prev.underline) {
      prev.content += text;
      return;
    }
  }
  spans.push({ content: text, bold: false, italic: false, accent: false, underline: false });
}

function parseCommentInlineSpans(raw: string): CommentInlineSpan[] {
  if (!raw) return [];
  // Strip HTML comments (e.g. <!-- coderabbit-ai-generated:v1 -->) and HTML tags (<picture>, <img>, etc.)
  const stripped = raw
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/?(?:p|div|li|tr|h[1-6]|summary|details|blockquote)[^>]*>/gi, "\n")
    .replace(/<[^>]+>/g, "")
    .replace(/&nbsp;/gi, " ")
    .replace(/&apos;/gi, "'")
    .replace(/&quot;/gi, '"')
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">")
    .replace(/&#39;/g, "'");
  const cleaned = decodeNumericHtmlEntities(stripped)
    .replace(/&amp;/gi, "&")
    .replace(/\n{3,}/g, "\n\n")
    .trim();

  const spans: CommentInlineSpan[] = [];
  let i = 0;
  const len = cleaned.length;
  while (i < len) {
    const ch = cleaned.charAt(i);
    if (cleaned.startsWith("**", i)) {
      const close = cleaned.indexOf("**", i + 2);
      if (close > i + 2) {
        spans.push({ content: cleaned.slice(i + 2, close), bold: true, italic: false, accent: false, underline: false });
        i = close + 2;
        continue;
      }
    }
    if (ch === "`") {
      const close = cleaned.indexOf("`", i + 1);
      if (close > i + 1) {
        spans.push({ content: cleaned.slice(i + 1, close), bold: false, italic: false, accent: true, underline: false });
        i = close + 1;
        continue;
      }
    }
    if (ch === "[") {
      const closeBracket = cleaned.indexOf("]", i + 1);
      if (closeBracket > i + 1 && cleaned.charAt(closeBracket + 1) === "(") {
        const closeParen = cleaned.indexOf(")", closeBracket + 2);
        if (closeParen > closeBracket + 2) {
          const label = cleaned.slice(i + 1, closeBracket);
          const url = cleaned.slice(closeBracket + 2, closeParen).trim();
          if (url.length > 0 && label.indexOf("\n") === -1 && url.indexOf("\n") === -1) {
            spans.push({ content: label, bold: false, italic: false, accent: true, underline: true });
            i = closeParen + 1;
            continue;
          }
        }
      }
    }
    if (ch === "*" && cleaned.charAt(i + 1) !== "*" && cleaned.charAt(i + 1) !== " " && cleaned.charAt(i + 1) !== "\n") {
      const close = cleaned.indexOf("*", i + 1);
      if (close > i + 1 && cleaned.charAt(close - 1) !== " ") {
        const body = cleaned.slice(i + 1, close);
        if (body.indexOf("\n") === -1) {
          spans.push({ content: body, bold: false, italic: true, accent: false, underline: false });
          i = close + 1;
          continue;
        }
      }
    }
    if (
      ch === "_" &&
      cleaned.charAt(i + 1) !== "_" &&
      cleaned.charAt(i + 1) !== " " &&
      cleaned.charAt(i + 1) !== "\n" &&
      (i === 0 || !isWordChar(cleaned.charAt(i - 1)))
    ) {
      let searchFrom = i + 1;
      let close = -1;
      while (searchFrom < len) {
        const candidate = cleaned.indexOf("_", searchFrom);
        if (candidate === -1) break;
        const body = cleaned.slice(i + 1, candidate);
        if (body.indexOf("\n") !== -1) break;
        if (
          candidate > i + 1 &&
          cleaned.charAt(candidate - 1) !== " " &&
          (candidate + 1 >= len || !isWordChar(cleaned.charAt(candidate + 1)))
        ) {
          close = candidate;
          break;
        }
        searchFrom = candidate + 1;
      }
      if (close > i + 1) {
        spans.push({ content: cleaned.slice(i + 1, close), bold: false, italic: true, accent: false, underline: false });
        i = close + 1;
        continue;
      }
    }

    let next = len;
    const nextBold = cleaned.indexOf("**", i + 1);
    const nextCode = cleaned.indexOf("`", i + 1);
    const nextLink = cleaned.indexOf("[", i + 1);
    const nextStar = cleaned.indexOf("*", i + 1);
    const nextUnder = cleaned.indexOf("_", i + 1);
    if (nextBold !== -1 && nextBold < next) next = nextBold;
    if (nextCode !== -1 && nextCode < next) next = nextCode;
    if (nextLink !== -1 && nextLink < next) next = nextLink;
    if (nextStar !== -1 && nextStar < next) next = nextStar;
    if (nextUnder !== -1 && nextUnder < next) next = nextUnder;
    pushPlainCommentSpan(spans, cleaned.slice(i, next));
    i = next;
  }
  return spans;
}

interface DiffRow {
  kind: string;
  id: string;
  fileId: string;
  filePath: string;
  previousPath: string;
  changeType: string;
  additions: number;
  deletions: number;
  text: string;
  content: string;
  change: string;
  oldLineNumber: string;
  newLineNumber: string;
  commentText: string;
  commentRangeLabel: string;
  commentSectionTitle: string;
  tone: string;
  actionable: boolean;
}

interface DiffTheme {
  background: string;
  text: string;
  mutedText: string;
  headerBackground: string;
  border: string;
  hunkBackground: string;
  hunkText: string;
  addBackground: string;
  deleteBackground: string;
  addBar: string;
  deleteBar: string;
  addText: string;
  deleteText: string;
  warningText: string;
  warningBackground: string;
}

function defaultDiffTheme(isDark: boolean): DiffTheme {
  if (isDark) {
    return {
      background: "#0B0D10",
      text: "#E6EDF3",
      mutedText: "#8B949E",
      headerBackground: "#161B22",
      border: "#30363D",
      hunkBackground: "#1C2430",
      hunkText: "#79C0FF",
      addBackground: "#12261E",
      deleteBackground: "#2A161A",
      addBar: "#3FB950",
      deleteBar: "#F85149",
      addText: "#56D364",
      deleteText: "#FF7B72",
      warningText: "#E3B341",
      warningBackground: "#2B210B",
    };
  }
  return {
    background: "#FFFFFF",
    text: "#1F2328",
    mutedText: "#656D76",
    headerBackground: "#F6F8FA",
    border: "#D0D7DE",
    hunkBackground: "#DDF4FF",
    hunkText: "#0969DA",
    addBackground: "#DAFBE1",
    deleteBackground: "#FFEBE9",
    addBar: "#1A7F37",
    deleteBar: "#CF222E",
    addText: "#1A7F37",
    deleteText: "#CF222E",
    warningText: "#9A6700",
    warningBackground: "#FFF8C5",
  };
}

function readStrField(obj: Record<string, Object>, key: string, fallback: string): string {
  const val = obj[key];
  return typeof val === "string" && val.length > 0 ? val : fallback;
}

function readNumField(obj: Record<string, Object>, key: string, fallback: number): number {
  const val = obj[key];
  return typeof val === "number" && Number.isFinite(val) ? val : fallback;
}

function readLineNum(obj: Record<string, Object>, key: string): string {
  const val = obj[key];
  if (typeof val === "number" && Number.isFinite(val)) return `${Math.trunc(val)}`;
  return "";
}

function parseDiffTheme(jsonText: string, isDark: boolean): DiffTheme {
  const base = defaultDiffTheme(isDark);
  if (!jsonText) return base;
  try {
    const parsed = JSON.parse(jsonText) as Record<string, Object>;
    if (!parsed || typeof parsed !== "object") return base;
    return {
      background: readStrField(parsed, "background", base.background),
      text: readStrField(parsed, "text", base.text),
      mutedText: readStrField(parsed, "mutedText", base.mutedText),
      headerBackground: readStrField(parsed, "headerBackground", base.headerBackground),
      border: readStrField(parsed, "border", base.border),
      hunkBackground: readStrField(parsed, "hunkBackground", base.hunkBackground),
      hunkText: readStrField(parsed, "hunkText", base.hunkText),
      addBackground: readStrField(parsed, "addBackground", base.addBackground),
      deleteBackground: readStrField(parsed, "deleteBackground", base.deleteBackground),
      addBar: readStrField(parsed, "addBar", base.addBar),
      deleteBar: readStrField(parsed, "deleteBar", base.deleteBar),
      addText: readStrField(parsed, "addText", base.addText),
      deleteText: readStrField(parsed, "deleteText", base.deleteText),
      warningText: readStrField(parsed, "warningText", base.warningText),
      warningBackground: readStrField(parsed, "warningBackground", base.warningBackground),
    };
  } catch {
    return base;
  }
}

function parseStringSet(jsonText: string): Set<string> {
  const out = new Set<string>();
  if (!jsonText) return out;
  try {
    const arr = JSON.parse(jsonText) as Object[];
    if (Array.isArray(arr)) {
      for (let i = 0; i < arr.length; i += 1) {
        if (typeof arr[i] === "string") out.add(arr[i] as string);
      }
    }
  } catch {
    // ignore malformed json
  }
  return out;
}

function parseDiffRows(jsonText: string): DiffRow[] {
  if (!jsonText) return [];
  try {
    const arr = JSON.parse(jsonText) as Object[];
    if (!Array.isArray(arr)) return [];
    const out: DiffRow[] = [];
    for (let i = 0; i < arr.length; i += 1) {
      const item = arr[i] as Record<string, Object>;
      if (!item || typeof item !== "object") continue;
      out.push({
        kind: readStrField(item, "kind", "line"),
        id: readStrField(item, "id", `row-${i}`),
        fileId: readStrField(item, "fileId", ""),
        filePath: readStrField(item, "filePath", ""),
        previousPath: readStrField(item, "previousPath", ""),
        changeType: readStrField(item, "changeType", "modified"),
        additions: readNumField(item, "additions", 0),
        deletions: readNumField(item, "deletions", 0),
        text: readStrField(item, "text", ""),
        content: typeof item["content"] === "string" ? (item["content"] as string) : "",
        change: readStrField(item, "change", "context"),
        oldLineNumber: readLineNum(item, "oldLineNumber"),
        newLineNumber: readLineNum(item, "newLineNumber"),
        commentText: typeof item["commentText"] === "string" ? (item["commentText"] as string) : "",
        commentRangeLabel: readStrField(item, "commentRangeLabel", ""),
        commentSectionTitle: readStrField(item, "commentSectionTitle", ""),
        tone: readStrField(item, "tone", ""),
        actionable: item["actionable"] === true,
      });
    }
    return out;
  } catch {
    return [];
  }
}

function parseTokenList(rawList: Object): DiffToken[] {
  if (!Array.isArray(rawList)) return [];
  const arr = rawList as Object[];
  const out: DiffToken[] = [];
  for (let i = 0; i < arr.length; i += 1) {
    const item = arr[i] as Record<string, Object>;
    if (!item || typeof item !== "object") continue;
    const content = typeof item["content"] === "string" ? (item["content"] as string) : "";
    const color = typeof item["color"] === "string" ? (item["color"] as string) : "";
    const fs = typeof item["fontStyle"] === "number" ? (item["fontStyle"] as number) : 0;
    out.push({
      content,
      color,
      italic: (fs & 1) !== 0,
      bold: (fs & 2) !== 0,
    });
  }
  return out;
}

function changeTypeBadge(changeType: string): string {
  if (changeType === "new") return "A";
  if (changeType === "deleted") return "D";
  if (changeType === "renamed" || changeType === "rename-pure" || changeType === "rename-changed") return "R";
  return "M";
}

@Component
export struct OriginalReviewDiffView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;

  @State private rows: DiffRow[] = [];
  @State private theme: DiffTheme = defaultDiffTheme(true);
  @State private isDark: boolean = true;
  @State private contentInsetTop: number = 0;
  @State private contentInsetBottom: number = 0;
  @State private refreshEnabled: boolean = false;
  @State private refreshing: boolean = false;
  @State private collapsedFileIds: Set<string> = new Set<string>();
  @State private viewedFileIds: Set<string> = new Set<string>();
  @State private selectedRowIds: Set<string> = new Set<string>();
  @State private collapsedCommentIds: Set<string> = new Set<string>();
  @State private tokensVersion: number = 0;

  @State private scrollEnabled: boolean = true;

  private tokensByRowId: Map<string, DiffToken[]> = new Map<string, DiffToken[]>();
  private tokenRevByRowId: Map<string, number> = new Map<string, number>();
  private commentSpanCache: Map<string, CommentInlineSpan[]> = new Map<string, CommentInlineSpan[]>();
  private tokensResetKey: string = "";
  private contentResetKey: string = "";
  private initialFileId: string = "";
  private pendingScrollFileId: string = "";
  private lastVisibleFileId: string = "";
  private listScroller: Scroller = new Scroller();
  private unregisterDescriptor?: () => void;
  private unregisterCommand?: () => void;

  aboutToAppear(): void {
    this.syncFromDescriptor();
    this.unregisterDescriptor = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, () => {
      this.syncFromDescriptor();
    });
    this.unregisterCommand = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (commandName: string, args: Object[]) => {
        this.handleCommand(commandName, args);
      }
    );
  }

  aboutToDisappear(): void {
    this.unregisterDescriptor?.();
    this.unregisterCommand?.();
  }

  private syncFromDescriptor(): void {
    const raw = readOriginalRawProps(this.ctx, this.tag);
    const scheme = readOriginalRawString(raw, "appearanceScheme", "dark");
    this.isDark = scheme !== "light";
    this.theme = parseDiffTheme(readOriginalRawString(raw, "themeJson", ""), this.isDark);
    this.contentInsetTop = readOriginalRawNumber(raw, "contentInsetTop", 0);
    this.contentInsetBottom = readOriginalRawNumber(raw, "contentInsetBottom", 0);
    this.refreshEnabled = readOriginalRawBool(raw, "refreshEnabled", false);
    this.refreshing = readOriginalRawBool(raw, "refreshing", false);
    this.scrollEnabled = readOriginalRawBool(raw, "scrollEnabled", true);
    const nextInitialFileId = readOriginalRawString(raw, "initialFileId", "");
    if (nextInitialFileId !== this.initialFileId) {
      this.initialFileId = nextInitialFileId;
      if (nextInitialFileId) {
        this.pendingScrollFileId = nextInitialFileId;
      }
    }
    const nextContentResetKey = readOriginalRawString(raw, "contentResetKey", "");
    if (nextContentResetKey && nextContentResetKey !== this.contentResetKey) {
      this.applyContentResetKey(nextContentResetKey);
    }
    this.collapsedFileIds = parseStringSet(readOriginalRawString(raw, "collapsedFileIdsJson", ""));
    this.viewedFileIds = parseStringSet(readOriginalRawString(raw, "viewedFileIdsJson", ""));
    this.selectedRowIds = parseStringSet(readOriginalRawString(raw, "selectedRowIdsJson", ""));
    this.collapsedCommentIds = parseStringSet(readOriginalRawString(raw, "collapsedCommentIdsJson", ""));
    const nextResetKey = readOriginalRawString(raw, "tokensResetKey", "");
    if (nextResetKey && nextResetKey !== this.tokensResetKey) {
      this.tokensResetKey = nextResetKey;
      this.tokensByRowId.clear();
      this.tokensVersion += 1;
    }
  }

  private applyContentResetKey(nextKey: string): void {
    if (nextKey === this.contentResetKey) return;
    this.contentResetKey = nextKey;
    this.rows = [];
    this.tokensByRowId.clear();
    this.tokenRevByRowId.clear();
    this.commentSpanCache.clear();
    this.tokensVersion += 1;
    this.lastVisibleFileId = "";
    this.pendingScrollFileId = this.initialFileId;
    try {
      this.listScroller.scrollToIndex(0, false);
    } catch {
      // ignore scroll error before mount
    }
  }

  private scrollToFileInternal(fileId: string, animated: boolean): boolean {
    if (!fileId) return false;
    const list = this.visibleRows();
    for (let i = 0; i < list.length; i += 1) {
      if (list[i].fileId === fileId) {
        try {
          this.listScroller.scrollToIndex(i, animated);
        } catch {
          // ignore scroll error
        }
        return true;
      }
    }
    return false;
  }

  private handleCommand(commandName: string, args: Object[]): void {
    if (commandName === "setRowsJson") {
      const jsonText = args.length > 0 && typeof args[0] === "string" ? (args[0] as string) : "";
      const nextResetKey = args.length > 1 && typeof args[1] === "string" ? (args[1] as string) : "";
      if (nextResetKey && nextResetKey !== this.contentResetKey) {
        this.applyContentResetKey(nextResetKey);
      }
      if (jsonText) {
        try {
          const parsedCheck = JSON.parse(jsonText) as Object;
          if (!Array.isArray(parsedCheck)) {
            throw new Error("rowsJson is not an array");
          }
        } catch (err) {
          this.rows = [];
          const failPayload: DiffRowsDecodeFailedPayload = {
            message: "rows-decode-failed",
            error: err instanceof Error ? err.message : String(err),
          };
          emitOriginalCustomEvent(this.ctx, this.tag, "topDebug", failPayload);
          return;
        }
      }
      const nextRows = parseDiffRows(jsonText);
      this.rows = nextRows;
      this.lastVisibleFileId = "";
      const decodedPayload: DiffRowsDecodedPayload = {
        message: "rows-decoded",
        contentResetKey: this.contentResetKey,
        rows: nextRows.length,
        firstKind: nextRows.length > 0 ? nextRows[0].kind : "none",
      };
      emitOriginalCustomEvent(this.ctx, this.tag, "topDebug", decodedPayload);
      const lastIdx = nextRows.length > 0 ? Math.min(nextRows.length - 1, 40) : 0;
      const p: DiffDebugRangePayload = {
        message: nextRows.length > 0 ? "visible-range" : "draw-metrics",
        firstRowIndex: 0,
        lastRowIndex: lastIdx,
      };
      emitOriginalCustomEvent(this.ctx, this.tag, "topDebug", p);
      if (this.pendingScrollFileId && nextRows.length > 0) {
        const targetFile = this.pendingScrollFileId;
        this.pendingScrollFileId = "";
        this.scrollToFileInternal(targetFile, false);
      }
      return;
    }
    if (commandName === "setTokensJson" || commandName === "setTokensPatchJson") {
      const jsonText = args.length > 0 && typeof args[0] === "string" ? (args[0] as string) : "";
      this.applyTokensPatch(jsonText, commandName === "setTokensJson");
      return;
    }
    if (commandName === "scrollToFile") {
      const fileId = args.length > 0 && typeof args[0] === "string" ? (args[0] as string) : "";
      const animated = args.length > 1 && typeof args[1] === "boolean" ? (args[1] as boolean) : true;
      if (!fileId) return;
      if (!this.scrollToFileInternal(fileId, animated)) {
        this.pendingScrollFileId = fileId;
      }
      return;
    }
    if (commandName === "scrollToTop") {
      const animated = args.length > 0 && typeof args[0] === "boolean" ? (args[0] as boolean) : true;
      try {
        this.listScroller.scrollToIndex(0, animated);
      } catch {
        // ignore scroll error
      }
    }
  }

  private applyTokensPatch(jsonText: string, replaceAll: boolean): void {
    if (!jsonText) return;
    try {
      const parsed = JSON.parse(jsonText) as Record<string, Object>;
      if (!parsed || typeof parsed !== "object") return;
      const patchResetKey = typeof parsed["resetKey"] === "string" ? (parsed["resetKey"] as string) : "";
      if (replaceAll || (patchResetKey && patchResetKey !== this.tokensResetKey)) {
        this.tokensResetKey = patchResetKey;
        this.tokensByRowId.clear();
      }
      const mapObj = (parsed["tokensByRowId"] ?? parsed) as Record<string, Object>;
      if (mapObj && typeof mapObj === "object") {
        const keys = Object.keys(mapObj);
        let changed = false;
        for (let i = 0; i < keys.length; i += 1) {
          const rowId = keys[i];
          if (rowId === "resetKey" || rowId === "chunkIndex") continue;
          const list = parseTokenList(mapObj[rowId]);
          if (list.length > 0) {
            this.tokensByRowId.set(rowId, list);
            this.tokenRevByRowId.set(rowId, (this.tokenRevByRowId.get(rowId) ?? 0) + 1);
            changed = true;
          }
        }
        if (changed) {
          this.tokensVersion += 1;
        }
      }
    } catch {
      // ignore malformed token patch
    }
  }

  private visibleRows(): DiffRow[] {
    if (this.collapsedFileIds.size === 0) return this.rows;
    const out: DiffRow[] = [];
    for (let i = 0; i < this.rows.length; i += 1) {
      const r = this.rows[i];
      if (r.kind !== "file" && r.fileId && this.collapsedFileIds.has(r.fileId)) {
        continue;
      }
      out.push(r);
    }
    return out;
  }

  private rowBg(row: DiffRow): string {
    if (this.selectedRowIds.has(row.id)) {
      return this.isDark ? "#1F304D" : "#DDF4FF";
    }
    if (row.change === "add") return this.theme.addBackground;
    if (row.change === "delete") return this.theme.deleteBackground;
    return this.theme.background;
  }

  private rowBarColor(row: DiffRow): string {
    if (row.change === "add") return this.theme.addBar;
    if (row.change === "delete") return this.theme.deleteBar;
    return Color.Transparent.toString();
  }

  @Builder
  private buildFileRow(row: DiffRow) {
    Row({ space: 8 }) {
      Text(this.collapsedFileIds.has(row.fileId) ? "▸" : "▾")
        .fontSize(12)
        .fontColor(this.theme.mutedText)
      Text(changeTypeBadge(row.changeType))
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(row.changeType === "new" ? this.theme.addText : row.changeType === "deleted" ? this.theme.deleteText : this.theme.hunkText)
        .padding({ left: 5, right: 5, top: 2, bottom: 2 })
        .borderRadius(4)
        .backgroundColor(this.isDark ? "#21262D" : "#EAECEF")
      Column({ space: 2 }) {
        Text(row.filePath || row.text)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (row.previousPath && row.previousPath !== row.filePath) {
          Text(`← ${row.previousPath}`)
            .fontSize(11)
            .fontColor(this.theme.mutedText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Row({ space: 6 }) {
        if (row.additions > 0) {
          Text(`+${row.additions}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.addText)
        }
        if (row.deletions > 0) {
          Text(`-${row.deletions}`)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.deleteText)
        }
        if (this.viewedFileIds.has(row.fileId)) {
          Text("✓")
            .fontSize(12)
            .fontColor(this.theme.addText)
        }
      }
    }
    .width("100%")
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.theme.headerBackground)
    .border({ width: { top: 0.5, bottom: 0.5 }, color: this.theme.border })
    .onClick(() => {
      const p: DiffFileIdPayload = { fileId: row.fileId };
      emitOriginalCustomEvent(this.ctx, this.tag, "topToggleFile", p);
    })
  }

  @Builder
  private buildHunkRow(row: DiffRow) {
    Row() {
      Text(row.text || row.content)
        .fontSize(11)
        .fontFamily("monospace")
        .fontColor(this.theme.hunkText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width("100%")
    .padding({ left: 12, right: 12, top: 5, bottom: 5 })
    .backgroundColor(this.theme.hunkBackground)
  }

  private hasRowTokens(rowId: string, _version: number): boolean {
    const list = this.tokensByRowId.get(rowId);
    return list !== undefined && list.length > 0;
  }

  private getRowTokens(rowId: string, _version: number): DiffToken[] {
    return this.tokensByRowId.get(rowId) ?? [];
  }

  private getRowTokenRev(rowId: string): number {
    return this.tokenRevByRowId.get(rowId) ?? 0;
  }

  @Builder
  private buildCodeLineRow(row: DiffRow) {
    Row({ space: 0 }) {
      Text(row.oldLineNumber)
        .width(34)
        .fontSize(10)
        .fontFamily("monospace")
        .fontColor(this.theme.mutedText)
        .textAlign(TextAlign.End)
        .padding({ right: 4 })
      Text(row.newLineNumber)
        .width(34)
        .fontSize(10)
        .fontFamily("monospace")
        .fontColor(this.theme.mutedText)
        .textAlign(TextAlign.End)
        .padding({ right: 6 })
      Text(row.change === "add" ? "+" : row.change === "delete" ? "-" : " ")
        .width(12)
        .fontSize(11)
        .fontFamily("monospace")
        .fontColor(row.change === "add" ? this.theme.addText : row.change === "delete" ? this.theme.deleteText : this.theme.mutedText)
      Scroll() {
        if (this.hasRowTokens(row.id, this.tokensVersion)) {
          Text() {
            ForEach(this.getRowTokens(row.id, this.tokensVersion), (tok: DiffToken, idx: number) => {
              Span(tok.content)
                .fontColor(tok.color || this.theme.text)
                .fontWeight(tok.bold ? FontWeight.Bold : FontWeight.Normal)
                .fontStyle(tok.italic ? FontStyle.Italic : FontStyle.Normal)
            }, (_tok: DiffToken, idx: number) => `${row.id}-r${this.getRowTokenRev(row.id)}-${idx}`)
          }
          .fontSize(12)
          .fontFamily("monospace")
          .maxLines(1)
          .padding({ right: 12, top: 2, bottom: 2 })
        } else {
          Text(row.content || " ")
            .fontSize(12)
            .fontFamily("monospace")
            .fontColor(this.theme.text)
            .maxLines(1)
            .padding({ right: 12, top: 2, bottom: 2 })
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .layoutWeight(1)
    }
    .width("100%")
    .constraintSize({ minHeight: 22 })
    .alignItems(VerticalAlign.Top)
    .border({ width: { left: 3 }, color: { left: this.rowBarColor(row) } })
    .backgroundColor(this.rowBg(row))
    .onClick(() => {
      const p: DiffPressLinePayload = {
        rowId: row.id,
        fileId: row.fileId,
        gesture: "tap",
        oldLineNumber: row.oldLineNumber ? Number(row.oldLineNumber) : null,
        newLineNumber: row.newLineNumber ? Number(row.newLineNumber) : null,
        change: row.change,
      };
      emitOriginalCustomEvent(this.ctx, this.tag, "topPressLine", p);
    })
  }

  @Builder
  private buildNoticeRow(row: DiffRow) {
    Row() {
      Text(row.text || row.content)
        .fontSize(12)
        .fontColor(row.tone === "warning" ? this.theme.warningText : this.theme.mutedText)
        .layoutWeight(1)
    }
    .width("100%")
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(row.tone === "warning" ? this.theme.warningBackground : this.theme.headerBackground)
    .onClick(() => {
      if (row.actionable) {
        const p: DiffNoticePayload = { rowId: row.id, fileId: row.fileId };
        emitOriginalCustomEvent(this.ctx, this.tag, "topPressNotice", p);
      }
    })
  }

  private getCommentInlineSpans(raw: string): CommentInlineSpan[] {
    if (!raw) return [];
    const cached = this.commentSpanCache.get(raw);
    if (cached !== undefined) return cached;
    if (this.commentSpanCache.size >= 256) {
      this.commentSpanCache.clear();
    }
    const parsed = parseCommentInlineSpans(raw);
    this.commentSpanCache.set(raw, parsed);
    return parsed;
  }

  @Builder
  private buildCommentRow(row: DiffRow) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(this.collapsedCommentIds.has(row.id) ? "▸" : "▾")
          .fontSize(11)
          .fontColor(this.theme.mutedText)
        if (row.commentSectionTitle) {
          Text(row.commentSectionTitle)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.hunkText)
        }
        if (row.commentRangeLabel) {
          Text(row.commentRangeLabel)
            .fontSize(11)
            .fontColor(this.theme.mutedText)
        }
      }
      if (!this.collapsedCommentIds.has(row.id) && row.commentText) {
        Text() {
          ForEach(this.getCommentInlineSpans(row.commentText), (sp: CommentInlineSpan, idx: number) => {
            Span(sp.content)
              .fontColor(sp.accent ? this.theme.hunkText : this.theme.text)
              .fontWeight(sp.bold ? FontWeight.Bold : FontWeight.Normal)
              .fontStyle(sp.italic ? FontStyle.Italic : FontStyle.Normal)
              .decoration({
                type: sp.underline ? TextDecorationType.Underline : TextDecorationType.None,
                color: this.theme.hunkText,
              })
          }, (_sp: CommentInlineSpan, idx: number) => `${row.id}-cm-${idx}`)
        }
        .fontSize(12)
        .width("100%")
      }
    }
    .width("100%")
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(this.theme.headerBackground)
    .border({ width: { top: 0.5, bottom: 0.5 }, color: this.theme.border })
    .onClick(() => {
      const p: DiffCommentPayload = { commentId: row.id };
      emitOriginalCustomEvent(this.ctx, this.tag, "topToggleComment", p);
    })
  }

  @Builder
  private buildDiffList() {
    List({ scroller: this.listScroller }) {
      ForEach(this.visibleRows(), (row: DiffRow) => {
        ListItem() {
          if (row.kind === "file") {
            this.buildFileRow(row)
          } else if (row.kind === "hunk") {
            this.buildHunkRow(row)
          } else if (row.kind === "notice") {
            this.buildNoticeRow(row)
          } else if (row.kind === "comment") {
            this.buildCommentRow(row)
          } else {
            this.buildCodeLineRow(row)
          }
        }
      }, (row: DiffRow) => row.id)
    }
    .width("100%")
    .height("100%")
    .enableScrollInteraction(this.scrollEnabled)
    .backgroundColor(this.theme.background)
    .padding({ top: this.contentInsetTop, bottom: this.contentInsetBottom })
    .onScrollIndex((first: number, last: number) => {
      const list = this.visibleRows();
      if (first >= 0 && first < list.length) {
        const fid = list[first].fileId;
        if (fid && fid !== this.lastVisibleFileId) {
          this.lastVisibleFileId = fid;
          const vf: DiffFileIdPayload = { fileId: fid };
          emitOriginalCustomEvent(this.ctx, this.tag, "topVisibleFileChange", vf);
        }
      }
      const vr: DiffDebugRangePayload = { message: "visible-range", firstRowIndex: first, lastRowIndex: last };
      emitOriginalCustomEvent(this.ctx, this.tag, "topDebug", vr);
    })
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      if (this.refreshEnabled) {
        Refresh({ refreshing: this.refreshing && this.rows.length > 0 }) {
          this.buildDiffList()
        }
        .width("100%")
        .height("100%")
        .onRefreshing(() => {
          const emp: DiffEmptyPayload = {};
          emitOriginalCustomEvent(this.ctx, this.tag, "topPullToRefresh", emp);
        })
      } else {
        this.buildDiffList()
      }
    }
  }
}
