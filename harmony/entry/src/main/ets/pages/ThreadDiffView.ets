import { hilog } from '@kit.PerformanceAnalysisKit';
import { curves } from '@kit.ArkUI';
import { formatErrorMessage } from '../model/ViewModels';
import {
  DiffStore,
  ParsedDiffFile,
  ParsedDiffLine,
  parseTurnDiffSections,
  parseUnifiedDiff,
  ReviewDiffPreviewFile,
  ReviewDiffPreviewSource,
  ReviewDiffPreviewView,
  TurnDiff,
  TurnDiffRender,
} from '../state/DiffStore';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';

/**
 * Mirrors apps/mobile ReviewSheet: a light sheet whose header names the source,
 * a three-way section switch, and a virtualized monospace patch.
 */
const HEADER_HEIGHT: number = 52;
const FILE_ROW_HEIGHT: number = 30;
const DIFF_ROW_HEIGHT: number = 20;
const LINE_NUMBER_WIDTH: number = 34;

function diffAddBg(): string {
  return IosTheme.isDark ? '#052E1C' : '#ECFDF5';
}
function diffAddFg(): string {
  return IosTheme.isDark ? '#34D399' : '#047857';
}
function diffDelBg(): string {
  return IosTheme.isDark ? '#3F0A0A' : '#FEF2F2';
}
function diffDelFg(): string {
  return IosTheme.isDark ? '#FF6467' : '#C10007';
}
const DIFF_HUNK_BG: string = '#EFF6FF';
const DIFF_HUNK_FG: string = '#1B4ED8';
function segmentTrackBg(): string {
  return IosTheme.isDark ? '#1A1B1B' : '#EFEFF1';
}

/** Review sections the sheet can show; `thread` needs at least one completed turn. */
export type ReviewMode = 'working-tree' | 'branch' | 'thread';

interface DiffListRow {
  /** Includes the reload revision so a refreshed patch never reuses a row identity. */
  key: string;
  kind: string;
  badge: string;
  title: string;
  meta: string;
  oldLine: string;
  newLine: string;
  filePath: string;
}

class DiffRowDataSource implements IDataSource {
  private items: DiffListRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): DiffListRow {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  replaceData(next: DiffListRow[]): void {
    this.items = next;
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}

function normalizeMode(value: string): ReviewMode {
  if (value === 'branch') {
    return 'branch';
  }
  if (value === 'thread') {
    return 'thread';
  }
  return 'working-tree';
}

function lineNumberText(value: number): string {
  return value > 0 ? `${value}` : '';
}

function formatCount(value: number): string {
  if (value >= 10000) {
    return `${Math.round(value / 1000)}k`;
  }
  return `${value}`;
}

/** Files with a deferred patch still list their stats, so the summary is not empty. */
function filesFromStats(source: ReviewDiffPreviewSource): ParsedDiffFile[] {
  const files: ParsedDiffFile[] = [];
  for (let i: number = 0; i < source.files.length; i++) {
    const stat: ReviewDiffPreviewFile = source.files[i];
    files.push({
      path: stat.path,
      oldPath: stat.previousPath.length > 0 ? stat.previousPath : stat.path,
      changeType: stat.changeType,
      additions: stat.additions,
      deletions: stat.deletions,
      lines: [],
    });
  }
  return files;
}

function buildDiffRows(files: ParsedDiffFile[], filterPath: string, revision: number): DiffListRow[] {
  const rows: DiffListRow[] = [];
  for (let i: number = 0; i < files.length; i++) {
    const file: ParsedDiffFile = files[i];
    if (filterPath.length > 0 && file.path !== filterPath) {
      continue;
    }
    const origin: string = file.sectionKey === undefined ? '' : file.sectionKey;
    rows.push({
      key: `${revision}|${origin}|${file.path}|file`,
      kind: 'file',
      badge: file.changeType,
      title: file.path,
      meta: `+${formatCount(file.additions)} -${formatCount(file.deletions)}`,
      oldLine: '',
      newLine: '',
      filePath: file.path,
    });
    const lines: ParsedDiffLine[] = file.lines;
    for (let j: number = 0; j < lines.length; j++) {
      const line: ParsedDiffLine = lines[j];
      rows.push({
        key: `${revision}|${line.id}`,
        kind: line.kind,
        badge: '',
        title: line.text,
        meta: '',
        oldLine: lineNumberText(line.oldLine),
        newLine: lineNumberText(line.newLine),
        filePath: file.path,
      });
    }
  }
  return rows;
}

/** Sticky-looking row background per unified-diff line kind. */
function rowBackground(kind: string): string {
  switch (kind) {
    case 'add':
      return diffAddBg();
    case 'del':
      return diffDelBg();
    case 'hunk':
      return DIFF_HUNK_BG;
    case 'file':
      return IosTheme.SUBTLE_BG;
    default:
      return IosTheme.CARD_BG;
  }
}

function rowForeground(kind: string): string {
  switch (kind) {
    case 'add':
      return diffAddFg();
    case 'del':
      return diffDelFg();
    case 'hunk':
      return DIFF_HUNK_FG;
    case 'file':
      return IosTheme.FOREGROUND;
    default:
      return IosTheme.FOREGROUND;
  }
}

function rowMarker(kind: string): string {
  switch (kind) {
    case 'add':
      return '+';
    case 'del':
      return '-';
    case 'hunk':
      return '';
    default:
      return '';
  }
}

const DIFF_LOAD_TIMEOUT_MS: number = 20000;
const DIFF_LOG_DOMAIN: number = 0x7A42;
const DIFF_LOG_TAG: string = 'T3DiffDeadline';
/** Watchdog tick; keeps UI honest even when reload() re-enters under @Watch storms. */
const DIFF_LOAD_WATCHDOG_MS: number = 1000;
const DIFF_TIMEOUT_WORKING: string =
  'Timed out loading diff. If the host is reconnecting, wait and tap Retry.';
const DIFF_TIMEOUT_THREAD: string =
  'Timed out loading thread diff. Check the connection and tap Retry.';

/**
 * Promise race kept as a secondary cancel signal for the await path.
 * QA 0.1.17: Branch Loading ≥47s with no Retry — each reload() cleared/re-armed the
 * single-shot 20s timer (@Watch / segment), so wall-clock never elapsed. R40 keeps
 * loadStartedAt across churn and uses a setInterval watchdog (see armLoadWatchdog).
 */
function withTimeoutObject(promise: Promise<object>, ms: number, message: string): Promise<object> {
  return new Promise<object>((resolve: (value: object) => void, reject: (reason: Object) => void) => {
    let settled: boolean = false;
    const timerId: number = setTimeout((): void => {
      if (settled) {
        return;
      }
      settled = true;
      reject(new Error(message));
    }, ms);
    promise.then((value: object): void => {
      if (settled) {
        return;
      }
      settled = true;
      clearTimeout(timerId);
      resolve(value);
    }).catch((caught: Object): void => {
      if (settled) {
        return;
      }
      settled = true;
      clearTimeout(timerId);
      reject(caught);
    });
  });
}

/**
 * The thread's review sheet. The controller supplies the workspace `cwd`, the
 * `threadId` for turn diffs, and a live `DiffStore`; `contextKey` forces a reload
 * when the connection identity changes under an unchanged thread.
 */
@Component
export struct ThreadDiffView {
  @Prop @Watch('onContextChanged') cwd: string = '';
  @Prop @Watch('onContextChanged') threadId: string = '';
  @Prop @Watch('onContextChanged') contextKey: string = '';
  @Prop @Watch('onContextChanged') branchName: string = '';
  @Prop @Watch('onContextChanged') turnCount: number = 0;
  @Prop initialMode: string = 'working-tree';

  /** Not @Prop: a class instance passed at construction; the props drive reloads. */
  diffStore: DiffStore | null = null;

  onBack: () => void = (): void => {};
  onSendReviewComments: (prompt: string) => void = (_prompt: string): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State reviewCommentsCount: number = 0;
  @State reviewCommentPayloads: string[] = [];
  @State commentSheetVisible: boolean = false;
  @State commentTargetFile: string = '';
  @State commentTargetLine: string = '';
  @State commentTargetCode: string = '';
  @State commentInputText: string = '';

  @State mode: ReviewMode = 'working-tree';
  @State ignoreWhitespace: boolean = false;
  @State headRef: string = '';
  @State baseRef: string = '';
  @State selectedFile: string = '';
  private readonly diffScroller: Scroller = new Scroller();
  @State loading: boolean = false;
  @State errorText: string = '';
  @State truncated: boolean = false;
  @State incomplete: boolean = false;
  @State fileCount: number = 0;
  @State additions: number = 0;
  @State deletions: number = 0;
  @State rowCount: number = 0;

  private readonly rowsDataSource: DiffRowDataSource = new DiffRowDataSource();
  private parsedFiles: ParsedDiffFile[] = [];
  private revision: number = 0;
  private generation: number = 0;
  /** Wall-clock origin for the visible Loading spell; -1 when idle. */
  private loadStartedAtMs: number = -1;
  /** Message bound when the current Loading spell began. */
  private loadTimeoutMessage: string = DIFF_TIMEOUT_WORKING;
  /** setInterval watchdog id; -1 when idle. Survives reload() churn. */
  private loadWatchdogTimer: number = -1;
  /**
   * UI backstop: the Loading StateBlock runs a 20s linear property animation and its onFinish
   * flips the view to Timed out + Retry. This path does not depend on setTimeout/setInterval,
   * so it still fires if the JS timer queue is starved or a timer callback fails to repaint.
   */
  @State loadingDeadlinePulse: number = 0;
  /** True once the visible Loading spell passed 20s (watchdog or animation backstop). */
  @State loadTimedOut: boolean = false;
  /** Bumped for every new Loading spell; keys the Loading block so its 20s animation restarts. */
  @State loadSpell: number = 0;
  /** Spell whose render-side deadline animation was already started (onAppear may repeat). */
  private animatedSpell: number = -1;
  /**
   * True from a user-started load (open / segment / Retry) until that spell shows content.
   * Device hilog 02:33: the WebSocket drops ("link is down") about every 10s; the pending diff
   * RPC fails (loading=false) and the reconnect bumps contextKey → reload(false). Keying the
   * spell on `loading` therefore restarted the 20s clock every ~10s. Key it on this flag instead.
   */
  private spellUnresolved: boolean = false;
  /** True once the current mode rendered diff rows; cleared when a user-started load begins. */
  private hasRenderedContent: boolean = false;
  /** Last non-empty workspace cwd seen; survives a transient '' pushed by the parent on reconnect. */
  private lastKnownCwd: string = '';
  /** When this view first saw no cwd and no store-backed load; -1 while a cwd is known. */
  private missingCwdSinceMs: number = -1;
  /** Last context signature applied — skips no-op @Watch storms from parent rebuilds. */
  private lastContextSignature: string = '';

  aboutToAppear(): void {
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.mode = normalizeMode(this.initialMode);
    if (this.mode === 'thread' && this.turnCount <= 0) {
      this.mode = 'working-tree';
    }
    this.lastContextSignature =
      `${this.cwd}|${this.threadId}|${this.contextKey}|${this.branchName}|${this.turnCount}`;
    this.reload();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
    this.clearLoadWatchdog();
    this.loadStartedAtMs = -1;
    this.generation++;
  }

  private handleInnerBack(): boolean {
    if (this.selectedFile.length > 0) {
      this.applyFilter('');
      return true;
    }
    return false;
  }

  onContextChanged(): void {
    const signature: string =
      `${this.cwd}|${this.threadId}|${this.contextKey}|${this.branchName}|${this.turnCount}`;
    if (signature === this.lastContextSignature) {
      return;
    }
    this.lastContextSignature = signature;
    this.selectedFile = '';
    // Device 02:37: Branch content rendered at +2s, then a socket drop/reconnect bumped
    // contextKey; the context reload cleared the rows and showed Loading, which later timed out.
    // A context refresh over already rendered content must not blank it: refresh in background.
    const hadContent: boolean = this.hasRenderedContent && !this.loading && !this.loadTimedOut;
    if (!hadContent) {
      this.headRef = '';
      this.baseRef = '';
    }
    // Keep the visible Loading deadline — @Watch storms must not reset the 20s clock.
    this.reload(false, hadContent);
  }

  private canUseThreadMode(): boolean {
    return this.turnCount > 0 && this.threadId.trim().length > 0;
  }

  private switchMode(next: ReviewMode): void {
    if (next === this.mode) {
      return;
    }
    if (next === 'thread' && !this.canUseThreadMode()) {
      return;
    }
    this.mode = next;
    this.selectedFile = '';
    // User picked a segment — start a fresh 20s clock for this attempt.
    // QA 0.1.20 t0: after tapping Branch the subtitle/segment said Branch but the Working Tree
    // rows (21 files) stayed on screen. Drop the previous segment's rows and enter Loading now,
    // before any request (which may bail out on a missing cwd/store) runs.
    this.generation++;
    this.hasRenderedContent = false;
    this.spellUnresolved = true;
    this.applyParsedFiles([], false, '', '');
    this.incomplete = false;
    this.errorText = '';
    this.loadTimedOut = false;
    this.loading = true;
    this.loadingDeadlinePulse = 0;
    this.loadSpell++;
    this.loadStartedAtMs = Date.now();
    this.reload(false);
  }

  private toggleWhitespace(): void {
    this.ignoreWhitespace = !this.ignoreWhitespace;
    this.reload(true);
  }

  /** Switches the visible Loading spell to Timed out + Retry. Late RPC replies are invalidated. */
  private markLoadTimedOut(source: string): void {
    this.clearLoadWatchdog();
    this.loadStartedAtMs = -1;
    // Invalidate in-flight RPC so a late reply cannot clear the timeout UI.
    this.generation++;
    this.loading = false;
    this.loadTimedOut = true;
    this.errorText = reviewErrorText(this.loadTimeoutMessage);
    this.applyParsedFiles([], false, '', '');
    hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG, 'timed out via %{public}s mode=%{public}s', source, this.mode);
  }

  private clearLoadWatchdog(): void {
    if (this.loadWatchdogTimer >= 0) {
      clearInterval(this.loadWatchdogTimer);
      this.loadWatchdogTimer = -1;
    }
  }

  /**
   * Forces error+Retry from wall-clock, independent of Promise generation churn.
   * resetDeadline=true (Retry / switchMode / first load) restarts the 20s clock;
   * false (@Watch while already Loading) keeps loadStartedAt so Branch cannot spin forever.
   */
  private armLoadWatchdog(message: string, resetDeadline: boolean): void {
    this.loadTimeoutMessage = message;
    if (resetDeadline || this.loadStartedAtMs < 0) {
      this.loadStartedAtMs = Date.now();
    }
    if (this.loadWatchdogTimer >= 0) {
      return;
    }
    this.loadWatchdogTimer = setInterval((): void => {
      const elapsed: number = this.loadStartedAtMs < 0 ? -1 : Date.now() - this.loadStartedAtMs;
      hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
        'watchdog tick mode=%{public}s loading=%{public}s elapsedMs=%{public}d',
        this.mode, `${this.loading}`, elapsed);
      if (!this.loading || this.loadStartedAtMs < 0) {
        this.clearLoadWatchdog();
        return;
      }
      if (elapsed < DIFF_LOAD_TIMEOUT_MS) {
        return;
      }
      this.markLoadTimedOut('watchdog');
    }, DIFF_LOAD_WATCHDOG_MS);
  }

  /**
   * No usable cwd / store. QA 0.1.20: a reconnect made this fire mid-spell and painted
   * "Review unavailable" + workspace text, killing the 20s clock, so Timed out never showed.
   * - Already Timed out: keep it.
   * - Rendered content on a context refresh: keep the content.
   * - Unresolved spell (Loading): keep the Loading block and its clock mounted; the watchdog /
   *   render-side animation still flips it to Timed out at 20s.
   * - Otherwise (first open with no cwd): show Loading for one 20s spell, then the workspace error.
   * The generation is not bumped, so an in-flight reply from before the blip can still land.
   */
  private handleMissingWorkspace(resetDeadline: boolean): void {
    hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
      'missing workspace store=%{public}s spellUnresolved=%{public}s loading=%{public}s timedOut=%{public}s content=%{public}s mode=%{public}s',
      this.diffStore === null ? 'null' : 'ok', `${this.spellUnresolved}`, `${this.loading}`,
      `${this.loadTimedOut}`, `${this.hasRenderedContent}`, this.mode);
    if (this.loadTimedOut && !resetDeadline) {
      return;
    }
    if (!resetDeadline && this.hasRenderedContent && !this.loading) {
      return;
    }
    if (!resetDeadline && (this.spellUnresolved || this.loading)) {
      if (!this.loading) {
        this.loading = true;
      }
      this.errorText = '';
      this.armLoadWatchdog(
        this.mode === 'thread' ? DIFF_TIMEOUT_THREAD : DIFF_TIMEOUT_WORKING,
        false,
      );
      return;
    }
    // Fresh attempt (first open / segment switch / Retry) with no cwd.
    const now: number = Date.now();
    if (resetDeadline || this.missingCwdSinceMs < 0) {
      this.missingCwdSinceMs = now;
    }
    if (now - this.missingCwdSinceMs >= DIFF_LOAD_TIMEOUT_MS) {
      this.clearLoadWatchdog();
      this.loadStartedAtMs = -1;
      this.loading = false;
      this.errorText = 'This thread does not have a workspace folder to review.';
      this.applyParsedFiles([], false, '', '');
      return;
    }
    this.spellUnresolved = true;
    this.hasRenderedContent = false;
    this.applyParsedFiles([], false, '', '');
    this.loading = true;
    this.loadTimedOut = false;
    this.errorText = '';
    this.loadingDeadlinePulse = 0;
    this.loadSpell++;
    this.armLoadWatchdog(DIFF_TIMEOUT_WORKING, true);
  }

  private async reload(resetDeadline: boolean = true, preserveContent: boolean = false): Promise<void> {
    const store: DiffStore | null = this.diffStore;
    const propCwd: string = this.cwd.trim();
    if (propCwd.length > 0) {
      this.lastKnownCwd = propCwd;
      this.missingCwdSinceMs = -1;
    }
    // A reconnect can push cwd '' for a moment (fresh store not re-synced). Reuse the last
    // known cwd instead of declaring the thread workspace-less.
    const normalizedCwd: string = propCwd.length > 0 ? propCwd : this.lastKnownCwd;
    const normalizedThreadId: string = this.threadId.trim();

    if (store === null || normalizedCwd.length === 0) {
      this.handleMissingWorkspace(resetDeadline);
      return;
    }
    this.generation++;
    const generation: number = this.generation;

    // A context-driven reload (@Watch) while this spell is already Loading or Timed out must not
    // restart the visible 20s clock or flip Timed out back to Loading.
    const keepContent: boolean = preserveContent && !resetDeadline && this.hasRenderedContent;
    const keepSpell: boolean = keepContent ||
      (!resetDeadline && (this.spellUnresolved || this.loading || this.loadTimedOut));
    if (!keepSpell) {
      this.spellUnresolved = true;
      this.hasRenderedContent = false;
      // Drop stale Working Tree rows so Branch always shows Loading/Error StateBlock.
      this.applyParsedFiles([], false, '', '');
      this.incomplete = false;
      this.loading = true;
      this.loadTimedOut = false;
      this.loadingDeadlinePulse = 0;
      this.loadSpell++;
      this.errorText = '';
    } else if (!this.loadTimedOut && !this.loading && !keepContent) {
      // Unresolved spell whose request died (e.g. socket drop): show Loading again, same clock.
      this.loading = true;
    }
    hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
      'reload resetDeadline=%{public}s keepSpell=%{public}s spell=%{public}d mode=%{public}s',
      `${resetDeadline}`, `${keepSpell}`, this.loadSpell, this.mode);
    const mode: ReviewMode = this.mode;
    let requestFailed: boolean = false;
    this.armLoadWatchdog(
      mode === 'thread' ? DIFF_TIMEOUT_THREAD : DIFF_TIMEOUT_WORKING,
      resetDeadline,
    );
    try {
      let files: ParsedDiffFile[] = [];
      let truncated: boolean = false;
      let incomplete: boolean = false;
      let headRef: string = '';
      let baseRef: string = '';

      if (mode === 'thread') {
        const diff = await withTimeoutObject(
          store.getFullThreadDiff({
            threadId: normalizedThreadId,
            toTurnCount: this.turnCount,
            ignoreWhitespace: this.ignoreWhitespace,
          }) as Promise<object>,
          DIFF_LOAD_TIMEOUT_MS,
          'Timed out loading thread diff. Check the connection and tap Retry.',
        ) as TurnDiff;
        // The thread folder's patch plus every tracked repository the turn changed.
        const render: TurnDiffRender = parseTurnDiffSections(diff);
        files = render.files;
        truncated = render.truncated;
      } else {
        const preview: ReviewDiffPreviewView = await withTimeoutObject(
          store.getReviewDiffPreview(
            normalizedCwd,
            mode === 'branch' ? 'branch-range' : 'working-tree',
            this.ignoreWhitespace,
          ) as Promise<object>,
          DIFF_LOAD_TIMEOUT_MS,
          'Timed out loading diff. If the host is reconnecting, wait and tap Retry.',
        ) as ReviewDiffPreviewView;
        const sources: ReviewDiffPreviewSource[] = preview.sources;
        let combined: string = '';
        for (let i: number = 0; i < sources.length; i++) {
          const source: ReviewDiffPreviewSource = sources[i];
          if (combined.length > 0 && source.diff.length > 0) {
            combined += '\n';
          }
          combined += source.diff;
          truncated = truncated || source.truncated;
          if (headRef.length === 0) {
            headRef = source.headRef;
          }
          if (baseRef.length === 0) {
            baseRef = source.baseRef;
          }
        }
        files = parseUnifiedDiff(combined);
        if (files.length === 0 && sources.length > 0) {
          files = filesFromStats(sources[0]);
        }
        incomplete = preview.incomplete;
      }

      if (generation !== this.generation) {
        return;
      }
      this.clearLoadWatchdog();
      this.loadStartedAtMs = -1;
      this.applyParsedFiles(files, truncated, headRef, baseRef);
      this.incomplete = incomplete;
      this.loadTimedOut = false;
      this.errorText = '';
      this.spellUnresolved = false;
      this.hasRenderedContent = files.length > 0;
      requestFailed = false;
    } catch (caught) {
      if (generation !== this.generation) {
        return;
      }
      requestFailed = !keepContent;
      if (!keepContent) {
        this.errorText = reviewErrorText(formatErrorMessage(caught as Object));
        this.applyParsedFiles([], false, '', '');
      }
      // Keep the wall clock while this visible spell is unresolved (reconnect failures).
      if (!this.spellUnresolved) {
        this.clearLoadWatchdog();
        this.loadStartedAtMs = -1;
      }
      hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
        'request failed spellUnresolved=%{public}s mode=%{public}s error=%{public}s',
        `${this.spellUnresolved}`, this.mode, this.errorText);
    } finally {
      if (generation === this.generation) {
        // A failed request inside an unresolved spell keeps the Loading block mounted so the
        // render-side 20s deadline is not restarted by a remount; watchdog/animation flip it.
        this.loading = requestFailed && this.spellUnresolved && !this.loadTimedOut;
      }
    }
  }

  private applyParsedFiles(
    files: ParsedDiffFile[],
    truncated: boolean,
    headRef: string,
    baseRef: string,
  ): void {
    this.parsedFiles = files;
    this.truncated = truncated;
    this.headRef = headRef;
    this.baseRef = baseRef;
    let additions: number = 0;
    let deletions: number = 0;
    for (let i: number = 0; i < files.length; i++) {
      additions += files[i].additions;
      deletions += files[i].deletions;
    }
    this.fileCount = files.length;
    this.additions = additions;
    this.deletions = deletions;
    this.rebuildRows();
  }

  private rebuildRows(): void {
    this.revision++;
    const rows: DiffListRow[] = buildDiffRows(this.parsedFiles, this.selectedFile, this.revision);
    this.rowsDataSource.replaceData(rows);
    this.rowCount = rows.length;
  }

  private applyFilter(path: string): void {
    if (this.selectedFile === path) {
      return;
    }
    this.selectedFile = path;
    this.rebuildRows();
    try {
      this.diffScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: true });
    } catch (_caught) {
      // List may not be mounted yet.
    }
  }

  private subtitleText(): string {
    if (this.mode === 'branch' && this.headRef.length > 0 && this.baseRef.length > 0) {
      return `${this.headRef} → ${this.baseRef}`;
    }
    if (this.mode === 'branch' && this.branchName.length > 0) {
      return this.branchName;
    }
    return this.cwd;
  }

  @Builder
  private HeaderBar() {
    Row({ space: 10 }) {
      Row() {
        NativeIcon({ name: NativeIcons.BACK, glyphSize: 16, color: IosTheme.FOREGROUND });
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Back to chat')
      .onClick((): void => {
        if (!this.handleInnerBack()) {
          this.onBack();
        }
      });

      Column({ space: 1 }) {
        Text('Review')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        Text(this.subtitleText())
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text('Whitespace')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.ignoreWhitespace ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED)
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(11)
        .backgroundColor(this.ignoreWhitespace ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
        .accessibilityText(this.ignoreWhitespace ? 'Ignore whitespace: on' : 'Ignore whitespace: off')
        .onClick((): void => {
          this.toggleWhitespace();
        });

      Row() {
        NativeIcon({ name: NativeIcons.REFRESH, glyphSize: 16, color: IosTheme.FOREGROUND });
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Refresh diff')
      .onClick((): void => {
        this.reload();
      });
    }
    .width('100%')
    .height(HEADER_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(IosTheme.SCREEN_BG)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private FileChipBar() {
    if (this.fileCount <= 1) {
      // Single-file diffs do not need a jump strip.
    } else {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(this.parsedFiles, (file: ParsedDiffFile) => {
            Text(file.path.indexOf('/') >= 0 ? file.path.substring(file.path.lastIndexOf('/') + 1) : file.path)
              .fontSize(11)
              .fontWeight(this.selectedFile === file.path ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.selectedFile === file.path ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(10)
              .backgroundColor(this.selectedFile === file.path ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
              .maxLines(1)
              .constraintSize({ maxWidth: 160 })
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .accessibilityText(`Jump to ${file.path}`)
              .onClick((): void => {
                this.applyFilter(this.selectedFile === file.path ? '' : file.path);
              });
          }, (file: ParsedDiffFile): string => `chip|${file.path}`);
        }
        .padding({ left: 16, right: 16 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .padding({ bottom: 6 });
    }
  }

  @Builder
  private SummaryBar() {
    Row({ space: 8 }) {
      Text(`${this.fileCount} ${this.fileCount === 1 ? 'file' : 'files'}`)
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      Text(`+${formatCount(this.additions)}`)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.EMERALD);
      Text(`-${formatCount(this.deletions)}`)
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Blank();
      if (this.selectedFile.length > 0) {
        Text('All files')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(9)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .accessibilityText('Show all files')
          .onClick((): void => {
            this.applyFilter('');
          });
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 2, bottom: 8 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private Notice(text: string, tone: string) {
    Text(text)
      .fontSize(11)
      .fontColor(tone)
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 });
  }

  /**
   * Loading StateBlock whose deadline is drawn by the render pipeline, not by JS timers.
   * Both copies (Loading / Timed out) are stacked in fixed-height slots. A 20s explicit
   * animation with a one-step end curve keeps the Timed out copy transparent until 20s and
   * then flips it on; the frame is committed by the render service, so no setTimeout,
   * setInterval or animation onFinish callback has to run on the JS thread for the text to
   * change. Retry is always visible underneath.
   */
  @Builder
  private LoadingDeadlineBlock() {
    Column({ space: 8 }) {
      Stack() {
        Column({ space: 8 }) {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Loading diff')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .textAlign(TextAlign.Center);
          Text('Fetching changes from the host…')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .justifyContent(FlexAlign.Center)
        .opacity(1 - this.loadingDeadlinePulse);

        Column({ space: 8 }) {
          Text('Timed out loading diff')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.DANGER_FG)
            .textAlign(TextAlign.Center);
          Text(DIFF_TIMEOUT_WORKING)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .justifyContent(FlexAlign.Center)
        .opacity(this.loadingDeadlinePulse);
      }
      .width('100%')
      .height(96);

      Button('Retry')
        .height(32)
        .fontSize(12)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .accessibilityText('Retry loading diff')
        .onClick((): void => {
          this.reload();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24)
    .onAppear((): void => {
      this.runLoadingDeadlineAnimation(this.loadSpell);
    });
  }

  /**
   * Explicit render-side deadline. Target value 1 is set inside the animation closure; the
   * step-end curve holds the displayed opacity at 0 for the whole 20s and jumps at the end.
   * onFinish only syncs @State for the error branch / hilog; the visible flip does not need it.
   */
  private runLoadingDeadlineAnimation(spell: number): void {
    if (spell !== this.loadSpell || this.animatedSpell === spell) {
      return;
    }
    this.animatedSpell = spell;
    const elapsed: number = this.loadStartedAtMs < 0 ? 0 : Date.now() - this.loadStartedAtMs;
    const remaining: number = Math.max(0, DIFF_LOAD_TIMEOUT_MS - elapsed);
    hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
      'animation deadline armed spell=%{public}d remainingMs=%{public}d mode=%{public}s',
      spell, remaining, this.mode);
    this.getUIContext().animateTo({
      duration: remaining,
      curve: curves.stepsCurve(1, true),
      onFinish: (): void => {
        hilog.info(DIFF_LOG_DOMAIN, DIFF_LOG_TAG,
          'animation deadline finished spell=%{public}d current=%{public}d loading=%{public}s timedOut=%{public}s mode=%{public}s',
          spell, this.loadSpell, `${this.loading}`, `${this.loadTimedOut}`, this.mode);
        if (spell !== this.loadSpell) {
          return;
        }
        if (this.loading && !this.loadTimedOut) {
          this.markLoadTimedOut('animation');
        }
      },
    }, (): void => {
      this.loadingDeadlinePulse = 1;
    });
  }

  @Builder
  private StateBlock(title: string, detail: string, showRetry: boolean) {
    Column({ space: 8 }) {
      if (this.loading) {
        LoadingProgress()
          .width(24)
          .height(24)
          .color(IosTheme.FOREGROUND_MUTED);
      }
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.errorText.length > 0 ? IosTheme.DANGER_FG : IosTheme.FOREGROUND)
        .textAlign(TextAlign.Center);
      if (detail.length > 0) {
        Text(detail)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center)
          .copyOption(CopyOptions.LocalDevice);
      }
      if (showRetry) {
        Button('Retry')
          .height(32)
          .fontSize(12)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick((): void => {
            this.reload();
          });
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private FileRow(row: DiffListRow) {
    Row({ space: 6 }) {
      Text(row.badge)
        .fontSize(9)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.CARD_BG)
        .width(16)
        .height(16)
        .textAlign(TextAlign.Center)
        .borderRadius(4)
        .backgroundColor(this.selectedFile === row.filePath ? IosTheme.PRIMARY : IosTheme.FOREGROUND_TERTIARY);
      Text(row.title)
        .fontSize(11)
        .fontWeight(this.selectedFile === row.filePath ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .fontFamily('monospace')
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
      Text(row.meta)
        .fontSize(10)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1);
    }
    .width('100%')
    .height(FILE_ROW_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(rowBackground(row.kind))
    .alignItems(VerticalAlign.Center)
    .accessibilityText(row.title)
    .onClick((): void => {
      this.applyFilter(this.selectedFile === row.filePath ? '' : row.filePath);
    });
  }

  @Builder
  private CodeRow(row: DiffListRow) {
    Row({ space: 0 }) {
      Text(row.oldLine)
        .width(LINE_NUMBER_WIDTH)
        .fontSize(9)
        .fontColor(IosTheme.FOREGROUND_TERTIARY)
        .fontFamily('monospace')
        .textAlign(TextAlign.End)
        .padding({ right: 4 });
      Text(row.newLine)
        .width(LINE_NUMBER_WIDTH)
        .fontSize(9)
        .fontColor(IosTheme.FOREGROUND_TERTIARY)
        .fontFamily('monospace')
        .textAlign(TextAlign.End)
        .padding({ right: 4 });
      Text(rowMarker(row.kind))
        .width(10)
        .fontSize(9)
        .fontColor(rowForeground(row.kind))
        .fontFamily('monospace')
        .textAlign(TextAlign.Center);
      Text(row.title)
        .layoutWeight(1)
        .fontSize(10)
        .fontColor(rowForeground(row.kind))
        .fontFamily('monospace')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ right: 8 });
    }
    .width('100%')
    .height(DIFF_ROW_HEIGHT)
    .backgroundColor(rowBackground(row.kind))
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      if (row.kind !== 'hunk' && row.filePath.length > 0) {
        const lineNum: string = row.newLine.trim().length > 0 ? row.newLine.trim() : row.oldLine.trim();
        this.commentTargetFile = row.filePath;
        this.commentTargetLine = lineNum;
        this.commentTargetCode = row.title;
        this.commentInputText = '';
        this.commentSheetVisible = true;
      }
    });
  }

  private formatSingleReviewComment(filePath: string, line: string, code: string, note: string): string {
    const loc: string = line.length > 0 ? `${filePath}:${line}` : filePath;
    const snippet: string = code.trim().length > 0 ? `\n> \`${code.trim()}\`` : '';
    return `- **${loc}**${snippet}\n  ${note.trim()}`;
  }

  private addCurrentCommentToBatch(): void {
    const trimmed: string = this.commentInputText.trim();
    if (trimmed.length === 0) {
      return;
    }
    const entry: string = this.formatSingleReviewComment(
      this.commentTargetFile,
      this.commentTargetLine,
      this.commentTargetCode,
      trimmed,
    );
    const next: string[] = this.reviewCommentPayloads.slice();
    next.push(entry);
    this.reviewCommentPayloads = next;
    this.reviewCommentsCount = next.length;
    this.commentInputText = '';
    this.commentSheetVisible = false;
  }

  private sendCurrentCommentNow(): void {
    const trimmed: string = this.commentInputText.trim();
    if (trimmed.length === 0) {
      return;
    }
    const entry: string = this.formatSingleReviewComment(
      this.commentTargetFile,
      this.commentTargetLine,
      this.commentTargetCode,
      trimmed,
    );
    const all: string[] = this.reviewCommentPayloads.slice();
    all.push(entry);
    this.reviewCommentPayloads = [];
    this.reviewCommentsCount = 0;
    this.commentInputText = '';
    this.commentSheetVisible = false;
    this.onSendReviewComments(`Please address the following code review comments:\n\n${all.join('\n\n')}`);
  }

  private flushReviewBatch(): void {
    if (this.reviewCommentPayloads.length === 0) {
      return;
    }
    const body: string = this.reviewCommentPayloads.join('\n\n');
    this.reviewCommentPayloads = [];
    this.reviewCommentsCount = 0;
    this.onSendReviewComments(`Please address the following code review comments:\n\n${body}`);
  }

  @Builder
  private ReviewCommentSheet() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('Add review comment')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND);
          Text(this.commentTargetLine.length > 0 ? `${this.commentTargetFile}:${this.commentTargetLine}` : this.commentTargetFile)
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
        Text('✕')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .padding(8)
          .onClick(() => {
            this.commentSheetVisible = false;
          });
      }
      .width('100%');

      if (this.commentTargetCode.trim().length > 0) {
        Text(this.commentTargetCode.trim())
          .fontSize(12)
          .fontFamily('monospace')
          .fontColor(IosTheme.FOREGROUND)
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor(IosTheme.SUBTLE_BG)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }

      TextArea({ placeholder: 'Write your review comment for the agent…', text: this.commentInputText })
        .width('100%')
        .height(96)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .backgroundColor(IosTheme.CARD_BG)
        .borderRadius(12)
        .border({ width: 1, color: IosTheme.BORDER })
        .padding(10)
        .onChange((value: string) => {
          this.commentInputText = value;
        });

      Row({ space: 10 }) {
        Button('Add to batch')
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.commentInputText.trim().length > 0)
          .onClick(() => {
            this.addCurrentCommentToBatch();
          });
        Button('Send to Agent')
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .enabled(this.commentInputText.trim().length > 0)
          .onClick(() => {
            this.sendCurrentCommentNow();
          });
      }
      .width('100%');
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 24 })
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private DiffList() {
    List({ space: 0, scroller: this.diffScroller }) {
      LazyForEach(
        this.rowsDataSource,
        (row: DiffListRow) => {
          ListItem() {
            if (row.kind === 'file') {
              this.FileRow(row);
            } else {
              this.CodeRow(row);
            }
          };
        },
        (row: DiffListRow): string => row.key,
      );
    }
    .width('100%')
    .layoutWeight(1)
    .edgeEffect(EdgeEffect.Spring)
    .cachedCount(12);
  }

  build() {
    Column() {
      this.HeaderBar();
      // QA 0.1.19: subtitle turned `main` (mode = branch) while the Working Tree segment stayed
      // highlighted. The old `Segment(...)` @Builder took four by-value params; ArkUI does not
      // refresh a by-value @Builder when the state behind its params changes. Inline + direct
      // `this.mode` reads, keyed by mode so the highlight is rebuilt on every switch.
      Row({ space: 2 }) {
        Text('Working Tree')
          .fontSize(12)
          .fontWeight(this.mode === 'working-tree' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.mode === 'working-tree' ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
          .layoutWeight(1)
          .height(28)
          .textAlign(TextAlign.Center)
          .borderRadius(7)
          .backgroundColor(this.mode === 'working-tree' ? IosTheme.CARD_BG : Color.Transparent)
          .maxLines(1)
          .accessibilityText(this.mode === 'working-tree' ? 'Working Tree, selected' : 'Working Tree')
          .key(`diff-seg-working-tree-${this.mode}`)
          .onClick((): void => {
            this.switchMode('working-tree');
          });
        Text('Branch')
          .fontSize(12)
          .fontWeight(this.mode === 'branch' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.mode === 'branch' ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
          .layoutWeight(1)
          .height(28)
          .textAlign(TextAlign.Center)
          .borderRadius(7)
          .backgroundColor(this.mode === 'branch' ? IosTheme.CARD_BG : Color.Transparent)
          .maxLines(1)
          .accessibilityText(this.mode === 'branch' ? 'Branch, selected' : 'Branch')
          .key(`diff-seg-branch-${this.mode}`)
          .onClick((): void => {
            this.switchMode('branch');
          });
        Text('Thread')
          .fontSize(12)
          .fontWeight(this.mode === 'thread' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(!this.canUseThreadMode()
            ? IosTheme.FOREGROUND_TERTIARY
            : (this.mode === 'thread' ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED))
          .opacity(this.canUseThreadMode() ? 1 : 0.45)
          .layoutWeight(1)
          .height(28)
          .textAlign(TextAlign.Center)
          .borderRadius(7)
          .backgroundColor(this.mode === 'thread' ? IosTheme.CARD_BG : Color.Transparent)
          .maxLines(1)
          .accessibilityText(this.mode === 'thread' ? 'Thread, selected' : 'Thread')
          .key(`diff-seg-thread-${this.mode}`)
          .onClick((): void => {
            if (this.canUseThreadMode()) {
              this.switchMode('thread');
            }
          });
      }
      .width('100%')
      .height(32)
      .padding(2)
      .borderRadius(9)
      .backgroundColor(segmentTrackBg())
      .margin({ left: 16, right: 16, bottom: 8 });
      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      // Error wins over leftover rows; Loading wins while in-flight (rows cleared on reload).
      if (!this.loading && this.errorText.length > 0) {
        if (this.loadTimedOut) {
          this.StateBlock('Timed out loading diff', this.errorText, true);
        } else {
          this.StateBlock('Review unavailable', this.errorText, true);
        }
      } else if (this.loading) {
        this.LoadingDeadlineBlock();
      } else if (this.rowCount === 0) {
        this.StateBlock(
          'No changes',
          this.mode === 'thread'
            ? 'No file changes in this thread turn yet. Pull to refresh after the agent edits files.'
            : 'Working tree is clean — nothing to review.',
          true,
        );
      } else {
        this.SummaryBar();
        this.FileChipBar();
        if (this.selectedFile.length > 0) {
          this.Notice(this.selectedFile, IosTheme.FOREGROUND_MUTED);
        }
        if (this.truncated) {
          this.Notice('This diff was truncated by the server.', IosTheme.WARNING_FG);
        }
        if (this.incomplete) {
          this.Notice('Some repositories could not be listed.', IosTheme.FOREGROUND_MUTED);
        }
        if (this.errorText.length > 0) {
          this.Notice(this.errorText, IosTheme.DANGER_FG);
        }
        this.DiffList();
        if (this.reviewCommentsCount > 0) {
          Row({ space: 10 }) {
            Text(`${this.reviewCommentsCount} review comment${this.reviewCommentsCount > 1 ? 's' : ''}`)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .layoutWeight(1);
            Button('Clear')
              .height(32)
              .fontSize(12)
              .backgroundColor(IosTheme.ROW_HOVER_BG)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .onClick(() => {
                this.reviewCommentPayloads = [];
                this.reviewCommentsCount = 0;
              });
            Button('Send to Agent')
              .height(32)
              .fontSize(12)
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .onClick(() => {
                this.flushReviewBatch();
              });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 10 })
          .backgroundColor(IosTheme.CARD_BG)
          .border({ width: { top: 1 }, color: IosTheme.BORDER });
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindSheet($$this.commentSheetVisible, this.ReviewCommentSheet(), {
      height: SheetSize.MEDIUM,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.commentSheetVisible = false;
      },
    });
  }
}

function reviewErrorText(message: string): string {
  if (message.indexOf('not a git repository') >= 0) {
    return 'This folder is not a git repository, so there is nothing to review.';
  }
  return message;
}
