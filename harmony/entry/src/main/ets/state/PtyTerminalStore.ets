import { util } from '@kit.ArkTS';
import { formatErrorMessage } from '../model/ViewModels';
import { RpcClient, RpcSubscription } from '../rpc/RpcClient';

const METHOD_TERMINAL_ATTACH: string = 'terminal.attach';
const METHOD_TERMINAL_WRITE: string = 'terminal.write';
const METHOD_TERMINAL_RESIZE: string = 'terminal.resize';
const METHOD_TERMINAL_CLEAR: string = 'terminal.clear';
const METHOD_TERMINAL_CLOSE: string = 'terminal.close';

/** contracts terminal.ts parser states; only ground ends a safe replay. */
const SEQUENCE_GROUND: number = 0;
const SEQUENCE_ESCAPE: number = 1;
const SEQUENCE_ESCAPE_INTERMEDIATE: number = 2;
const SEQUENCE_CSI: number = 3;
const SEQUENCE_DCS: number = 4;
const SEQUENCE_SOS_PM_APC: number = 5;
const SEQUENCE_OSC: number = 6;

/** contracts DEFAULT_TERMINAL_ID: the server never allocates terminal ids. */
export const DEFAULT_PTY_TERMINAL_ID: string = 'term-1';
/** Only the tail a phone can display is worth replaying. */
const MAX_HISTORY_BYTES: number = 64 * 1024;
/** The joinable scrollback the view renders, in UTF-16 code units. */
const MAX_OUTPUT_CHARS: number = 64 * 1024;
/** Raw escape-laden buffer kept so a control sequence split across chunks still parses. */
const MAX_RAW_CHARS: number = 64 * 1024;
/** Re-stripping the raw tail is O(n); at most this often per burst of chunks. */
const STRIP_MIN_INTERVAL_MS: number = 32;
/** contracts TERMINAL_WRITE_MAX_LENGTH. */
const TERMINAL_WRITE_MAX_LENGTH: number = 65_536;

interface SnapshotContinuationScan {
  state: number;
  end: number;
  control: string;
  replacementCount: number;
}

interface TerminalContinuation {
  state: number;
  data: string;
}

interface RetainedSnapshotHistory {
  history: string;
  historySequenceState?: number;
}

const historyEncoder: util.TextEncoder = new util.TextEncoder();
// A BOM at a retained boundary is terminal data, not an encoding marker.
const historyDecoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });

// contracts terminal.ts nextTerminalSequenceState: the state machine a cut control sequence
// leaves behind, so a replay can skip its continuation instead of printing it.
function nextTerminalSequenceState(
  state: number,
  unit: number,
  onC1ReturnToGround: ((byte: number, remainingBytes: number) => void) | undefined,
): number {
  if (unit === 0x1b) {
    return SEQUENCE_ESCAPE;
  }
  if (state === SEQUENCE_GROUND || unit === 0x18 || unit === 0x1a) {
    return SEQUENCE_GROUND;
  }
  let mode: number = state & 7;
  if (unit >= 0x80) {
    if (mode === SEQUENCE_OSC) {
      return mode;
    }
    if (unit >= 0xd800 && unit <= 0xdbff) {
      return mode | (unit << 3);
    }
    let codePoint: number = unit;
    if (unit >= 0xdc00 && unit <= 0xdfff) {
      if (state < 8) {
        return mode;
      }
      codePoint = 0x10000 + (((state >> 3) - 0xd800) << 10) + (unit - 0xdc00);
    }
    // Outside ground and OSC the parser reads UTF-8 bytes one at a time, so a continuation
    // byte in 0x80-0x9F acts as a C1 control: most end the sequence, five start another.
    for (let shift: number = codePoint > 0xffff ? 12 : codePoint > 0x7ff ? 6 : 0; shift >= 0; shift -= 6) {
      const byte: number = 0x80 | ((codePoint >> shift) & 0x3f);
      if (byte >= 0xa0) {
        continue;
      }
      if (byte === 0x9d) {
        return SEQUENCE_OSC;
      }
      if (byte === 0x90) {
        mode = SEQUENCE_DCS;
      } else if (byte === 0x9b) {
        mode = SEQUENCE_CSI;
      } else if (byte === 0x98 || byte >= 0x9e) {
        mode = SEQUENCE_SOS_PM_APC;
      } else {
        if (onC1ReturnToGround !== undefined) {
          onC1ReturnToGround(byte, shift / 6);
        }
        return SEQUENCE_GROUND;
      }
    }
    return mode;
  }
  if (mode === SEQUENCE_ESCAPE) {
    if (unit < 0x20 || unit === 0x7f) {
      return mode;
    }
    if (unit < 0x30) {
      return SEQUENCE_ESCAPE_INTERMEDIATE;
    }
    if (unit === 0x5b) {
      return SEQUENCE_CSI;
    }
    if (unit === 0x5d) {
      return SEQUENCE_OSC;
    }
    if (unit === 0x50) {
      return SEQUENCE_DCS;
    }
    return unit === 0x58 || unit === 0x5e || unit === 0x5f ? SEQUENCE_SOS_PM_APC : SEQUENCE_GROUND;
  }
  if (mode === SEQUENCE_ESCAPE_INTERMEDIATE) {
    return unit >= 0x30 && unit !== 0x7f ? SEQUENCE_GROUND : mode;
  }
  if (mode === SEQUENCE_CSI) {
    return unit >= 0x40 && unit !== 0x7f ? SEQUENCE_GROUND : mode;
  }
  if (mode === SEQUENCE_OSC) {
    return unit === 0x07 ? SEQUENCE_GROUND : mode;
  }
  return mode;
}

/** The parser state after `text.slice(start, end)`, for a terminal that entered it in `state`. */
function terminalSequenceStateAfter(
  state: number,
  text: string,
  start: number = 0,
  end: number = text.length,
): number {
  if (end <= start) {
    return state;
  }
  // ESC enters the escape state from every state, so only what follows the last one matters.
  const escape: number = text.lastIndexOf('\u001b', end - 1);
  let index: number = start;
  if (escape >= start) {
    state = SEQUENCE_ESCAPE;
    index = escape + 1;
  }
  while (index < end && state !== SEQUENCE_GROUND) {
    state = nextTerminalSequenceState(state, text.charCodeAt(index), undefined);
    index++;
  }
  return state;
}

/** Where in `text` a terminal that entered it in `state` is first back in ground state. */
function terminalSequenceEnd(state: number, text: string): number {
  let index: number = 0;
  while (state !== SEQUENCE_GROUND && index < text.length) {
    state = nextTerminalSequenceState(state, text.charCodeAt(index), undefined);
    index++;
  }
  return index;
}

function scanSnapshotContinuation(state: number, data: string, limit: number): SnapshotContinuationScan {
  let control: string = '';
  let replacementCount: number = 0;
  const replayC1 = (byte: number, remainingBytes: number): void => {
    // Replay IND, NEL, HTS and RI from ground. Any bytes parsed after the control
    // are now stray UTF-8 continuation bytes.
    if (byte === 0x84 || byte === 0x85 || byte === 0x88 || byte === 0x8d) {
      control = '\u001b' + String.fromCharCode(byte - 0x40);
    }
    replacementCount = remainingBytes;
  };
  let end: number = 0;
  while (state !== SEQUENCE_GROUND && end < limit) {
    state = nextTerminalSequenceState(state, data.charCodeAt(end), replayC1);
    end++;
  }
  return { state: state, end: end, control: control, replacementCount: replacementCount };
}

/** Skip the continuation of an omitted snapshot prefix, retaining any new escape sequence. */
function skipTerminalSnapshotContinuation(state: number, data: string): TerminalContinuation {
  if (data.length === 0) {
    return { state: state, data: data };
  }
  if (state === SEQUENCE_ESCAPE) {
    return {
      state: SEQUENCE_GROUND,
      data: data.charAt(0) === '\\' ? data.substring(1) : '\u001b' + data,
    };
  }
  const escape: number = data.indexOf('\u001b');
  const scan: SnapshotContinuationScan =
    scanSnapshotContinuation(state, data, escape < 0 ? data.length : escape);
  if (scan.state === SEQUENCE_GROUND || scan.end === data.length) {
    let skipped: string = scan.control;
    for (let i: number = 0; i < scan.replacementCount; i++) {
      skipped += '\ufffd';
    }
    return { state: scan.state, data: skipped + data.substring(scan.end) };
  }
  // Hold a final ESC until we know whether it starts a new sequence or completes ST.
  if (scan.end + 1 === data.length) {
    return { state: SEQUENCE_ESCAPE, data: '' };
  }
  return {
    state: SEQUENCE_GROUND,
    data: data.substring(data.charAt(scan.end + 1) === '\\' ? scan.end + 2 : scan.end),
  };
}

/**
 * The final `maxBytes` of UTF-8 a client retains, starting at a code point boundary and
 * outside any control sequence the cut went through. contracts retainedTerminalHistory.
 */
function retainedTerminalHistory(history: string, maxBytes: number): string {
  if (history.length === 0 || maxBytes <= 0) {
    return '';
  }
  const encoded: Uint8Array = historyEncoder.encodeInto(history);
  if (encoded.length <= maxBytes) {
    return history;
  }

  let start: number = encoded.length - maxBytes;
  while (start < encoded.length) {
    const byte: number = encoded[start];
    if ((byte & 0xc0) !== 0x80) {
      break;
    }
    start++;
  }

  const retained: string = historyDecoder.decodeWithStream(encoded.subarray(start), { stream: false });
  const state: number = terminalSequenceStateAfter(
    SEQUENCE_GROUND,
    history,
    0,
    history.length - retained.length,
  );
  const scan: SnapshotContinuationScan = scanSnapshotContinuation(state, retained, retained.length);
  const tail: string = retained.substring(scan.end);
  if (scan.replacementCount === 0) {
    return scan.control + tail;
  }
  // A replacement glyph takes three bytes, so keep only as many as fit beside the control and tail.
  const tailBytes: number = tail.length > 0 ? historyEncoder.encodeInto(tail).length : 0;
  const available: number = maxBytes - tailBytes - scan.control.length;
  if (available < 3) {
    return scan.control + tail;
  }
  const replacements: number = Math.min(scan.replacementCount, Math.floor(available / 3));
  let prefix: string = scan.control;
  for (let i: number = 0; i < replacements; i++) {
    prefix += '\ufffd';
  }
  return prefix + tail;
}

/** contracts retainTerminalSnapshotHistory: keep a whole open prefix, or its parser state. */
function retainTerminalSnapshotHistory(history: string, maxBytes: number): RetainedSnapshotHistory {
  const retained: string = retainedTerminalHistory(history, maxBytes);
  if (retained.length > 0) {
    return { history: retained };
  }
  // The last ESC starts a sequence independently of the discarded prefix.
  const start: number = history.lastIndexOf('\u001b');
  if (start < 0) {
    return { history: retained };
  }
  const state: number = terminalSequenceStateAfter(SEQUENCE_GROUND, history, start);
  if (state === SEQUENCE_GROUND) {
    return { history: retained };
  }
  const pending: string = history.substring(start);
  if (historyEncoder.encodeInto(pending).length <= maxBytes) {
    return { history: pending };
  }
  return { history: '', historySequenceState: state };
}

/**
 * contracts TerminalSessionStatus plus the two states a client observes and the
 * schema does not name: nothing attached yet, and a session the server closed.
 */
export type PtyTerminalStatus = 'idle' | 'starting' | 'running' | 'exited' | 'error' | 'closed';

export interface PtyTerminalSnapshot {
  status: PtyTerminalStatus;
  cwd: string;
  label: string;
  pid: number;
  exitCode: number;
  error: string;
}

/** packages/shared projectScripts `projectScriptRuntimeEnv`: exports project root and worktree path. */
export function buildTerminalEnv(
  cwd: string,
  projectRoot?: string,
  worktreePath?: string,
): Record<string, string> {
  const normalizedRoot: string = projectRoot !== undefined && projectRoot.trim().length > 0
    ? projectRoot.trim()
    : cwd.trim();
  const env: Record<string, string> = {};
  if (normalizedRoot.length > 0) {
    env['T3CODE_PROJECT_ROOT'] = normalizedRoot;
  }
  if (worktreePath !== undefined && worktreePath.trim().length > 0) {
    env['T3CODE_WORKTREE_PATH'] = worktreePath.trim();
  }
  return env;
}

interface TerminalAttachPayload {
  threadId: string;
  terminalId: string;
  cwd: string;
  worktreePath?: string;
  cols?: number;
  rows?: number;
  env?: Record<string, string>;
  restartIfNotRunning: boolean;
  maxHistoryBytes: number;
  /** Ask the server for the parser state an omitted snapshot prefix left open. */
  supportsSnapshotSequenceState: boolean;
}

interface TerminalSessionPayload {
  threadId: string;
  terminalId: string;
}

interface TerminalWritePayload {
  threadId: string;
  terminalId: string;
  data: string;
}

interface TerminalResizePayload {
  threadId: string;
  terminalId: string;
  cols: number;
  rows: number;
}

interface TerminalClosePayload {
  threadId: string;
  terminalId: string;
  deleteHistory: boolean;
}

interface ChunkBatchWrapper {
  values?: object[];
  items?: object[];
}

interface RawTerminalSessionSnapshot {
  cwd?: string;
  status?: string;
  pid?: number | null;
  exitCode?: number | null;
  error?: string;
  label?: string;
  /** contracts TerminalSessionSnapshot.history: the replayable scrollback the server kept. */
  history?: string;
  /** Parser state of an unfinished prefix omitted after `history`. */
  historySequenceState?: number;
}

interface RawTerminalEvent {
  type?: string;
  data?: string;
  text?: string;
  message?: string;
  exitCode?: number | null;
  sequence?: number;
  snapshot?: RawTerminalSessionSnapshot;
  pendingControlSequence?: string;
}

function unwrapEventValues(chunk: object): object[] {
  const wrapper: ChunkBatchWrapper = chunk as ChunkBatchWrapper;
  if (Array.isArray(wrapper.values)) {
    return wrapper.values;
  }
  if (Array.isArray(wrapper.items)) {
    return wrapper.items;
  }
  return [chunk];
}

function asStatus(value: string | undefined): PtyTerminalStatus | null {
  switch (value) {
    case 'starting':
      return 'starting';
    case 'running':
      return 'running';
    case 'exited':
      return 'exited';
    case 'error':
      return 'error';
    case 'closed':
      return 'closed';
    case 'idle':
      return 'idle';
    default:
      return null;
  }
}

/** contracts terminal.cols/rows bounds, so a measured screen never sends an invalid grid. */
function clampInt(value: number, minimum: number, maximum: number): number {
  if (!Number.isFinite(value)) {
    return minimum;
  }
  return Math.max(minimum, Math.min(maximum, Math.floor(value)));
}

/** Display width of one UTF-16 unit; only CJK/fullwidth ranges need two cells. */
function characterWidth(code: number): number {
  if (code >= 0x1100 && code <= 0x115f) {
    return 2;
  }
  if (code >= 0x2e80 && code <= 0xa4cf) {
    return 2;
  }
  if (code >= 0xac00 && code <= 0xd7a3) {
    return 2;
  }
  if (code >= 0xf900 && code <= 0xfaff) {
    return 2;
  }
  if (code >= 0xfe30 && code <= 0xfe4f) {
    return 2;
  }
  if (code >= 0xff00 && code <= 0xff60) {
    return 2;
  }
  if (code >= 0xffe0 && code <= 0xffe6) {
    return 2;
  }
  return 1;
}

function skipCsi(text: string, start: number): number {
  let index: number = start;
  while (index < text.length) {
    const code: number = text.charCodeAt(index);
    index++;
    // A final byte ends the parameter/control string.
    if (code >= 0x40 && code <= 0x7e) {
      return index;
    }
  }
  return index;
}

function skipOsc(text: string, start: number): number {
  let index: number = start;
  while (index < text.length) {
    const code: number = text.charCodeAt(index);
    if (code === 0x07) {
      return index + 1;
    }
    if (code === 0x1b && index + 1 < text.length && text.charCodeAt(index + 1) === 0x5c) {
      return index + 2;
    }
    index++;
  }
  return index;
}

function skipControlString(text: string, start: number): number {
  let index: number = start;
  while (index < text.length) {
    if (text.charCodeAt(index) === 0x1b && index + 1 < text.length && text.charCodeAt(index + 1) === 0x5c) {
      return index + 2;
    }
    index++;
  }
  return index;
}

function skipEscape(text: string, start: number): number {
  const next: number = start + 1;
  if (next >= text.length) {
    return text.length;
  }
  const code: number = text.charCodeAt(next);
  if (code === 0x5b) {
    return skipCsi(text, next + 1);
  }
  if (code === 0x5d) {
    return skipOsc(text, next + 1);
  }
  if (code === 0x50 || code === 0x58 || code === 0x5e || code === 0x5f) {
    return skipControlString(text, next + 1);
  }
  return next + 1;
}

/**
 * Renders terminal output as plain text: CSI / OSC / DCS sequences are dropped and
 * carriage returns overwrite the current line the way a terminal cursor would.
 *
 * The whole buffer is stripped on every call, so a sequence split across two chunks
 * still parses once its remainder arrives.
 */
export function stripAnsiSequences(text: string): string {
  if (text.length === 0) {
    return '';
  }
  const finished: string[] = [];
  let line: string[] = [];
  let column: number = 0;
  let index: number = 0;

  while (index < text.length) {
    const code: number = text.charCodeAt(index);

    if (code === 0x1b) {
      index = skipEscape(text, index);
      continue;
    }
    if (code === 0x9b) {
      index = skipCsi(text, index + 1);
      continue;
    }
    if (code === 0x9d) {
      index = skipOsc(text, index + 1);
      continue;
    }
    if (code === 0x90 || code === 0x98 || code === 0x9e || code === 0x9f) {
      index = skipControlString(text, index + 1);
      continue;
    }
    if (code === 0x0a) {
      finished.push(line.join(''));
      line = [];
      column = 0;
      index++;
      continue;
    }
    if (code === 0x0d) {
      if (index + 1 < text.length && text.charCodeAt(index + 1) === 0x0a) {
        finished.push(line.join(''));
        line = [];
        column = 0;
        index += 2;
        continue;
      }
      column = 0;
      index++;
      continue;
    }
    if (code === 0x08) {
      if (column > 0) {
        column--;
      }
      index++;
      continue;
    }
    if (code === 0x09) {
      const nextTabStop: number = (Math.floor(column / 8) + 1) * 8;
      while (line.length < nextTabStop) {
        line.push(' ');
      }
      column = nextTabStop;
      index++;
      continue;
    }
    if (code < 0x20) {
      // BEL and the rest of C0 carry no glyph.
      index++;
      continue;
    }

    const width: number = characterWidth(code);
    while (line.length < column) {
      line.push(' ');
    }
    line[column] = text.charAt(index);
    if (width === 2) {
      line[column + 1] = '';
    }
    column += width;
    index++;
  }
  finished.push(line.join(''));
  return finished.join('\n');
}

/**
 * One attached PTY: its subscription, replay buffer and last known state. The wrapper below
 * keeps one per `terminalId`; nothing outside this file sees this class.
 */
class PtyTerminalSession {
  private readonly client: RpcClient;
  private subscription: RpcSubscription<object> | null = null;
  private readonly changeHandlers: Array<() => void> = [];

  private threadIdValue: string = '';
  private terminalIdValue: string = DEFAULT_PTY_TERMINAL_ID;
  private cwdValue: string = '';
  private labelValue: string = '';
  private statusValue: PtyTerminalStatus = 'idle';
  private exitCodeValue: number = -1;
  private pidValue: number = 0;
  private errorValue: string = '';
  private lastSequence: number = -1;
  private rawBuffer: string = '';
  private strippedOutput: string = '';
  private strippedDirty: boolean = false;
  private lastStripAtMs: number = 0;
  private flushTimer: number = -1;
  /** Parser state of a snapshot prefix the server omitted; live output continues it. */
  private snapshotContinuationState: number = SEQUENCE_GROUND;
  private restartPending: boolean = false;
  /** Bumped by every attach/detach so a slow restart does not reattach after the screen left. */
  private lifecycleGeneration: number = 0;

  constructor(client: RpcClient, terminalId: string = DEFAULT_PTY_TERMINAL_ID) {
    this.client = client;
    this.terminalIdValue = terminalId;
  }

  /**
   * Subscribes to `terminal.attach`. A stopped shell is only restarted when the caller asks
   * for it (the explicit Restart action); re-entry attaches to whatever state the server kept
   * and replays its history. Calling it again replaces the previous attachment.
   */
  attach(
    threadId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    restartIfNotRunning: boolean = false,
    projectRoot?: string,
  ): void {
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    if (normalizedThreadId.length === 0 || normalizedCwd.length === 0) {
      this.statusValue = 'error';
      this.errorValue = 'This thread has no workspace folder to open a shell in.';
      this.emitChange();
      return;
    }

    this.interruptSubscription();
    this.lifecycleGeneration++;
    this.threadIdValue = normalizedThreadId;
    this.cwdValue = normalizedCwd;
    this.statusValue = 'starting';
    this.exitCodeValue = -1;
    this.pidValue = 0;
    this.errorValue = '';
    this.lastSequence = -1;
    this.rawBuffer = '';
    this.strippedOutput = '';
    this.strippedDirty = false;
    this.snapshotContinuationState = SEQUENCE_GROUND;
    this.cancelFlush();
    this.emitChange();

    const payload: TerminalAttachPayload = {
      threadId: normalizedThreadId,
      terminalId: this.terminalIdValue,
      cwd: normalizedCwd,
      restartIfNotRunning: restartIfNotRunning,
      maxHistoryBytes: MAX_HISTORY_BYTES,
      supportsSnapshotSequenceState: true,
    };
    if (worktreePath !== undefined && worktreePath.trim().length > 0) {
      payload.worktreePath = worktreePath.trim();
    }
    if (cols !== undefined && cols > 0) {
      payload.cols = cols;
    }
    if (rows !== undefined && rows > 0) {
      payload.rows = rows;
    }
    const env: Record<string, string> = buildTerminalEnv(normalizedCwd, projectRoot, worktreePath);
    if (env['T3CODE_PROJECT_ROOT'] !== undefined || env['T3CODE_WORKTREE_PATH'] !== undefined) {
      payload.env = env;
    }

    const sub: RpcSubscription<object> | null = this.trySubscribe(payload);
    if (sub === null) {
      return;
    }
    this.subscription = sub;

    sub.onChunk((chunk: object): void => {
      if (this.subscription !== sub) {
        return;
      }
      const values: object[] = unwrapEventValues(chunk);
      let changed: boolean = false;
      for (let i: number = 0; i < values.length; i++) {
        const value: object = values[i];
        if (value !== null && typeof value === 'object') {
          if (this.applyEvent(value as RawTerminalEvent)) {
            changed = true;
          }
        }
      }
      if (changed) {
        this.emitChange();
      }
    });

    sub.done
      .then((): void => {
        if (this.subscription !== sub) {
          return;
        }
        this.subscription = null;
        if (this.statusValue === 'starting' || this.statusValue === 'running') {
          this.statusValue = 'closed';
          this.emitChange();
        }
      })
      .catch((caught: Object): void => {
        if (this.subscription !== sub) {
          return;
        }
        this.subscription = null;
        // A failed attach (missing cwd, no operate scope) surfaces here, not as an event.
        this.errorValue = formatErrorMessage(caught);
        this.statusValue = 'error';
        this.emitChange();
      });
  }

  /** contracts `terminal.write`; long input is split so a paste still fits the schema. */
  async write(data: string): Promise<boolean> {
    if (data.length === 0 || this.threadIdValue.length === 0) {
      return false;
    }
    let start: number = 0;
    while (start < data.length) {
      let end: number = Math.min(start + TERMINAL_WRITE_MAX_LENGTH, data.length);
      const last: number = data.charCodeAt(end - 1);
      if (end < data.length && last >= 0xd800 && last <= 0xdbff) {
        end -= 1;
      }
      const payload: TerminalWritePayload = {
        threadId: this.threadIdValue,
        terminalId: this.terminalIdValue,
        data: data.substring(start, end),
      };
      try {
        await this.client.request(METHOD_TERMINAL_WRITE, payload);
      } catch (caught) {
        this.errorValue = formatErrorMessage(caught as Object);
        this.emitChange();
        return false;
      }
      start = end;
    }
    return true;
  }

  async resize(cols: number, rows: number): Promise<boolean> {
    if (this.threadIdValue.length === 0 || cols < 1 || rows < 1) {
      return false;
    }
    const payload: TerminalResizePayload = {
      threadId: this.threadIdValue,
      terminalId: this.terminalIdValue,
      cols: clampInt(cols, 1, 1000),
      rows: clampInt(rows, 1, 500),
    };
    try {
      await this.client.request(METHOD_TERMINAL_RESIZE, payload);
      return true;
    } catch (caught) {
      // A shell that exited while the screen was measuring is not an error worth showing.
      if (this.statusValue === 'running' || this.statusValue === 'starting') {
        this.errorValue = formatErrorMessage(caught as Object);
        this.emitChange();
      }
      return false;
    }
  }

  /** contracts `terminal.clear`: the server drops its history and echoes `cleared`. */
  async clear(): Promise<boolean> {
    if (this.threadIdValue.length === 0) {
      return false;
    }
    const payload: TerminalSessionPayload = {
      threadId: this.threadIdValue,
      terminalId: this.terminalIdValue,
    };
    try {
      await this.client.request(METHOD_TERMINAL_CLEAR, payload);
      this.rawBuffer = '';
      this.strippedOutput = '';
      this.strippedDirty = false;
      this.emitChange();
      return true;
    } catch (caught) {
      this.errorValue = formatErrorMessage(caught as Object);
      this.emitChange();
      return false;
    }
  }

  /** contracts `terminal.close`: stops the process and deletes its history. */
  async close(): Promise<boolean> {
    return this.stopSession(true);
  }

  /**
   * Restarts the shell only when the user asks for it: stop without deleting the history the
   * server persists, then attach with the restart flag so the new shell inherits it.
   */
  async restart(
    threadId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    projectRoot?: string,
  ): Promise<boolean> {
    if (this.restartPending) {
      return false;
    }
    this.restartPending = true;
    try {
      const generation: number = this.lifecycleGeneration;
      if (!(await this.stopSession(false))) {
        return false;
      }
      if (this.lifecycleGeneration !== generation) {
        // The screen closed or attached elsewhere while the old shell was stopping.
        return false;
      }
      this.attach(threadId, cwd, worktreePath, cols, rows, true, projectRoot);
      return true;
    } finally {
      this.restartPending = false;
    }
  }

  private async stopSession(deleteHistory: boolean): Promise<boolean> {
    if (this.threadIdValue.length === 0) {
      return false;
    }
    // A close that outlives this attachment must not report onto the session that replaced it.
    const generation: number = this.lifecycleGeneration;
    const threadId: string = this.threadIdValue;
    const terminalId: string = this.terminalIdValue;
    const payload: TerminalClosePayload = {
      threadId: threadId,
      terminalId: terminalId,
      deleteHistory: deleteHistory,
    };
    try {
      await this.client.request(METHOD_TERMINAL_CLOSE, payload);
      if (!this.isCurrentSession(generation, threadId, terminalId)) {
        // The server closed the old terminal, but this store no longer shows it.
        return false;
      }
      this.rawBuffer = '';
      this.strippedOutput = '';
      this.strippedDirty = false;
      this.snapshotContinuationState = SEQUENCE_GROUND;
      this.statusValue = 'closed';
      this.emitChange();
      return true;
    } catch (caught) {
      if (!this.isCurrentSession(generation, threadId, terminalId)) {
        return false;
      }
      this.errorValue = formatErrorMessage(caught as Object);
      this.emitChange();
      return false;
    }
  }

  /** Whether an awaited command still belongs to the attachment this store shows. */
  private isCurrentSession(generation: number, threadId: string, terminalId: string): boolean {
    return this.lifecycleGeneration === generation
      && this.threadIdValue === threadId
      && this.terminalIdValue === terminalId;
  }

  /** Drops the attachment without stopping the shell, for a page going away. */
  detach(): void {
    this.lifecycleGeneration++;
    this.cancelFlush();
    this.interruptSubscription();
  }

  outputText(): string {
    if (!this.strippedDirty) {
      return this.strippedOutput;
    }
    const now: number = Date.now();
    if (now - this.lastStripAtMs < STRIP_MIN_INTERVAL_MS) {
      // A burst of chunks: render the previous tail now and the final one on the timer.
      this.scheduleFlush();
      return this.strippedOutput;
    }
    return this.recomputeOutput(now);
  }

  status(): PtyTerminalStatus {
    return this.statusValue;
  }

  /** -1 when the shell has not exited. */
  exitCode(): number {
    return this.exitCodeValue;
  }

  error(): string {
    return this.errorValue;
  }

  cwd(): string {
    return this.cwdValue;
  }

  snapshot(): PtyTerminalSnapshot {
    return {
      status: this.statusValue,
      cwd: this.cwdValue,
      label: this.labelValue,
      pid: this.pidValue,
      exitCode: this.exitCodeValue,
      error: this.errorValue,
    };
  }

  onChange(handler: () => void): void {
    if (this.changeHandlers.indexOf(handler) < 0) {
      this.changeHandlers.push(handler);
    }
  }

  removeChangeHandler(handler: () => void): void {
    const index: number = this.changeHandlers.indexOf(handler);
    if (index >= 0) {
      this.changeHandlers.splice(index, 1);
    }
  }

  private recomputeOutput(now: number): string {
    this.strippedDirty = false;
    this.lastStripAtMs = now;
    let text: string = stripAnsiSequences(this.rawBuffer);
    if (text.length > MAX_OUTPUT_CHARS) {
      const cut: number = text.length - MAX_OUTPUT_CHARS;
      const newline: number = text.indexOf('\n', cut);
      text = text.substring(newline >= 0 ? newline + 1 : cut);
    }
    this.strippedOutput = text;
    return text;
  }

  private scheduleFlush(): void {
    if (this.flushTimer >= 0) {
      return;
    }
    this.flushTimer = setTimeout((): void => {
      this.flushTimer = -1;
      if (this.strippedDirty) {
        this.recomputeOutput(Date.now());
        this.emitChange();
      }
    }, STRIP_MIN_INTERVAL_MS);
  }

  private cancelFlush(): void {
    if (this.flushTimer >= 0) {
      clearTimeout(this.flushTimer);
      this.flushTimer = -1;
    }
  }

  private trySubscribe(payload: TerminalAttachPayload): RpcSubscription<object> | null {
    try {
      return this.client.subscribe<object>(METHOD_TERMINAL_ATTACH, payload);
    } catch (caught) {
      this.statusValue = 'error';
      this.errorValue = formatErrorMessage(caught as Object);
      this.emitChange();
      return null;
    }
  }

  private interruptSubscription(): void {
    const sub: RpcSubscription<object> | null = this.subscription;
    if (sub === null) {
      return;
    }
    this.subscription = null;
    sub.interrupt();
  }

  private applyEvent(raw: RawTerminalEvent): boolean {
    const sequence: number | undefined = raw.sequence;
    if (typeof sequence === 'number' && Number.isFinite(sequence)) {
      if (sequence <= this.lastSequence) {
        return false;
      }
      this.lastSequence = sequence;
    }
    const type: string = typeof raw.type === 'string' ? raw.type : '';
    switch (type) {
      case 'snapshot':
      case 'started':
      case 'restarted':
        return this.applySnapshot(raw.snapshot);
      case 'output':
      case 'data':
        return this.appendOutput(this.readEventText(raw));
      case 'exited':
      case 'exit': {
        const code: number | null = typeof raw.exitCode === 'number' ? raw.exitCode : null;
        this.statusValue = 'exited';
        this.exitCodeValue = code === null ? -1 : code;
        return true;
      }
      case 'closed':
        this.statusValue = 'closed';
        return true;
      case 'cleared': {
        this.rawBuffer = '';
        this.strippedDirty = true;
        // History ended inside a control sequence; the next output completes it.
        const pending: string = typeof raw.pendingControlSequence === 'string'
          ? raw.pendingControlSequence
          : '';
        this.snapshotContinuationState = pending.length > 0
          ? terminalSequenceStateAfter(SEQUENCE_GROUND, pending)
          : SEQUENCE_GROUND;
        return true;
      }
      case 'error':
        this.statusValue = 'error';
        this.errorValue = typeof raw.message === 'string' && raw.message.length > 0
          ? raw.message
          : 'The terminal failed.';
        return true;
      default:
        return false;
    }
  }

  /** Older servers send `text`; the contract field is `data`. */
  private readEventText(raw: RawTerminalEvent): string {
    if (typeof raw.data === 'string') {
      return raw.data;
    }
    return typeof raw.text === 'string' ? raw.text : '';
  }

  private applySnapshot(raw: RawTerminalSessionSnapshot | undefined): boolean {
    if (raw === undefined) {
      return false;
    }
    const nextStatus: PtyTerminalStatus | null = asStatus(raw.status);
    if (nextStatus !== null) {
      this.statusValue = nextStatus;
    } else if (this.statusValue === 'starting' || this.statusValue === 'idle') {
      this.statusValue = 'running';
    }
    if (typeof raw.cwd === 'string' && raw.cwd.length > 0) {
      this.cwdValue = raw.cwd;
    }
    if (typeof raw.label === 'string') {
      this.labelValue = raw.label;
    }
    if (typeof raw.pid === 'number' && raw.pid > 0) {
      this.pidValue = raw.pid;
    }
    this.exitCodeValue = typeof raw.exitCode === 'number' ? raw.exitCode : -1;
    this.errorValue = typeof raw.error === 'string' ? raw.error : '';
    // The snapshot's history is authoritative for both ways in: a reattach restores the
    // scrollback the server kept, while a restart's snapshot carries the history it cleared.
    const history: string = typeof raw.history === 'string' ? raw.history : '';
    const historySequenceState: number =
      typeof raw.historySequenceState === 'number' ? raw.historySequenceState : -1;
    this.resetOutput(history, historySequenceState);
    return true;
  }

  /** Replaces the replay buffer with a snapshot's retained history, never a cut sequence. */
  private resetOutput(history: string, historySequenceState: number): void {
    const retained: RetainedSnapshotHistory = retainTerminalSnapshotHistory(history, MAX_HISTORY_BYTES);
    this.rawBuffer = retained.history;
    const retainedState: number = retained.historySequenceState === undefined
      ? SEQUENCE_GROUND
      : retained.historySequenceState;
    this.snapshotContinuationState = historySequenceState >= 0 ? historySequenceState : retainedState;
    this.trimRawBuffer();
    this.strippedOutput = '';
    this.strippedDirty = true;
    this.lastStripAtMs = 0;
  }

  /**
   * Keeps the buffer bounded without starting it on a surrogate half or inside a control
   * sequence, whose remaining bytes would otherwise render as text.
   */
  private trimRawBuffer(): void {
    if (this.rawBuffer.length <= MAX_RAW_CHARS) {
      return;
    }
    let cut: number = this.rawBuffer.length - MAX_RAW_CHARS;
    const newline: number = this.rawBuffer.indexOf('\n', cut);
    if (newline >= 0) {
      cut = newline + 1;
    }
    while (cut < this.rawBuffer.length) {
      const code: number = this.rawBuffer.charCodeAt(cut);
      if (code < 0xdc00 || code > 0xdfff) {
        break;
      }
      cut++;
    }
    const state: number = terminalSequenceStateAfter(SEQUENCE_GROUND, this.rawBuffer, 0, cut);
    if (state !== SEQUENCE_GROUND) {
      const tail: string = this.rawBuffer.substring(cut);
      const end: number = terminalSequenceEnd(state, tail);
      cut += end;
      // The buffer ended inside a sequence; its continuation arrives with the next chunk.
      if (cut >= this.rawBuffer.length) {
        this.snapshotContinuationState = terminalSequenceStateAfter(state, tail, 0, end);
      }
    }
    this.rawBuffer = this.rawBuffer.substring(cut);
  }

  private appendOutput(data: string): boolean {
    if (data.length === 0) {
      return false;
    }
    let becameRunning: boolean = false;
    if (this.statusValue === 'starting' || this.statusValue === 'idle') {
      this.statusValue = 'running';
      becameRunning = true;
    }
    let text: string = data;
    if (this.snapshotContinuationState !== SEQUENCE_GROUND) {
      const continuation: TerminalContinuation =
        skipTerminalSnapshotContinuation(this.snapshotContinuationState, text);
      this.snapshotContinuationState = continuation.state;
      text = continuation.data;
      if (text.length === 0) {
        return becameRunning;
      }
    }
    this.rawBuffer += text;
    this.trimRawBuffer();
    this.strippedDirty = true;
    return true;
  }

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      try {
        this.changeHandlers[i]();
      } catch (_caught) {
        // A failing UI callback must not stop stream processing.
      }
    }
  }
}

/** What the terminal menu shows for one open session; mirrors apps/mobile `TerminalMenuSession`. */
export interface PtyTerminalSessionInfo {
  terminalId: string;
  status: PtyTerminalStatus;
  cwd: string;
  label: string;
  pid: number;
  exitCode: number;
  error: string;
}

/** Hand-made ids sort after the numbered ones. */
const UNNUMBERED_TERMINAL_RANK: number = 1000000000;

/** The digits of a `term-N` / `terminal-N` id; empty for an id the app did not allocate. */
function terminalIdDigits(terminalId: string): string {
  const lower: string = terminalId.toLowerCase();
  let body: string = '';
  if (lower.startsWith('terminal-')) {
    body = lower.substring('terminal-'.length);
  } else if (lower.startsWith('term-')) {
    body = lower.substring('term-'.length);
  } else {
    return '';
  }
  let digits: string = '';
  for (let i: number = 0; i < body.length; i++) {
    const code: number = body.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      break;
    }
    digits += body.charAt(i);
  }
  return digits;
}

/** contracts nextTerminalId: the first number no open session uses. */
function nextPtyTerminalId(existing: string[]): string {
  const used: string[] = [];
  for (let i: number = 0; i < existing.length; i++) {
    const digits: string = terminalIdDigits(existing[i]);
    if (digits.length > 0) {
      used.push(digits);
    }
  }
  let index: number = 1;
  while (used.indexOf(String(index)) >= 0) {
    index++;
  }
  return `term-${index}`;
}

function ptyTerminalNumber(terminalId: string): number {
  const digits: string = terminalIdDigits(terminalId);
  if (digits.length === 0) {
    return UNNUMBERED_TERMINAL_RANK;
  }
  const parsed: number = Number(digits);
  return Number.isFinite(parsed) ? parsed : UNNUMBERED_TERMINAL_RANK;
}

/** One session the store keeps for the current thread, plus the terminal id it lives under. */
class PtyTerminalSessionEntry {
  readonly terminalId: string;
  readonly session: PtyTerminalSession;
  cwd: string = '';
  worktreePath: string = '';
  projectRoot: string = '';
  /** Whether `session` currently holds a live `terminal.attach` subscription. */
  attached: boolean = false;
  /** A script command waiting for the shell, already ending in a newline. */
  pendingCommand: string = '';
  pendingRunKey: string = '';
  writeInFlight: boolean = false;
  /** Run keys already written, so a remount or reattach never types the command twice. */
  readonly writtenRunKeys: string[] = [];

  constructor(terminalId: string, session: PtyTerminalSession) {
    this.terminalId = terminalId;
    this.session = session;
  }
}

/**
 * The thread's terminals. Every `terminalId` the user opened gets its own attachment, so
 * several shells run side by side and switching only changes which one the screen shows.
 *
 * The single-session methods (`attach`, `write`, `outputText`, …) act on the active session
 * and keep the original call sites working; the `*Session` methods reach the other ones.
 */
export class PtyTerminalStore {
  private readonly client: RpcClient;
  private readonly changeHandlers: Array<() => void> = [];
  private readonly sessionsById: Map<string, PtyTerminalSessionEntry> = new Map();
  private threadIdValue: string = '';
  private activeTerminalIdValue: string = DEFAULT_PTY_TERMINAL_ID;
  /** A rejected attach that never reached a session, so an error survives an empty id. */
  private setupError: string = '';

  constructor(client: RpcClient) {
    this.client = client;
  }

  /**
   * Attaches the thread's active session. A stopped shell is only restarted when the caller
   * asks for it (the explicit Restart action); re-entry attaches to whatever state the server
   * kept and replays its history.
   */
  attach(
    threadId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    restartIfNotRunning: boolean = false,
    projectRoot?: string,
  ): void {
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    if (normalizedThreadId.length === 0 || normalizedCwd.length === 0) {
      this.setupError = 'This thread has no workspace folder to open a shell in.';
      this.emitChange();
      return;
    }
    this.prepareThread(normalizedThreadId);
    const entry: PtyTerminalSessionEntry = this.ensureEntry(this.activeTerminalIdValue);
    this.attachEntry(entry, normalizedCwd, worktreePath, cols, rows, restartIfNotRunning, projectRoot);
  }

  /** Attaches one named session and makes it the active one; the header's menu targets this. */
  attachSession(
    threadId: string,
    terminalId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    restartIfNotRunning: boolean = false,
    projectRoot?: string,
  ): boolean {
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    const target: string = terminalId.trim();
    if (normalizedThreadId.length === 0 || normalizedCwd.length === 0 || target.length === 0) {
      this.setupError = 'This thread has no workspace folder to open a shell in.';
      this.emitChange();
      return false;
    }
    this.prepareThread(normalizedThreadId);
    const entry: PtyTerminalSessionEntry = this.ensureEntry(target);
    this.activeTerminalIdValue = target;
    this.attachEntry(entry, normalizedCwd, worktreePath, cols, rows, restartIfNotRunning, projectRoot);
    return true;
  }

  /** The sessions this thread has open, oldest number first; empty for another thread. */
  listSessions(threadId: string): PtyTerminalSessionInfo[] {
    if (threadId.trim() !== this.threadIdValue) {
      return [];
    }
    const out: PtyTerminalSessionInfo[] = [];
    this.sessionsById.forEach((entry: PtyTerminalSessionEntry): void => {
      const snapshot: PtyTerminalSnapshot = entry.session.snapshot();
      out.push({
        terminalId: entry.terminalId,
        status: snapshot.status,
        cwd: snapshot.cwd,
        label: snapshot.label,
        pid: snapshot.pid,
        exitCode: snapshot.exitCode,
        error: snapshot.error,
      });
    });
    out.sort((left: PtyTerminalSessionInfo, right: PtyTerminalSessionInfo): number => {
      return ptyTerminalNumber(left.terminalId) - ptyTerminalNumber(right.terminalId);
    });
    return out;
  }

  activeTerminalId(): string {
    return this.activeTerminalIdValue;
  }

  hasSession(terminalId: string): boolean {
    return this.sessionsById.has(terminalId.trim());
  }

  /** Switches which open session the screen shows; a detached one reattaches from its history. */
  switchSession(threadId: string, terminalId: string): boolean {
    const target: string = terminalId.trim();
    if (threadId.trim() !== this.threadIdValue || target.length === 0) {
      return false;
    }
    const entry: PtyTerminalSessionEntry | undefined = this.sessionsById.get(target);
    if (entry === undefined) {
      return false;
    }
    this.activeTerminalIdValue = target;
    if (!entry.attached && entry.cwd.length > 0) {
      const worktree: string = entry.worktreePath.length > 0 ? entry.worktreePath : '';
      const root: string | undefined = entry.projectRoot.length > 0 ? entry.projectRoot : undefined;
      entry.session.attach(this.threadIdValue, entry.cwd, worktree, undefined, undefined, false, root);
      entry.attached = true;
    }
    this.emitChange();
    return true;
  }

  /**
   * Opens a shell under a fresh `term-N` and makes it active. The id is allocated from the
   * sessions the store knows, so two screens cannot pick the same one.
   */
  openNewSession(
    threadId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    projectRoot?: string,
  ): string {
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    if (normalizedThreadId.length === 0 || normalizedCwd.length === 0) {
      this.setupError = 'This thread has no workspace folder to open a shell in.';
      this.emitChange();
      return '';
    }
    this.prepareThread(normalizedThreadId);
    const existing: string[] = [];
    this.sessionsById.forEach((entry: PtyTerminalSessionEntry): void => {
      existing.push(entry.terminalId);
    });
    const terminalId: string = nextPtyTerminalId(existing);
    const entry: PtyTerminalSessionEntry = this.ensureEntry(terminalId);
    this.activeTerminalIdValue = terminalId;
    // iOS opens a new terminal with restartIfNotRunning, so an id left stopped on the server
    // still gets a shell instead of a dead tab.
    this.attachEntry(entry, normalizedCwd, worktreePath, cols, rows, true, projectRoot);
    return terminalId;
  }

  /**
   * Stops one session and forgets it. Another open session becomes active; the screen closes
   * only when the closed one was the last.
   */
  async closeSession(threadId: string, terminalId: string): Promise<boolean> {
    const target: string = terminalId.trim();
    if (threadId.trim() !== this.threadIdValue || target.length === 0) {
      return false;
    }
    const entry: PtyTerminalSessionEntry | undefined = this.sessionsById.get(target);
    if (entry === undefined) {
      return false;
    }
    const closed: boolean = await entry.session.close();
    if (!closed) {
      return false;
    }
    entry.session.detach();
    this.sessionsById.delete(target);
    if (this.activeTerminalIdValue === target) {
      this.activeTerminalIdValue = this.firstRemainingId();
      const next: PtyTerminalSessionEntry | undefined = this.sessionsById.get(this.activeTerminalIdValue);
      if (next !== undefined && !next.attached && next.cwd.length > 0) {
        const worktree: string = next.worktreePath.length > 0 ? next.worktreePath : '';
        const root: string | undefined = next.projectRoot.length > 0 ? next.projectRoot : undefined;
        next.session.attach(this.threadIdValue, next.cwd, worktree, undefined, undefined, false, root);
        next.attached = true;
      }
    }
    this.emitChange();
    return true;
  }

  /**
   * Runs a project script in `terminalId`: the command is typed once the shell is running, so
   * a fresh attach or a stopped shell cannot swallow it. `runKey` (the caller's nonce) makes
   * the same launch idempotent across a reconnect, and a blank command is never written.
   */
  async openAndRunCommand(
    threadId: string,
    cwd: string,
    terminalId: string,
    command: string,
    runKey: string = '',
    worktreePath?: string,
    projectRoot?: string,
  ): Promise<boolean> {
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    const target: string = terminalId.trim().length > 0 ? terminalId.trim() : this.activeTerminalIdValue;
    if (normalizedThreadId.length === 0
      || normalizedCwd.length === 0
      || target.length === 0
      || command.trim().length === 0) {
      return false;
    }
    this.prepareThread(normalizedThreadId);
    const entry: PtyTerminalSessionEntry = this.ensureEntry(target);
    this.activeTerminalIdValue = target;
    const key: string = runKey.trim().length > 0 ? runKey.trim() : command.trim();
    if (entry.writtenRunKeys.indexOf(key) >= 0) {
      return true;
    }
    const trimmedCommand: string = command.replace(/[\r\n]+$/, '');
    entry.pendingCommand = ` ${trimmedCommand}\r`;
    entry.pendingRunKey = key;
    const status: PtyTerminalStatus = entry.session.status();
    const stopped: boolean = status === 'exited' || status === 'closed' || status === 'error';
    if (!entry.attached || stopped) {
      // A shell that is gone or stopped must come back, or the command would wait forever.
      this.attachEntry(entry, normalizedCwd, worktreePath, undefined, undefined, true, projectRoot);
    }
    if (entry.session.status() === 'running') {
      await this.flushPendingCommand(entry);
    }
    this.emitChange();
    return true;
  }

  /** contracts `terminal.write`; long input is split so a paste still fits the schema. */
  async write(data: string): Promise<boolean> {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    if (entry === null) {
      return false;
    }
    return entry.session.write(data);
  }

  async resize(cols: number, rows: number): Promise<boolean> {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    if (entry === null) {
      return false;
    }
    return entry.session.resize(cols, rows);
  }

  /** contracts `terminal.clear`: the server drops its history and echoes `cleared`. */
  async clear(): Promise<boolean> {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    if (entry === null) {
      return false;
    }
    return entry.session.clear();
  }

  /** contracts `terminal.close` on the active session; the menu uses `closeSession`. */
  async close(): Promise<boolean> {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    if (entry === null) {
      return false;
    }
    return entry.session.close();
  }

  async restart(
    threadId: string,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    projectRoot?: string,
  ): Promise<boolean> {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    const normalizedThreadId: string = threadId.trim();
    const normalizedCwd: string = cwd.trim();
    if (entry === null || normalizedThreadId.length === 0 || normalizedCwd.length === 0) {
      return false;
    }
    const resolvedRoot: string | undefined =
      projectRoot !== undefined && projectRoot.trim().length > 0
        ? projectRoot.trim()
        : (entry.projectRoot.length > 0 ? entry.projectRoot : undefined);
    const restarted: boolean = await entry.session.restart(
      normalizedThreadId,
      normalizedCwd,
      worktreePath,
      cols,
      rows,
      resolvedRoot,
    );
    if (restarted) {
      entry.attached = true;
      entry.cwd = normalizedCwd;
      if (worktreePath !== undefined && worktreePath.trim().length > 0) {
        entry.worktreePath = worktreePath.trim();
      }
      if (resolvedRoot !== undefined) {
        entry.projectRoot = resolvedRoot;
      }
    }
    this.emitChange();
    return restarted;
  }

  /** Drops every attachment without stopping the shells, for a page going away. */
  detach(): void {
    this.sessionsById.forEach((entry: PtyTerminalSessionEntry): void => {
      entry.session.detach();
      entry.attached = false;
    });
  }

  outputText(): string {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null ? '' : entry.session.outputText();
  }

  status(): PtyTerminalStatus {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null ? 'idle' : entry.session.status();
  }

  /** -1 when the shell has not exited. */
  exitCode(): number {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null ? -1 : entry.session.exitCode();
  }

  error(): string {
    if (this.setupError.length > 0) {
      return this.setupError;
    }
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null ? '' : entry.session.error();
  }

  cwd(): string {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null ? '' : entry.session.cwd();
  }

  snapshot(): PtyTerminalSnapshot {
    const entry: PtyTerminalSessionEntry | null = this.activeEntry();
    return entry === null
      ? { status: 'idle', cwd: '', label: '', pid: 0, exitCode: -1, error: '' }
      : entry.session.snapshot();
  }

  onChange(handler: () => void): void {
    if (this.changeHandlers.indexOf(handler) < 0) {
      this.changeHandlers.push(handler);
    }
  }

  removeChangeHandler(handler: () => void): void {
    const index: number = this.changeHandlers.indexOf(handler);
    if (index >= 0) {
      this.changeHandlers.splice(index, 1);
    }
  }

  private activeEntry(): PtyTerminalSessionEntry | null {
    if (this.activeTerminalIdValue.length === 0) {
      return null;
    }
    const entry: PtyTerminalSessionEntry | undefined = this.sessionsById.get(this.activeTerminalIdValue);
    return entry === undefined ? null : entry;
  }

  /** A thread switch drops the old thread's sessions; terminals never leak across threads. */
  private prepareThread(threadId: string): void {
    if (threadId === this.threadIdValue) {
      return;
    }
    this.resetSessions();
    this.threadIdValue = threadId;
    this.activeTerminalIdValue = DEFAULT_PTY_TERMINAL_ID;
  }

  private resetSessions(): void {
    this.sessionsById.forEach((entry: PtyTerminalSessionEntry): void => {
      entry.session.detach();
    });
    this.sessionsById.clear();
    this.setupError = '';
  }

  private ensureEntry(terminalId: string): PtyTerminalSessionEntry {
    const existing: PtyTerminalSessionEntry | undefined = this.sessionsById.get(terminalId);
    if (existing !== undefined) {
      return existing;
    }
    const session: PtyTerminalSession = new PtyTerminalSession(this.client, terminalId);
    const entry: PtyTerminalSessionEntry = new PtyTerminalSessionEntry(terminalId, session);
    session.onChange((): void => {
      this.handleSessionChange(entry);
    });
    this.sessionsById.set(terminalId, entry);
    return entry;
  }

  private attachEntry(
    entry: PtyTerminalSessionEntry,
    cwd: string,
    worktreePath?: string,
    cols?: number,
    rows?: number,
    restartIfNotRunning: boolean = false,
    projectRoot?: string,
  ): void {
    entry.cwd = cwd;
    if (worktreePath !== undefined && worktreePath.trim().length > 0) {
      entry.worktreePath = worktreePath.trim();
    }
    if (projectRoot !== undefined && projectRoot.trim().length > 0) {
      entry.projectRoot = projectRoot.trim();
    }
    entry.session.attach(
      this.threadIdValue,
      cwd,
      entry.worktreePath.length > 0 ? entry.worktreePath : undefined,
      cols,
      rows,
      restartIfNotRunning,
      entry.projectRoot.length > 0 ? entry.projectRoot : undefined,
    );
    entry.attached = true;
    this.setupError = '';
    this.emitChange();
  }

  private handleSessionChange(entry: PtyTerminalSessionEntry): void {
    if (entry.pendingCommand.length > 0 && entry.session.status() === 'running') {
      void this.flushPendingCommand(entry);
    }
    this.emitChange();
  }

  /** Types the queued script once the shell runs; the key is recorded only after it lands. */
  private async flushPendingCommand(entry: PtyTerminalSessionEntry): Promise<void> {
    if (entry.writeInFlight || entry.pendingCommand.length === 0) {
      return;
    }
    const text: string = entry.pendingCommand;
    const key: string = entry.pendingRunKey;
    entry.pendingCommand = '';
    entry.pendingRunKey = '';
    entry.writeInFlight = true;
    try {
      const written: boolean = await entry.session.write(text);
      if (written && entry.writtenRunKeys.indexOf(key) < 0) {
        entry.writtenRunKeys.push(key);
        if (entry.writtenRunKeys.length > 16) {
          entry.writtenRunKeys.shift();
        }
      }
    } finally {
      entry.writeInFlight = false;
      this.emitChange();
    }
  }

  private firstRemainingId(): string {
    let bestId: string = '';
    let bestNumber: number = Number.MAX_SAFE_INTEGER;
    this.sessionsById.forEach((entry: PtyTerminalSessionEntry): void => {
      const number: number = ptyTerminalNumber(entry.terminalId);
      if (bestId.length === 0 || number < bestNumber) {
        bestId = entry.terminalId;
        bestNumber = number;
      }
    });
    return bestId;
  }

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      try {
        this.changeHandlers[i]();
      } catch (_caught) {
        // A failing UI callback must not stop stream processing.
      }
    }
  }
}
