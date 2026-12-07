import { RpcClient } from '../rpc/RpcClient';

const METHOD_GET_TURN_DIFF: string = 'orchestration.getTurnDiff';
const METHOD_GET_FULL_THREAD_DIFF: string = 'orchestration.getFullThreadDiff';
const METHOD_REVIEW_DIFF_PREVIEW: string = 'review.getDiffPreview';

/** contracts ReviewDiffPreviewInput.sourceKind: a review reads the worktree or a branch range. */
export type ReviewDiffSourceKind = 'working-tree' | 'branch-range';

/** Diff row kinds a unified patch can produce; hunk headers are rows too. */
export type ParsedDiffLineKind = 'hunk' | 'add' | 'del' | 'context';

/** contracts ThreadTurnRepositoryDiff: one tracked repository's patch in a thread that reaches several. */
export interface TurnDiffRepository {
  name: string;
  /** The project's tracked path; the identity a section keeps. */
  repositoryPath: string;
  /** The repository folder from the thread's cwd; may start with `../`. */
  relativePath: string;
  /** Paths are relative to the repository, as Git prints them. */
  diff: string;
}

export interface TurnDiff {
  threadId: string;
  fromTurnCount: number;
  toTurnCount: number;
  /** The thread folder's own patch; empty when that folder is not a Git repository. */
  diff: string;
  repositories?: TurnDiffRepository[];
}

export interface GetTurnDiffInput {
  threadId: string;
  fromTurnCount: number;
  toTurnCount: number;
  ignoreWhitespace?: boolean;
}

export interface GetFullThreadDiffInput {
  threadId: string;
  toTurnCount: number;
  ignoreWhitespace?: boolean;
}

/** contracts ReviewDiffFileStat, with the change type normalized to a badge letter. */
export interface ReviewDiffPreviewFile {
  path: string;
  previousPath: string;
  /** "A", "D", "R" or "M". */
  changeType: string;
  additions: number;
  deletions: number;
}

/** contracts ReviewDiffPreviewSource, flattened to the fields a client renders. */
export interface ReviewDiffPreviewSource {
  id: string;
  kind: string;
  title: string;
  commitSubject: string;
  baseRef: string;
  headRef: string;
  diff: string;
  diffHash: string;
  truncated: boolean;
  files: ReviewDiffPreviewFile[];
}

/** contracts ReviewDiffPreviewResult. */
export interface ReviewDiffPreviewView {
  cwd: string;
  generatedAt: string;
  sources: ReviewDiffPreviewSource[];
  incomplete: boolean;
}

export interface ParsedDiffLine {
  /** Unique within the parsed text; sections and pages prefix it for list keys. */
  id: string;
  kind: ParsedDiffLineKind;
  /** 0 when the line does not exist on that side. */
  oldLine: number;
  newLine: number;
  text: string;
}

export interface ParsedDiffFile {
  path: string;
  oldPath: string;
  /** "A", "D", "R", "C" or "M". */
  changeType: string;
  additions: number;
  deletions: number;
  lines: ParsedDiffLine[];
  /** Set when a turn merges repository patches; it keeps row keys unique across sections. */
  sectionKey?: string;
}

interface GetTurnDiffPayload {
  threadId: string;
  fromTurnCount: number;
  toTurnCount: number;
  ignoreWhitespace?: boolean;
}

interface GetFullThreadDiffPayload {
  threadId: string;
  toTurnCount: number;
  ignoreWhitespace?: boolean;
}

interface RawTurnRepositoryDiff {
  name?: string;
  repositoryPath?: string;
  relativePath?: string;
  diff?: string;
}

interface RawTurnDiff {
  threadId?: string;
  fromTurnCount?: number;
  toTurnCount?: number;
  diff?: string;
  repositories?: object[];
}

interface ReviewDiffPreviewPayload {
  cwd: string;
  sourceKind: ReviewDiffSourceKind;
  ignoreWhitespace?: boolean;
}

interface RawReviewDiffFileStat {
  path?: string;
  previousPath?: string | null;
  changeType?: string;
  additions?: number;
  deletions?: number;
}

interface RawReviewDiffPreviewSource {
  id?: string;
  kind?: string;
  title?: string;
  commitSubject?: string;
  baseRef?: string | null;
  headRef?: string | null;
  diff?: string;
  diffHash?: string;
  truncated?: boolean;
  files?: object[];
}

interface RawReviewDiffPreviewResult {
  cwd?: string;
  generatedAt?: string;
  sources?: object[];
  incomplete?: boolean;
}

interface DiffHunkHeader {
  oldStart: number;
  oldCount: number;
  newStart: number;
  newCount: number;
}

interface NumberSpan {
  value: number;
  next: number;
}

function normalizeNonNegativeInt(value: number, fieldName: string): number {
  if (!Number.isFinite(value) || value < 0 || Math.floor(value) !== value) {
    throw new Error(`${fieldName} must be a non-negative integer`);
  }
  return value;
}

function readString(value: string | undefined, fallback: string): string {
  return typeof value === 'string' ? value : fallback;
}

function readCount(value: number | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? Math.floor(value) : 0;
}

/** contracts ReviewDiffChangeType as the short badge the header rows and file list show. */
export function diffChangeBadge(changeType: string): string {
  switch (changeType) {
    case 'new':
      return 'A';
    case 'deleted':
      return 'D';
    case 'rename-pure':
    case 'rename-changed':
      return 'R';
    default:
      return 'M';
  }
}

function decodeTurnDiffRepository(raw: object): TurnDiffRepository {
  const wire: RawTurnRepositoryDiff = raw as RawTurnRepositoryDiff;
  return {
    name: readString(wire.name, ''),
    repositoryPath: readString(wire.repositoryPath, ''),
    relativePath: readString(wire.relativePath, ''),
    diff: readString(wire.diff, ''),
  };
}

function decodeTurnDiff(
  raw: object,
  fallbackThreadId: string,
  fallbackFromTurnCount: number,
  fallbackToTurnCount: number,
): TurnDiff {
  const wire: RawTurnDiff = raw as RawTurnDiff;
  const threadId: string =
    typeof wire.threadId === 'string' && wire.threadId.length > 0 ? wire.threadId : fallbackThreadId;
  const fromTurnCount: number =
    typeof wire.fromTurnCount === 'number' ? wire.fromTurnCount : fallbackFromTurnCount;
  const toTurnCount: number =
    typeof wire.toTurnCount === 'number' ? wire.toTurnCount : fallbackToTurnCount;
  const diff: string = typeof wire.diff === 'string' ? wire.diff : '';
  if (Array.isArray(wire.repositories)) {
    const repositories: TurnDiffRepository[] = [];
    for (let i: number = 0; i < wire.repositories.length; i++) {
      repositories.push(decodeTurnDiffRepository(wire.repositories[i]));
    }
    return {
      threadId: threadId,
      fromTurnCount: fromTurnCount,
      toTurnCount: toTurnCount,
      diff: diff,
      repositories: repositories,
    };
  }
  return {
    threadId: threadId,
    fromTurnCount: fromTurnCount,
    toTurnCount: toTurnCount,
    diff: diff,
  };
}

function decodePreviewFile(raw: RawReviewDiffFileStat): ReviewDiffPreviewFile {
  const previousPath: string =
    typeof raw.previousPath === 'string' ? raw.previousPath : '';
  return {
    path: readString(raw.path, ''),
    previousPath: previousPath,
    changeType: diffChangeBadge(readString(raw.changeType, 'change')),
    additions: readCount(raw.additions),
    deletions: readCount(raw.deletions),
  };
}

function decodePreviewSource(raw: RawReviewDiffPreviewSource): ReviewDiffPreviewSource {
  const files: ReviewDiffPreviewFile[] = [];
  const wireFiles: object[] | undefined = raw.files;
  if (wireFiles !== undefined) {
    for (let i: number = 0; i < wireFiles.length; i++) {
      files.push(decodePreviewFile(wireFiles[i] as RawReviewDiffFileStat));
    }
  }
  return {
    id: readString(raw.id, ''),
    kind: readString(raw.kind, ''),
    title: readString(raw.title, ''),
    commitSubject: readString(raw.commitSubject, ''),
    baseRef: typeof raw.baseRef === 'string' ? raw.baseRef : '',
    headRef: typeof raw.headRef === 'string' ? raw.headRef : '',
    diff: readString(raw.diff, ''),
    diffHash: readString(raw.diffHash, ''),
    truncated: raw.truncated === true,
    files: files,
  };
}

function decodePreviewResult(raw: object): ReviewDiffPreviewView {
  const wire: RawReviewDiffPreviewResult = raw as RawReviewDiffPreviewResult;
  const sources: ReviewDiffPreviewSource[] = [];
  const wireSources: object[] | undefined = wire.sources;
  if (wireSources !== undefined) {
    for (let i: number = 0; i < wireSources.length; i++) {
      sources.push(decodePreviewSource(wireSources[i] as RawReviewDiffPreviewSource));
    }
  }
  return {
    cwd: readString(wire.cwd, ''),
    generatedAt: readString(wire.generatedAt, ''),
    sources: sources,
    incomplete: wire.incomplete === true,
  };
}

function scanNumber(text: string, start: number): NumberSpan {
  let index: number = start;
  while (index < text.length) {
    const code: number = text.charCodeAt(index);
    if (code < 48 || code > 57) {
      break;
    }
    index++;
  }
  if (index === start) {
    return { value: -1, next: start };
  }
  return { value: parseInt(text.substring(start, index), 10), next: index };
}

/** `@@ -oldStart,oldCount +newStart,newCount @@` — the section heading after the second `@@` is ignored. */
function parseHunkHeader(line: string): DiffHunkHeader | null {
  const minus: number = line.indexOf(' -');
  if (minus < 0) {
    return null;
  }
  const oldSpan: NumberSpan = scanNumber(line, minus + 2);
  if (oldSpan.value < 0) {
    return null;
  }
  let index: number = oldSpan.next;
  let oldCount: number = 1;
  if (index < line.length && line.charAt(index) === ',') {
    const countSpan: NumberSpan = scanNumber(line, index + 1);
    if (countSpan.value >= 0) {
      oldCount = countSpan.value;
      index = countSpan.next;
    }
  }
  const plus: number = line.indexOf('+', index);
  if (plus < 0) {
    return null;
  }
  const newSpan: NumberSpan = scanNumber(line, plus + 1);
  if (newSpan.value < 0) {
    return null;
  }
  index = newSpan.next;
  let newCount: number = 1;
  if (index < line.length && line.charAt(index) === ',') {
    const countSpan: NumberSpan = scanNumber(line, index + 1);
    if (countSpan.value >= 0) {
      newCount = countSpan.value;
    }
  }
  return {
    oldStart: oldSpan.value,
    oldCount: oldCount,
    newStart: newSpan.value,
    newCount: newCount,
  };
}

/** Git quotes unusual paths as C-style strings; unescape the handful of escapes it emits. */
function unquoteDiffPath(value: string): string {
  if (value.length < 2 || value.charAt(0) !== '"' || value.charAt(value.length - 1) !== '"') {
    return value;
  }
  const body: string = value.substring(1, value.length - 1);
  let out: string = '';
  let index: number = 0;
  while (index < body.length) {
    const ch: string = body.charAt(index);
    if (ch !== '\\' || index + 1 >= body.length) {
      out += ch;
      index++;
      continue;
    }
    const escaped: string = body.charAt(index + 1);
    switch (escaped) {
      case 'n':
        out += '\n';
        break;
      case 't':
        out += '\t';
        break;
      case 'r':
        out += '\r';
        break;
      case '\\':
        out += '\\';
        break;
      case '"':
        out += '"';
        break;
      default:
        out += escaped;
        break;
    }
    index += 2;
  }
  return out;
}

/** Git's `--- a/x\t<timestamp>` form only appears in plain `diff -u`; drop the tab suffix. */
function trimDiffTimestamp(value: string): string {
  const tab: number = value.indexOf('\t');
  return tab < 0 ? value : value.substring(0, tab);
}

/** Strips the `a/` / `b/` prefix and treats `/dev/null` as "no path on this side". */
function diffSidePath(raw: string): string {
  const value: string = unquoteDiffPath(trimDiffTimestamp(raw));
  if (value.length === 0 || value === '/dev/null') {
    return '';
  }
  if (value.startsWith('a/') || value.startsWith('b/')) {
    return value.substring(2);
  }
  return value;
}

interface GitPairPaths {
  oldPath: string;
  newPath: string;
}

/** `diff --git a/one b/two` — paths with spaces make the separator ambiguous, so split at the last ` b/`. */
function parseGitHeaderPaths(line: string): GitPairPaths {
  const body: string = line.substring('diff --git '.length);
  const separator: number = body.lastIndexOf(' b/');
  if (separator < 0) {
    return { oldPath: diffSidePath(body), newPath: '' };
  }
  return {
    oldPath: diffSidePath(body.substring(0, separator)),
    newPath: diffSidePath(body.substring(separator + 1)),
  };
}

/**
 * Parses a unified diff (git's `diff --git` flavor) into files with typed rows.
 *
 * Hunk bodies are consumed by their declared line counts instead of by peeking at the
 * next line's first character, so a removed line that happens to start with `--` is
 * never mistaken for the next file's `---` header.
 */
export function parseUnifiedDiff(diffText: string): ParsedDiffFile[] {
  const files: ParsedDiffFile[] = [];
  if (diffText.length === 0) {
    return files;
  }

  let current: ParsedDiffFile | null = null;
  let fileIndex: number = -1;
  let remainingOld: number = 0;
  let remainingNew: number = 0;
  let oldCursor: number = 0;
  let newCursor: number = 0;

  const rawLines: string[] = diffText.split('\n');
  for (let i: number = 0; i < rawLines.length; i++) {
    let line: string = rawLines[i];
    if (line.length > 0 && line.charAt(line.length - 1) === '\r') {
      line = line.substring(0, line.length - 1);
    }

    if (remainingOld > 0 || remainingNew > 0) {
      if (current === null) {
        remainingOld = 0;
        remainingNew = 0;
        continue;
      }
      const marker: string = line.length > 0 ? line.charAt(0) : ' ';
      if (marker === '\\') {
        continue;
      }
      if (marker === '+') {
        current.lines.push({
          id: `${fileIndex}:${current.lines.length}:add`,
          kind: 'add',
          oldLine: 0,
          newLine: newCursor,
          text: line.substring(1),
        });
        current.additions++;
        newCursor++;
        remainingNew--;
        continue;
      }
      if (marker === '-') {
        current.lines.push({
          id: `${fileIndex}:${current.lines.length}:del`,
          kind: 'del',
          oldLine: oldCursor,
          newLine: 0,
          text: line.substring(1),
        });
        current.deletions++;
        oldCursor++;
        remainingOld--;
        continue;
      }
      current.lines.push({
        id: `${fileIndex}:${current.lines.length}:context`,
        kind: 'context',
        oldLine: oldCursor,
        newLine: newCursor,
        text: line.length > 0 ? line.substring(1) : '',
      });
      oldCursor++;
      newCursor++;
      remainingOld--;
      remainingNew--;
      continue;
    }

    if (line.startsWith('diff --git ')) {
      const paths: GitPairPaths = parseGitHeaderPaths(line);
      fileIndex++;
      current = {
        path: paths.newPath,
        oldPath: paths.oldPath,
        changeType: 'M',
        additions: 0,
        deletions: 0,
        lines: [],
      };
      files.push(current);
      continue;
    }

    if (line.startsWith('@@')) {
      if (current === null) {
        continue;
      }
      const header: DiffHunkHeader | null = parseHunkHeader(line);
      if (header === null) {
        continue;
      }
      current.lines.push({
        id: `${fileIndex}:${current.lines.length}:hunk`,
        kind: 'hunk',
        oldLine: header.oldStart,
        newLine: header.newStart,
        text: line,
      });
      oldCursor = header.oldStart;
      newCursor = header.newStart;
      remainingOld = header.oldCount;
      remainingNew = header.newCount;
      continue;
    }

    if (line.startsWith('--- ')) {
      if (current === null) {
        fileIndex++;
        current = {
          path: '',
          oldPath: '',
          changeType: 'M',
          additions: 0,
          deletions: 0,
          lines: [],
        };
          files.push(current);
      }
      const oldPath: string = diffSidePath(line.substring(4));
      if (oldPath.length > 0) {
        current.oldPath = oldPath;
      } else {
        current.changeType = 'A';
      }
      continue;
    }

    if (line.startsWith('+++ ')) {
      if (current === null) {
        continue;
      }
      const newPath: string = diffSidePath(line.substring(4));
      if (newPath.length > 0) {
        current.path = newPath;
      } else {
        current.changeType = 'D';
      }
      continue;
    }

    if (current === null) {
      continue;
    }

    if (line.startsWith('new file mode')) {
      current.changeType = 'A';
      continue;
    }
    if (line.startsWith('deleted file mode')) {
      current.changeType = 'D';
      continue;
    }
    if (line.startsWith('rename from ')) {
      current.oldPath = unquoteDiffPath(line.substring('rename from '.length));
      current.changeType = 'R';
      continue;
    }
    if (line.startsWith('rename to ')) {
      current.path = unquoteDiffPath(line.substring('rename to '.length));
      current.changeType = 'R';
      continue;
    }
    if (line.startsWith('copy from ')) {
      current.oldPath = unquoteDiffPath(line.substring('copy from '.length));
      current.changeType = 'C';
      continue;
    }
    if (line.startsWith('copy to ')) {
      current.path = unquoteDiffPath(line.substring('copy to '.length));
      current.changeType = 'C';
      continue;
    }
    if (line.startsWith('Binary files ')) {
      const and: number = line.indexOf(' and ');
      const differ: number = line.indexOf(' differ');
      if (and >= 0 && differ > and) {
        const oldPath: string = diffSidePath(line.substring('Binary files '.length, and));
        const newPath: string = diffSidePath(line.substring(and + ' and '.length, differ));
        if (oldPath.length > 0) {
          current.oldPath = oldPath;
        }
        if (newPath.length > 0) {
          current.path = newPath;
        }
      }
      continue;
    }
    // index / mode / similarity / dissimilarity / GIT binary patch carry no rows.
  }

  const parsed: ParsedDiffFile[] = [];
  for (let i: number = 0; i < files.length; i++) {
    const file: ParsedDiffFile = files[i];
    if (file.path.length === 0) {
      file.path = file.oldPath;
    }
    if (file.oldPath.length === 0) {
      file.oldPath = file.path;
    }
    if (file.path.length === 0) {
      continue;
    }
    parsed.push(file);
  }
  return parsed;
}

/** contracts CHECKPOINT_DIFF_TRUNCATED_MARKER ends a checkpoint diff the server cut off. */
const TURN_DIFF_TRUNCATION_MARKER: string = '[truncated]';

/** One patch of a turn diff: the thread folder's own, or a tracked repository's. */
export interface TurnDiffSection {
  /** "." for the thread folder, else the repository path. */
  key: string;
  /** Empty for the thread folder; a repository's files are named from it. */
  relativePath: string;
  diff: string;
}

export interface TurnDiffRender {
  files: ParsedDiffFile[];
  truncated: boolean;
}

interface TurnDiffSectionText {
  text: string;
  truncated: boolean;
}

/** A repository file's path from the thread's folder, as the turn diff sections name it. */
export function repositoryFilePath(relativePath: string, filePath: string): string {
  return relativePath === '' || relativePath === '.' ? filePath : `${relativePath}/${filePath}`;
}

/**
 * The patches of a turn diff, the thread folder's own first. Empty patches are left out, so a
 * diff without repositories gives its one patch or nothing.
 */
export function turnDiffSections(diff: TurnDiff): TurnDiffSection[] {
  const sections: TurnDiffSection[] = [];
  if (diff.diff.trim().length > 0) {
    sections.push({ key: '.', relativePath: '', diff: diff.diff });
  }
  const repositories: TurnDiffRepository[] | undefined = diff.repositories;
  if (repositories !== undefined) {
    for (let i: number = 0; i < repositories.length; i++) {
      const repository: TurnDiffRepository = repositories[i];
      if (repository.diff.trim().length === 0) {
        continue;
      }
      sections.push({
        key: repository.repositoryPath.length > 0 ? repository.repositoryPath : `repository:${i}`,
        relativePath: repository.relativePath,
        diff: repository.diff,
      });
    }
  }
  return sections;
}

/** Splits the server's truncation marker off one patch, as mobile's review does. */
function splitTurnDiffTruncationMarker(diff: string): TurnDiffSectionText {
  const at: number = diff.lastIndexOf(TURN_DIFF_TRUNCATION_MARKER);
  if (at < 0) {
    return { text: diff, truncated: false };
  }
  if (diff.substring(at + TURN_DIFF_TRUNCATION_MARKER.length).trim().length > 0) {
    return { text: diff, truncated: false };
  }
  if (at === 0) {
    return { text: '', truncated: true };
  }
  let cut: number = at;
  let breaks: number = 0;
  while (cut > 0 && breaks < 2) {
    const ch: string = diff.charAt(cut - 1);
    if (ch === '\n') {
      breaks++;
      cut--;
      continue;
    }
    if (ch === '\r') {
      cut--;
      continue;
    }
    break;
  }
  return breaks > 0
    ? { text: diff.substring(0, cut), truncated: true }
    : { text: diff, truncated: false };
}

/**
 * Parses every patch of a turn diff into one file list. A repository's files are named from
 * the thread's folder and its rows keyed by the section, so the same path in two repositories
 * stays two files instead of colliding.
 */
export function parseTurnDiffSections(turnDiff: TurnDiff): TurnDiffRender {
  const sections: TurnDiffSection[] = turnDiffSections(turnDiff);
  const files: ParsedDiffFile[] = [];
  let truncated: boolean = false;
  for (let s: number = 0; s < sections.length; s++) {
    const section: TurnDiffSection = sections[s];
    const split: TurnDiffSectionText = splitTurnDiffTruncationMarker(section.diff);
    truncated = truncated || split.truncated;
    const parsed: ParsedDiffFile[] = parseUnifiedDiff(split.text);
    for (let i: number = 0; i < parsed.length; i++) {
      const file: ParsedDiffFile = parsed[i];
      const lines: ParsedDiffLine[] = [];
      for (let j: number = 0; j < file.lines.length; j++) {
        const line: ParsedDiffLine = file.lines[j];
        lines.push({
          id: `${section.key}|${line.id}`,
          kind: line.kind,
          oldLine: line.oldLine,
          newLine: line.newLine,
          text: line.text,
        });
      }
      files.push({
        path: repositoryFilePath(section.relativePath, file.path),
        oldPath: repositoryFilePath(section.relativePath, file.oldPath),
        changeType: file.changeType,
        additions: file.additions,
        deletions: file.deletions,
        lines: lines,
        sectionKey: section.key,
      });
    }
  }
  return { files: files, truncated: truncated };
}

export class DiffStore {
  private readonly client: RpcClient;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async getTurnDiff(input: GetTurnDiffInput): Promise<TurnDiff> {
    const threadId: string = input.threadId.trim();
    if (threadId.length === 0) {
      throw new Error('threadId must not be empty');
    }
    const fromTurnCount: number = normalizeNonNegativeInt(input.fromTurnCount, 'fromTurnCount');
    const toTurnCount: number = normalizeNonNegativeInt(input.toTurnCount, 'toTurnCount');
    if (fromTurnCount > toTurnCount) {
      throw new Error('fromTurnCount must not be greater than toTurnCount');
    }
    // ArkTS prohibits object spread, so optional ignoreWhitespace selects between explicit literals.
    let payload: GetTurnDiffPayload;
    if (typeof input.ignoreWhitespace === 'boolean') {
      payload = {
        threadId: threadId,
        fromTurnCount: fromTurnCount,
        toTurnCount: toTurnCount,
        ignoreWhitespace: input.ignoreWhitespace,
      };
    } else {
      payload = {
        threadId: threadId,
        fromTurnCount: fromTurnCount,
        toTurnCount: toTurnCount,
      };
    }
    const raw: object = await this.client.request(METHOD_GET_TURN_DIFF, payload);
    return decodeTurnDiff(raw, threadId, fromTurnCount, toTurnCount);
  }

  async getFullThreadDiff(input: GetFullThreadDiffInput): Promise<TurnDiff> {
    const threadId: string = input.threadId.trim();
    if (threadId.length === 0) {
      throw new Error('threadId must not be empty');
    }
    const toTurnCount: number = normalizeNonNegativeInt(input.toTurnCount, 'toTurnCount');
    let payload: GetFullThreadDiffPayload;
    if (typeof input.ignoreWhitespace === 'boolean') {
      payload = {
        threadId: threadId,
        toTurnCount: toTurnCount,
        ignoreWhitespace: input.ignoreWhitespace,
      };
    } else {
      payload = {
        threadId: threadId,
        toTurnCount: toTurnCount,
      };
    }
    const raw: object = await this.client.request(METHOD_GET_FULL_THREAD_DIFF, payload);
    return decodeTurnDiff(raw, threadId, 0, toTurnCount);
  }

  /** contracts `review.getDiffPreview`: one source per repository the thread spans. */
  async getReviewDiffPreview(
    cwd: string,
    sourceKind: ReviewDiffSourceKind,
    ignoreWhitespace: boolean,
  ): Promise<ReviewDiffPreviewView> {
    const normalizedCwd: string = cwd.trim();
    if (normalizedCwd.length === 0) {
      throw new Error('cwd must not be empty');
    }
    let payload: ReviewDiffPreviewPayload;
    if (ignoreWhitespace) {
      payload = {
        cwd: normalizedCwd,
        sourceKind: sourceKind,
        ignoreWhitespace: true,
      };
    } else {
      payload = {
        cwd: normalizedCwd,
        sourceKind: sourceKind,
      };
    }
    const raw: object = await this.client.request(METHOD_REVIEW_DIFF_PREVIEW, payload);
    return decodePreviewResult(raw);
  }
}
