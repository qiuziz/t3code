import { pasteboard } from '@kit.BasicServicesKit';
import { formatErrorMessage } from '../model/ViewModels';
import { PtyTerminalSessionInfo, PtyTerminalStatus, PtyTerminalStore } from '../state/PtyTerminalStore';
import { TerminalOutputStore } from '../state/TerminalOutputStore';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import { terminalSessionLabel } from './components/ThreadHeaderTerminalMenu';

/**
 * Mirrors apps/mobile ThreadTerminalRouteScreen: one screen that shows either the
 * interactive shell (a PTY) or the live output of a command the agent ran.
 */
const HEADER_HEIGHT: number = 52;
const INPUT_BAR_HEIGHT: number = 52;
const TERMINAL_FONT_SIZE: number = 11;
const TERMINAL_LINE_HEIGHT: number = 16;
/** A monospace advance relative to the font size; the PTY needs a sane grid, not glyph metrics. */
const TERMINAL_CHAR_WIDTH_RATIO: number = 0.6;
const TERMINAL_TEXT_PADDING_X: number = 24;
const TERMINAL_TEXT_PADDING_Y: number = 26;
const MIN_TERMINAL_COLS: number = 20;
const MAX_TERMINAL_COLS: number = 1000;
const MIN_TERMINAL_ROWS: number = 2;
const MAX_TERMINAL_ROWS: number = 500;
const RESIZE_DEBOUNCE_MS: number = 150;
const TERMINAL_BG: string = '#18181B';
const TERMINAL_FG: string = '#E4E4E7';
const TERMINAL_MUTED: string = '#A1A1AA';
const TERMINAL_BORDER: string = '#3F3F46';
const TERMINAL_PANEL_BG: string = '#27272A';
function segmentTrackBg(): string {
  return IosTheme.isDark ? '#1A1B1B' : '#EFEFF1';
}
const CTRL_C: string = '\u0003';
const TAB: string = '\t';
const CARRIAGE_RETURN: string = '\r';

export type TerminalScreenMode = 'shell' | 'commands';

/** One agent command the Commands tab can stream; `status` is "running", "completed" or "failed". */
export interface TerminalCommandChoice {
  itemId: string;
  label: string;
  status: string;
}

function normalizeScreenMode(value: string): TerminalScreenMode {
  return value === 'commands' ? 'commands' : 'shell';
}

/** Area sizes arrive as vp numbers; anything else leaves the grid unchanged. */
function areaLength(value: Length): number {
  if (typeof value === 'number') {
    return value;
  }
  if (typeof value === 'string') {
    const parsed: number = Number.parseFloat(value);
    return Number.isFinite(parsed) ? parsed : 0;
  }
  return 0;
}

function statusLabel(status: PtyTerminalStatus, exitCode: number): string {
  switch (status) {
    case 'starting':
      return 'Starting';
    case 'running':
      return 'Running';
    case 'exited':
      return exitCode >= 0 ? `Exited (${exitCode})` : 'Exited';
    case 'error':
      return 'Error';
    case 'closed':
      return 'Closed';
    default:
      return 'Connecting';
  }
}

function commandStatusLabel(status: string): string {
  if (status === 'running') {
    return 'Running';
  }
  if (status === 'failed') {
    return 'Failed';
  }
  return 'Done';
}

/**
 * The thread's terminal screen. The controller supplies the workspace `cwd`, the
 * thread's `branchLabel`, a `PtyTerminalStore` for the shell and a
 * `TerminalOutputStore` for agent commands; `contextKey` forces a reload when the
 * connection identity changes under an unchanged thread.
 */
@Component
export struct ThreadTerminalView {
  @Prop @Watch('onContextChanged') cwd: string = '';
  @Prop @Watch('onContextChanged') threadId: string = '';
  @Prop @Watch('onContextChanged') contextKey: string = '';
  @Prop worktreePath: string = '';
  @Prop projectRoot: string = '';
  @Prop @Watch('onContextChanged') branchLabel: string = '';
  @Prop initialMode: string = 'shell';
  @Prop initialItemId: string = '';
  /** Opens (or reattaches) this session instead of the thread's active one; empty keeps old behaviour. */
  @Prop initialTerminalId: string = '';
  /** A project script to type once the shell runs; `pendingScriptNonce` makes it run exactly once. */
  @Prop pendingScriptCommand: string = '';
  @Prop @Watch('onPendingScriptChanged') pendingScriptNonce: number = 0;
  @Prop commandItems: TerminalCommandChoice[] = [];

  /** Not @Prop: class instances passed at construction; the props drive reloads. */
  ptyStore: PtyTerminalStore | null = null;
  outputStore: TerminalOutputStore | null = null;

  onBack: () => void = (): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State mode: TerminalScreenMode = 'shell';
  @State selectedItemId: string = '';
  @State shellOutput: string = '';
  @State sessionInfos: PtyTerminalSessionInfo[] = [];
  @State activeSessionId: string = '';
  @State commandOutput: string = '';
  @State commandRunning: boolean = false;
  @State shellStatus: string = 'Connecting';
  @State shellError: string = '';
  @State localError: string = '';
  @State draft: string = '';
  @State sending: boolean = false;
  @State isAtBottom: boolean = true;
  @State showScrollToBottom: boolean = false;

  private readonly shellScroller: Scroller = new Scroller();
  private readonly commandScroller: Scroller = new Scroller();
  private changeHandler: () => void = (): void => {};
  private shellAttached: boolean = false;
  private resizeTimer: number = -1;
  /** The grid the visible output area holds, and the last one sent to the shell. */
  private measuredCols: number = 0;
  private measuredRows: number = 0;
  private sentCols: number = 0;
  private sentRows: number = 0;
  private restarting: boolean = false;
  private closing: boolean = false;
  /** Bumped when the screen leaves or retargets; an awaited action from the old context stops. */
  private lifecycleEpoch: number = 0;
  /** The last nonce this screen launched; a remount must not type the same script twice. */
  private lastPendingNonce: number = 0;
  /** Cheap identity for the tab strip, so a stream of output does not rebuild it. */
  private sessionSignature: string = '';

  aboutToAppear(): void {
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.changeHandler = (): void => {
      this.syncFromStores();
    };
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty !== null) {
      pty.onChange(this.changeHandler);
    }
    const output: TerminalOutputStore | null = this.outputStore;
    if (output !== null) {
      output.onChange(this.changeHandler);
    }

    this.mode = normalizeScreenMode(this.initialMode);
    const initialItem: string = this.initialItemId.trim();
    if (initialItem.length > 0) {
      this.mode = 'commands';
      this.selectCommand(initialItem);
      return;
    }
    if (this.mode === 'commands') {
      this.selectFirstCommand();
      return;
    }
    this.attachShell();
    this.runPendingScript();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
    this.lifecycleEpoch++;
    this.cancelResize();
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty !== null) {
      pty.removeChangeHandler(this.changeHandler);
      pty.detach();
    }
    const output: TerminalOutputStore | null = this.outputStore;
    if (output !== null) {
      output.removeChangeHandler(this.changeHandler);
      if (this.selectedItemId.length > 0) {
        output.release(this.selectedItemId);
      }
    }
  }

  private handleInnerBack(): boolean {
    if (this.mode === 'commands' && this.selectedItemId.length > 0) {
      this.selectedItemId = '';
      this.commandOutput = '';
      this.commandRunning = false;
      return true;
    }
    return false;
  }

  onContextChanged(): void {
    this.lifecycleEpoch++;
    // An action from the old context must not keep the new context's buttons disabled.
    this.closing = false;
    this.restarting = false;
    this.draft = '';
    this.shellAttached = false;
    this.sessionSignature = '';
    if (this.mode === 'shell') {
      this.attachShell();
      this.runPendingScript();
      return;
    }
    if (this.selectedItemId.length > 0) {
      this.selectCommand(this.selectedItemId);
      return;
    }
    this.selectFirstCommand();
  }

  private attachShell(): void {
    const pty: PtyTerminalStore | null = this.ptyStore;
    const normalizedCwd: string = this.cwd.trim();
    if (pty === null) {
      this.shellError = 'The terminal is not connected to this environment.';
      return;
    }
    if (normalizedCwd.length === 0) {
      this.shellError = 'This thread has no workspace folder to open a shell in.';
      return;
    }
    this.shellError = '';
    this.shellAttached = true;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    const initialTerminalId: string = this.initialTerminalId.trim();
    const restartForScript: boolean = this.pendingScriptCommand.trim().length > 0 &&
      this.pendingScriptNonce > this.lastPendingNonce;
    if (initialTerminalId.length > 0) {
      // The header menu named a session: open that one, not whatever was active before.
      pty.attachSession(
        this.threadId,
        initialTerminalId,
        normalizedCwd,
        this.worktreePath,
        this.measuredCols > 0 ? this.measuredCols : undefined,
        this.measuredRows > 0 ? this.measuredRows : undefined,
        restartForScript,
        this.projectRoot,
      );
    } else {
      // Entry attaches to the session the server kept; only the explicit Restart restarts it.
      pty.attach(
        this.threadId,
        normalizedCwd,
        this.worktreePath,
        this.measuredCols > 0 ? this.measuredCols : undefined,
        this.measuredRows > 0 ? this.measuredRows : undefined,
        restartForScript,
        this.projectRoot,
      );
    }
    this.sentCols = this.measuredCols;
    this.sentRows = this.measuredRows;
    this.syncFromStores();
  }

  /** Reads whichever mode is on screen; the other side's output stays in its store. */
  private syncFromStores(): void {
    if (this.mode === 'shell') {
      const pty: PtyTerminalStore | null = this.ptyStore;
      if (pty !== null) {
        this.shellOutput = pty.outputText();
        this.shellStatus = statusLabel(pty.status(), pty.exitCode());
        this.shellError = pty.error();
        this.refreshSessionTabs();
        if (pty.status() === 'running'
          && (this.measuredCols !== this.sentCols || this.measuredRows !== this.sentRows)) {
          // The first snapshot can beat the layout measurement; resize once the shell runs.
          this.scheduleResize();
        }
        if (this.isAtBottom && this.shellOutput.length > 0) {
          this.scrollShellToBottomDeferred();
        }
      }
      return;
    }
    const output: TerminalOutputStore | null = this.outputStore;
    if (output !== null && this.selectedItemId.length > 0) {
      this.commandOutput = output.getOutput(this.selectedItemId);
      this.commandRunning = output.isRunning(this.selectedItemId);
    }
  }

  private scrollShellToBottomDeferred(): void {
    this.scrollShellToBottomNow();
    setTimeout((): void => {
      if (this.isAtBottom) {
        this.scrollShellToBottomNow();
      }
    }, 32);
  }

  private scrollShellToBottomNow(): void {
    try {
      this.shellScroller.scrollEdge(Edge.Bottom);
    } catch (_caught) {
      // The scroll can run before the panel mounts.
    }
  }

  private switchMode(next: TerminalScreenMode): void {
    if (next === this.mode) {
      return;
    }
    this.mode = next;
    this.localError = '';
    if (next === 'shell') {
      if (!this.shellAttached) {
        this.attachShell();
        return;
      }
      this.syncFromStores();
      this.scrollShellToBottomDeferred();
      return;
    }
    if (this.selectedItemId.length === 0) {
      this.selectFirstCommand();
    }
  }

  private selectFirstCommand(): void {
    if (this.commandItems.length === 0) {
      return;
    }
    this.selectCommand(this.commandItems[0].itemId);
  }

  private selectCommand(itemId: string): void {
    const normalized: string = itemId.trim();
    if (normalized.length === 0) {
      return;
    }
    const previous: string = this.selectedItemId;
    this.selectedItemId = normalized;
    this.commandOutput = '';
    this.commandRunning = false;
    const output: TerminalOutputStore | null = this.outputStore;
    if (output !== null) {
      if (previous.length > 0 && previous !== normalized) {
        output.release(previous);
      }
      output.subscribe(this.threadId, normalized);
      this.commandOutput = output.getOutput(normalized);
      this.commandRunning = output.isRunning(normalized);
    }
    this.focusCommandEnd();
  }

  private focusCommandEnd(): void {
    try {
      this.commandScroller.scrollEdge(Edge.Bottom);
    } catch (_caught) {
      // The scroll can run before the panel mounts.
    }
  }

  private async sendDraft(): Promise<void> {
    const text: string = this.draft;
    if (text.length === 0 || this.sending) {
      return;
    }
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null) {
      return;
    }
    this.sending = true;
    this.localError = '';
    try {
      const ok: boolean = await pty.write(text + CARRIAGE_RETURN);
      if (!ok) {
        this.localError = 'The shell is not accepting input right now.';
        return;
      }
      this.draft = '';
      this.isAtBottom = true;
      this.showScrollToBottom = false;
      this.scrollShellToBottomDeferred();
    } catch (caught) {
      this.localError = formatErrorMessage(caught as Object);
    } finally {
      this.sending = false;
    }
  }

  private async sendControl(data: string): Promise<void> {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null) {
      return;
    }
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    const ok: boolean = await pty.write(data);
    if (!ok) {
      this.localError = 'The shell is not accepting input right now.';
    }
  }

  private async clearShell(): Promise<void> {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null) {
      return;
    }
    await pty.clear();
  }

  /**
   * The explicit restart: stop without deleting the scrollback the server persists, then attach
   * so the new shell inherits it. A running shell must be stopped first; attach alone is a no-op.
   */
  private async restartShell(): Promise<void> {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null || this.restarting) {
      return;
    }
    const normalizedCwd: string = this.cwd.trim();
    if (normalizedCwd.length === 0) {
      return;
    }
    this.restarting = true;
    this.shellError = '';
    this.localError = '';
    const epoch: number = this.lifecycleEpoch;
    const expectedThreadId: string = this.threadId;
    try {
      const restarted: boolean = await pty.restart(
        this.threadId,
        normalizedCwd,
        this.worktreePath,
        this.measuredCols > 0 ? this.measuredCols : undefined,
        this.measuredRows > 0 ? this.measuredRows : undefined,
        this.projectRoot,
      );
      if (!this.isCurrentContext(epoch, expectedThreadId)) {
        return;
      }
      if (!restarted) {
        this.localError = 'Could not restart the shell.';
        return;
      }
      this.isAtBottom = true;
      this.showScrollToBottom = false;
      this.sentCols = this.measuredCols;
      this.sentRows = this.measuredRows;
    } catch (caught) {
      if (this.isCurrentContext(epoch, expectedThreadId)) {
        this.localError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (this.isCurrentContext(epoch, expectedThreadId)) {
        this.restarting = false;
      }
    }
  }

  /** Publishes the tab strip only when the session set or a status actually changed. */
  private refreshSessionTabs(): void {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null) {
      return;
    }
    const infos: PtyTerminalSessionInfo[] = pty.listSessions(this.threadId);
    let signature: string = pty.activeTerminalId();
    for (let i: number = 0; i < infos.length; i++) {
      signature += `|${infos[i].terminalId}:${infos[i].status}`;
    }
    if (signature === this.sessionSignature) {
      return;
    }
    this.sessionSignature = signature;
    this.sessionInfos = infos;
    this.activeSessionId = pty.activeTerminalId();
  }

  private switchSession(terminalId: string): void {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null || terminalId === this.activeSessionId) {
      return;
    }
    if (!pty.switchSession(this.threadId, terminalId)) {
      return;
    }
    this.localError = '';
    this.shellOutput = '';
    this.sentCols = 0;
    this.sentRows = 0;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    this.syncFromStores();
    this.scheduleResize();
  }

  /** `+ New`: another shell for this thread, numbered by the store so ids never collide. */
  private openNewTerminal(): void {
    const pty: PtyTerminalStore | null = this.ptyStore;
    const normalizedCwd: string = this.cwd.trim();
    if (pty === null) {
      this.shellError = 'The terminal is not connected to this environment.';
      return;
    }
    if (normalizedCwd.length === 0) {
      this.shellError = 'This thread has no workspace folder to open a shell in.';
      return;
    }
    this.localError = '';
    const opened: string = pty.openNewSession(
      this.threadId,
      normalizedCwd,
      this.worktreePath,
      this.measuredCols > 0 ? this.measuredCols : undefined,
      this.measuredRows > 0 ? this.measuredRows : undefined,
      this.projectRoot,
    );
    if (opened.length === 0) {
      this.localError = 'Could not open a new terminal.';
      return;
    }
    this.shellAttached = true;
    this.shellOutput = '';
    this.sentCols = 0;
    this.sentRows = 0;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    this.syncFromStores();
    this.scheduleResize();
  }

  /** The tab strip's close: this one does delete the history, like iOS closing a session. */
  private confirmCloseSession(): void {
    if (this.ptyStore === null || this.closing) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: 'Close terminal?',
      message: 'This stops the running process and clears its history.',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: 'Cancel',
        fontColor: IosTheme.FOREGROUND_MUTED,
        action: (): void => {},
      },
      secondaryButton: {
        value: 'Close',
        fontColor: IosTheme.DANGER_FG,
        action: (): void => {
          void this.closeCurrentSession();
        },
      },
    });
  }

  private async closeCurrentSession(): Promise<void> {
    const pty: PtyTerminalStore | null = this.ptyStore;
    const terminalId: string = this.activeSessionId;
    if (pty === null || this.closing || terminalId.length === 0) {
      return;
    }
    this.closing = true;
    const epoch: number = this.lifecycleEpoch;
    const expectedThreadId: string = this.threadId;
    try {
      const closed: boolean = await pty.closeSession(this.threadId, terminalId);
      // The user may have left or opened another thread's terminal while this was pending.
      if (!this.isCurrentContext(epoch, expectedThreadId)) {
        return;
      }
      if (!closed) {
        this.localError = 'Could not close the terminal.';
        return;
      }
      if (pty.listSessions(this.threadId).length === 0) {
        this.shellOutput = '';
        this.onBack();
        return;
      }
      // Another session is active now; the store already reattached it.
      this.shellOutput = '';
      this.sentCols = 0;
      this.sentRows = 0;
      this.isAtBottom = true;
      this.showScrollToBottom = false;
      this.syncFromStores();
      this.scheduleResize();
    } catch (caught) {
      if (this.isCurrentContext(epoch, expectedThreadId)) {
        this.localError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (this.isCurrentContext(epoch, expectedThreadId)) {
        this.closing = false;
      }
    }
  }

  /**
   * Types a project script once the shell is up. The nonce is the run key, so a remount or a
   * reconnect with the same pending script does not run it a second time.
   */
  private runPendingScript(): void {
    const command: string = this.pendingScriptCommand.trim();
    const nonce: number = this.pendingScriptNonce;
    if (command.length === 0 || nonce <= this.lastPendingNonce) {
      return;
    }
    if (this.mode !== 'shell') {
      this.switchMode('shell');
    }
    const pty: PtyTerminalStore | null = this.ptyStore;
    const normalizedCwd: string = this.cwd.trim();
    if (pty === null || normalizedCwd.length === 0) {
      // Nothing was sent, so the next mount may still run it.
      return;
    }
    this.lastPendingNonce = nonce;
    const named: string = this.initialTerminalId.trim();
    const target: string = named.length > 0 ? named : pty.activeTerminalId();
    const epoch: number = this.lifecycleEpoch;
    const expectedThreadId: string = this.threadId;
    pty.openAndRunCommand(
      this.threadId,
      normalizedCwd,
      target,
      this.pendingScriptCommand,
      `${nonce}`,
      this.worktreePath,
      this.projectRoot,
    )
      .then((started: boolean): void => {
        if (!this.isCurrentContext(epoch, expectedThreadId)) {
          return;
        }
        if (!started) {
          this.localError = 'Could not run the project script.';
        }
        this.syncFromStores();
      })
      .catch((caught: Object): void => {
        if (this.isCurrentContext(epoch, expectedThreadId)) {
          this.localError = formatErrorMessage(caught);
        }
      });
  }

  onPendingScriptChanged(): void {
    this.runPendingScript();
  }

  private isCurrentContext(epoch: number, threadId: string): boolean {
    return this.lifecycleEpoch === epoch && this.threadId === threadId;
  }

  /** Fits the PTY grid to the visible output area, so programs wrap where the screen does. */
  private updateTerminalGrid(width: number, height: number): void {
    // font size is fp; the area and line height are vp, so convert to keep the font scale honest.
    let charWidth: number = TERMINAL_FONT_SIZE * TERMINAL_CHAR_WIDTH_RATIO;
    try {
      const fontVp: number = this.getUIContext().px2vp(
        this.getUIContext().fp2px(TERMINAL_FONT_SIZE),
      );
      if (Number.isFinite(fontVp) && fontVp > 0) {
        charWidth = fontVp * TERMINAL_CHAR_WIDTH_RATIO;
      }
    } catch (_caught) {
      // The default advance still yields a usable grid.
    }
    const usableWidth: number = width - TERMINAL_TEXT_PADDING_X;
    const usableHeight: number = height - TERMINAL_TEXT_PADDING_Y;
    if (usableWidth < charWidth || usableHeight < TERMINAL_LINE_HEIGHT) {
      return;
    }
    const cols: number = Math.max(
      MIN_TERMINAL_COLS,
      Math.min(MAX_TERMINAL_COLS, Math.floor(usableWidth / charWidth)),
    );
    const rows: number = Math.max(
      MIN_TERMINAL_ROWS,
      Math.min(MAX_TERMINAL_ROWS, Math.floor(usableHeight / TERMINAL_LINE_HEIGHT)),
    );
    if (cols === this.measuredCols && rows === this.measuredRows) {
      return;
    }
    this.measuredCols = cols;
    this.measuredRows = rows;
    this.scheduleResize();
  }

  private onShellAreaChanged(area: Area): void {
    const width: number = areaLength(area.width);
    const height: number = areaLength(area.height);
    if (width <= 0 || height <= 0) {
      return;
    }
    this.updateTerminalGrid(width, height);
  }

  private scheduleResize(): void {
    if (this.resizeTimer >= 0) {
      return;
    }
    this.resizeTimer = setTimeout((): void => {
      this.resizeTimer = -1;
      this.flushResize();
    }, RESIZE_DEBOUNCE_MS);
  }

  private flushResize(): void {
    const pty: PtyTerminalStore | null = this.ptyStore;
    if (pty === null || this.measuredCols === 0 || this.measuredRows === 0) {
      return;
    }
    if (pty.status() !== 'running') {
      // syncFromStores resumes this once the shell has started.
      return;
    }
    if (this.measuredCols === this.sentCols && this.measuredRows === this.sentRows) {
      return;
    }
    this.sentCols = this.measuredCols;
    this.sentRows = this.measuredRows;
    void pty.resize(this.measuredCols, this.measuredRows);
  }

  private cancelResize(): void {
    if (this.resizeTimer >= 0) {
      clearTimeout(this.resizeTimer);
      this.resizeTimer = -1;
    }
  }

  private async copyText(text: string, what: string): Promise<void> {
    if (text.length === 0) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.toast(`Copied ${what}`);
    } catch (_caught) {
      this.toast('Could not copy');
    }
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_caught) {
      // A toast is best-effort feedback.
    }
  }

  private subtitleText(): string {
    const status: string = this.mode === 'shell'
      ? this.shellStatus
      : (this.selectedItemId.length > 0 ? commandStatusLabel(this.selectedItemStatus()) : 'Agent commands');
    return this.branchLabel.length > 0 ? `${this.branchLabel} · ${status}` : status;
  }

  /** An ended shell now stays on screen with its history, so its empty state must say so. */
  private emptyShellText(): string {
    if (this.shellError.length > 0) {
      return this.shellError;
    }
    if (this.shellStatus.startsWith('Exited')) {
      return 'Shell exited. Tap Restart for a fresh session.';
    }
    if (this.shellStatus === 'Closed') {
      return 'Shell closed. Open a new terminal from the header menu.';
    }
    if (this.shellStatus === 'Error') {
      return 'Shell failed to start. Check the workspace path, then retry.';
    }
    return 'Shell is ready — type a command below.';
  }

  private selectedItemStatus(): string {
    for (let i: number = 0; i < this.commandItems.length; i++) {
      if (this.commandItems[i].itemId === this.selectedItemId) {
        return this.commandItems[i].status;
      }
    }
    return '';
  }

  private selectedItemLabel(): string {
    for (let i: number = 0; i < this.commandItems.length; i++) {
      if (this.commandItems[i].itemId === this.selectedItemId) {
        return this.commandItems[i].label;
      }
    }
    return '';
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
        Text('Terminal')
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
    }
    .width('100%')
    .height(HEADER_HEIGHT)
    .padding({ left: 12, right: 12 })
    .backgroundColor(IosTheme.SCREEN_BG)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private Segment(label: string, value: string, selected: boolean) {
    Text(label)
      .fontSize(12)
      .fontWeight(selected ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(selected ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
      .layoutWeight(1)
      .height(28)
      .textAlign(TextAlign.Center)
      .borderRadius(7)
      .backgroundColor(selected ? IosTheme.CARD_BG : Color.Transparent)
      .maxLines(1)
      .accessibilityText(label)
      .onClick((): void => {
        this.switchMode(normalizeScreenMode(value));
      });
  }

  @Builder
  private SegmentBar() {
    Row({ space: 2 }) {
      this.Segment('Shell', 'shell', this.mode === 'shell');
      this.Segment('Commands', 'commands', this.mode === 'commands');
    }
    .width('100%')
    .height(32)
    .padding(2)
    .borderRadius(9)
    .backgroundColor(segmentTrackBg())
    .margin({ left: 16, right: 16, bottom: 8 });
  }

  @Builder
  private QuickPill(label: string, action: string) {
    Text(label)
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(TERMINAL_FG)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(10)
      .backgroundColor(TERMINAL_PANEL_BG)
      .maxLines(1)
      .accessibilityText(label)
      .onClick((): void => {
        if (action === 'ctrl-c') {
          this.sendControl(CTRL_C);
          return;
        }
        if (action === 'tab') {
          this.sendControl(TAB);
          return;
        }
        if (action === 'clear') {
          this.clearShell();
          return;
        }
        if (action === 'close') {
          this.confirmCloseSession();
          return;
        }
        this.restartShell();
      });
  }

  private sessionStatusColor(status: PtyTerminalStatus): string {
    switch (status) {
      case 'running':
        return IosTheme.EMERALD;
      case 'starting':
        return IosTheme.AMBER;
      case 'error':
        return '#FCA5A5';
      default:
        return TERMINAL_MUTED;
    }
  }

  @Builder
  private SessionTab(info: PtyTerminalSessionInfo) {
    Row({ space: 5 }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.sessionStatusColor(info.status));
      Text(terminalSessionLabel(info.terminalId))
        .fontSize(11)
        .fontWeight(info.terminalId === this.activeSessionId ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(info.terminalId === this.activeSessionId ? TERMINAL_FG : TERMINAL_MUTED)
        .maxLines(1);
    }
    .height(26)
    .padding({ left: 10, right: 10 })
    .borderRadius(8)
    .backgroundColor(info.terminalId === this.activeSessionId ? TERMINAL_PANEL_BG : Color.Transparent)
    .alignItems(VerticalAlign.Center)
    .accessibilityText(`${terminalSessionLabel(info.terminalId)}, ${statusLabel(info.status, info.exitCode)}`)
    .onClick((): void => {
      this.switchSession(info.terminalId);
    });
  }

  /** The tab strip above the shell: switch sessions, start another, close this one. */
  @Builder
  private SessionTabsBar() {
    Row({ space: 8 }) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(
            this.sessionInfos,
            (info: PtyTerminalSessionInfo) => {
              this.SessionTab(info);
            },
            (info: PtyTerminalSessionInfo): string => `${info.terminalId}|${info.status}|${this.activeSessionId}`,
          );
        }
      }
      .layoutWeight(1)
      .height(34)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start);

      Text('+ New')
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(TERMINAL_FG)
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(10)
        .backgroundColor(TERMINAL_PANEL_BG)
        .maxLines(1)
        .accessibilityText('New terminal')
        .onClick((): void => {
          this.openNewTerminal();
        });

      Row() {
        NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 12, color: TERMINAL_MUTED });
      }
      .width(26)
      .height(26)
      .borderRadius(13)
      .backgroundColor(TERMINAL_PANEL_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Close terminal')
      .onClick((): void => {
        this.confirmCloseSession();
      });
    }
    .width('100%')
    .height(40)
    .padding({ left: 12, right: 12, bottom: 4 })
    .backgroundColor(TERMINAL_BG)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private ShellPanel() {
    Column() {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Scroll(this.shellScroller) {
          if (this.shellOutput.length === 0) {
            Text(this.emptyShellText())
              .fontSize(TERMINAL_FONT_SIZE)
              .fontFamily('monospace')
              .fontColor(TERMINAL_MUTED)
              .padding(12)
              .width('100%');
          } else {
            Text(this.shellOutput)
              .fontSize(TERMINAL_FONT_SIZE)
              .lineHeight(TERMINAL_LINE_HEIGHT)
              .fontFamily('monospace')
              .fontColor(TERMINAL_FG)
              .width('100%')
              .padding({ left: 12, right: 12, top: 10, bottom: 16 })
              .copyOption(CopyOptions.LocalDevice);
          }
        }
        .width('100%')
        .height('100%')
        .align(Alignment.TopStart)
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .onScrollFrameBegin((offset: number, state: ScrollState): OnScrollFrameBeginHandlerResult => {
          if (offset < -2 && state !== ScrollState.Idle) {
            this.isAtBottom = false;
            this.showScrollToBottom = true;
          }
          return { offsetRemain: offset };
        })
        .onReachEnd((): void => {
          this.isAtBottom = true;
          this.showScrollToBottom = false;
        });

        if (this.showScrollToBottom) {
          Row() {
            NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 16, color: TERMINAL_FG });
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(TERMINAL_PANEL_BG)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .margin({ right: 12, bottom: 12 })
          .accessibilityText('Scroll to latest output')
          .onClick((): void => {
            this.isAtBottom = true;
            this.showScrollToBottom = false;
            this.scrollShellToBottomDeferred();
          });
        }
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor(TERMINAL_BG)
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        this.onShellAreaChanged(newArea);
      });

      Row({ space: 8 }) {
        this.QuickPill('Ctrl+C', 'ctrl-c');
        this.QuickPill('Tab', 'tab');
        this.QuickPill('Clear', 'clear');
        this.QuickPill('Restart', 'restart');
        this.QuickPill('Close', 'close');
        Blank();
        if (this.shellOutput.length > 0) {
          Text('Copy')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(TERMINAL_MUTED)
            .padding({ left: 8, right: 8, top: 5, bottom: 5 })
            .borderRadius(10)
            .accessibilityText('Copy terminal output')
            .onClick((): void => {
              this.copyText(this.shellOutput, 'terminal output');
            });
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(TERMINAL_BG)
      .alignItems(VerticalAlign.Center);

      if (this.localError.length > 0) {
        Text(this.localError)
          .fontSize(11)
          .fontColor('#FCA5A5')
          .width('100%')
          .padding({ left: 12, right: 12, bottom: 6 })
          .backgroundColor(TERMINAL_BG);
      }

      Row({ space: 8 }) {
        TextInput({ placeholder: 'Type a command', text: this.draft })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .fontFamily('monospace')
          .fontColor(TERMINAL_FG)
          .placeholderColor(TERMINAL_MUTED)
          .backgroundColor(TERMINAL_PANEL_BG)
          .borderRadius(10)
          .padding({ left: 10, right: 10 })
          .enterKeyType(EnterKeyType.Send)
          .onChange((value: string): void => {
            this.draft = value;
          })
          .onSubmit((): void => {
            this.sendDraft();
          })
          .onFocus((): void => {
            // Keep the prompt above the soft keyboard by pinning scrollback to end.
            this.isAtBottom = true;
            this.showScrollToBottom = false;
            this.scrollShellToBottomDeferred();
          });

        Row() {
          if (this.sending) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(TERMINAL_FG);
          } else {
            NativeIcon({ name: NativeIcons.SEND, glyphSize: 20, color: TERMINAL_FG });
          }
        }
        .width(38)
        .height(38)
        .borderRadius(19)
        .backgroundColor(TERMINAL_PANEL_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Send command')
        .onClick((): void => {
          this.sendDraft();
        });
      }
      .width('100%')
      .height(INPUT_BAR_HEIGHT)
      .padding({ left: 12, right: 12, bottom: 6 })
      .backgroundColor(TERMINAL_BG)
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(TERMINAL_BG);
  }

  @Builder
  private CommandPill(item: TerminalCommandChoice) {
    Column({ space: 2 }) {
      Text(item.label)
        .fontSize(11)
        .fontWeight(this.selectedItemId === item.itemId ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.selectedItemId === item.itemId ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 });
      Text(commandStatusLabel(item.status))
        .fontSize(9)
        .fontColor(this.selectedItemId === item.itemId
          ? IosTheme.PRIMARY_FOREGROUND
          : (item.status === 'failed' ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_MUTED));
    }
    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
    .borderRadius(10)
    .backgroundColor(this.selectedItemId === item.itemId ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(item.label)
    .onClick((): void => {
      this.selectCommand(item.itemId);
    });
  }

  @Builder
  private CommandsPanel() {
    Column() {
      if (this.commandItems.length === 0) {
        Column({ space: 8 }) {
          Text('No commands yet')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND);
          Text('Commands the agent runs in this thread stream here.')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(
              this.commandItems,
              (item: TerminalCommandChoice) => {
                this.CommandPill(item);
              },
              (item: TerminalCommandChoice): string => `${item.itemId}|${item.status}|${this.selectedItemId}`,
            );
          }
          .padding({ left: 16, right: 16, top: 2, bottom: 8 });
        }
        .width('100%')
        .height(52)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .align(Alignment.Start);

        if (this.selectedItemId.length === 0) {
          Column({ space: 8 }) {
            Text('Select a command')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('Its live output appears here while it runs.')
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding(24);
        } else {
          Row({ space: 8 }) {
            Text(this.selectedItemLabel())
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .fontFamily('monospace')
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.commandRunning ? 'Running' : 'Done')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.commandRunning ? IosTheme.PRIMARY : IosTheme.EMERALD)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(8)
              .backgroundColor(this.commandRunning ? IosTheme.ROW_HOVER_BG : IosTheme.SUBTLE_BG);
            Text('Copy')
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.PRIMARY)
              .padding({ left: 8, right: 8, top: 3, bottom: 3 })
              .borderRadius(8)
              .backgroundColor(IosTheme.ROW_HOVER_BG)
              .accessibilityText('Copy command output')
              .onClick((): void => {
                this.copyText(this.commandOutput, 'command output');
              });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 2, bottom: 8 })
          .alignItems(VerticalAlign.Center);

          Stack({ alignContent: Alignment.BottomEnd }) {
            Scroll(this.commandScroller) {
              if (this.commandOutput.length === 0) {
                Text(this.commandRunning ? 'Waiting for output…' : 'This command produced no output.')
                  .fontSize(11)
                  .fontFamily('monospace')
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .padding(12)
                  .width('100%');
              } else {
                Text(this.commandOutput)
                  .fontSize(11)
                  .lineHeight(16)
                  .fontFamily('monospace')
                  .fontColor(IosTheme.FOREGROUND)
                  .width('100%')
                  .padding({ left: 12, right: 12, top: 10, bottom: 16 })
                  .copyOption(CopyOptions.LocalDevice);
              }
            }
            .width('100%')
            .height('100%')
            .align(Alignment.TopStart)
            .scrollable(ScrollDirection.Vertical)
            .scrollBar(BarState.Auto)
            .edgeEffect(EdgeEffect.Spring);
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(IosTheme.CARD_BG)
          .borderRadius(12)
          .margin({ left: 12, right: 12, bottom: 12 });
        }
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  build() {
    Column() {
      this.HeaderBar();
      this.SegmentBar();
      Divider()
        .strokeWidth('1px')
        .color(this.mode === 'shell' ? TERMINAL_BORDER : IosTheme.BORDER_SUBTLE);

      if (this.mode === 'shell') {
        this.SessionTabsBar();
        this.ShellPanel();
      } else {
        this.CommandsPanel();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mode === 'shell' ? TERMINAL_BG : IosTheme.SCREEN_BG);
  }
}
