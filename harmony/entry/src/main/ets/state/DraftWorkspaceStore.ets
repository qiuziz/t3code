import { RpcClient } from '../rpc/RpcClient';
import { formatErrorMessage } from '../model/ViewModels';

const METHOD_VCS_LIST_REFS: string = 'vcs.listRefs';
const METHOD_VCS_SWITCH_REF: string = 'vcs.switchRef';
/** contracts GIT_LIST_BRANCHES_MAX_LIMIT: the most refs one listRefs page may return. */
export const DRAFT_WORKSPACE_REF_LIMIT: number = 200;
/** contracts VcsListRefsInput.query caps at 256 characters. */
const DRAFT_WORKSPACE_QUERY_MAX_LENGTH: number = 256;
/** apps/mobile BRANCH_SEARCH_DEBOUNCE_MS is 150; the sheet reuses the same feel at 250ms. */
export const DRAFT_WORKSPACE_QUERY_DEBOUNCE_MS: number = 250;

export type DraftWorkspaceMode = 'local' | 'worktree';

/** One branch the server listed for the draft's project checkout. Mirrors contracts `VcsRef`. */
export interface DraftWorkspaceRef {
  name: string;
  isRemote: boolean;
  remoteName: string;
  current: boolean;
  isDefault: boolean;
  /** A worktree that already holds this branch; empty when none. */
  worktreePath: string;
  /** Git upstream tracking ref when reported (e.g. refs/remotes/origin/main). */
  upstreamRef?: string;
}

/**
 * The draft's own workspace choice. `branch` empty follows the checkout in local
 * mode and the repository default as a worktree base; both are derived at display
 * and launch time, never written back, so a late ref list still wins.
 */
export interface DraftWorkspaceSelection {
  mode: DraftWorkspaceMode;
  branch: string;
  worktreePath: string;
  startFromOrigin: boolean;
}

/** What a launch needs; mirrors `LaunchThreadInput`'s workspace fields. */
export interface DraftLaunchWorkspace {
  mode: DraftWorkspaceMode;
  branch: string;
  worktreePath: string;
  startFromOrigin: boolean;
}

export interface DraftBranchSelectResult {
  ok: boolean;
  error: string;
}

export interface DraftWorkspaceSnapshot {
  mode: DraftWorkspaceMode;
  workspaceLabel: string;
  branchLabel: string;
  effectiveBranch: string;
  worktreePath: string;
  startFromOrigin: boolean;
  refs: DraftWorkspaceRef[];
  isRepo: boolean;
  isRepoKnown: boolean;
  loading: boolean;
  error: string;
  switchingBranch: string;
  /** The server query the loaded refs answer, so a sheet can tell a pending search apart. */
  query: string;
  /** The query waiting for its debounce, i.e. what the search field currently holds. */
  pendingQuery: string;
  /** Server total for the applied query; 0 until a page lands. */
  totalCount: number;
  /** True while the server reported another page past the loaded refs. */
  hasMore: boolean;
  loadingMore: boolean;
}

export interface DraftWorkspaceListResult {
  refs: DraftWorkspaceRef[];
  isRepo: boolean;
  /** null when the server did not report it; worktree reuse is refused then. */
  isAtRepositoryRoot: boolean | null;
  /** Offset of the next page; null when the loaded page is the last one. */
  nextCursor: number | null;
  /** Refs matching the query and refKind on the server, not just this page. */
  totalCount: number;
}

interface RawVcsRef {
  name?: string;
  isRemote?: boolean;
  remoteName?: string;
  current?: boolean;
  isDefault?: boolean;
  worktreePath?: string | null;
  upstreamRef?: string | null;
}

interface RawListRefsResult {
  refs?: RawVcsRef[];
  isRepo?: boolean;
  isAtRepositoryRoot?: boolean;
  nextCursor?: number | null;
  totalCount?: number;
}

interface RawSwitchRefResult {
  refName?: string | null;
}

interface DraftListRefsPayload {
  cwd: string;
  refKind: string;
  limit: number;
  refresh?: boolean;
  query?: string;
  cursor?: number;
}

interface DraftSwitchRefPayload {
  cwd: string;
  refName: string;
}

/** apps/mobile new-task-context-presentation.ts `resolveNewTaskWorkspaceLabel`. */
export function resolveDraftWorkspaceLabel(mode: DraftWorkspaceMode, worktreePath: string): string {
  if (mode === 'worktree') {
    return 'New worktree';
  }
  return worktreePath.length > 0 ? 'Current worktree' : 'Current checkout';
}

/** apps/mobile new-task-context-presentation.ts `resolveNewTaskBranchLabel`. */
export function resolveDraftBranchLabel(
  mode: DraftWorkspaceMode,
  branch: string,
  startFromOrigin: boolean,
): string {
  if (branch.length === 0) {
    return 'Choose branch';
  }
  if (mode === 'local') {
    return branch;
  }
  return startFromOrigin ? `From ${branch} (remote)` : `From ${branch}`;
}

export function findDraftCurrentBranch(refs: DraftWorkspaceRef[]): string {
  for (let i: number = 0; i < refs.length; i++) {
    if (refs[i].current && !refs[i].isRemote) {
      return refs[i].name;
    }
  }
  return '';
}

export function findDraftDefaultBranch(refs: DraftWorkspaceRef[]): string {
  for (let i: number = 0; i < refs.length; i++) {
    if (refs[i].isDefault) {
      return refs[i].name;
    }
  }
  for (let i: number = 0; i < refs.length; i++) {
    if (refs[i].current && !refs[i].isRemote) {
      return refs[i].name;
    }
  }
  return '';
}

/**
 * A local draft follows the checkout until the user picks a branch; a worktree
 * draft starts from the default branch until then. Derived only, never stored.
 */
export function resolveDraftEffectiveBranch(
  mode: DraftWorkspaceMode,
  selectedBranch: string,
  refs: DraftWorkspaceRef[],
): string {
  if (selectedBranch.length > 0) {
    return selectedBranch;
  }
  if (mode === 'worktree') {
    return findDraftDefaultBranch(refs);
  }
  const current: string = findDraftCurrentBranch(refs);
  return current.length > 0 ? current : findDraftDefaultBranch(refs);
}

/** apps/mobile `shouldCheckoutNewTaskBranch`: only an explicit local pick of an unchecked-out branch switches Git. */
export function shouldCheckoutDraftBranch(mode: DraftWorkspaceMode, ref: DraftWorkspaceRef): boolean {
  return mode === 'local' && !ref.current && ref.worktreePath.length === 0;
}

export function resolveDraftBranchWorktreePath(
  mode: DraftWorkspaceMode,
  projectRoot: string,
  branchWorktreePath: string,
): string {
  if (mode === 'worktree' || branchWorktreePath.length === 0 || branchWorktreePath === projectRoot) {
    return '';
  }
  return branchWorktreePath;
}

/** packages/shared `deriveLocalBranchNameFromRemoteRef`. */
export function deriveDraftLocalBranchName(name: string, remoteName: string): string {
  if (remoteName.length > 0 && name.startsWith(`${remoteName}/`)) {
    return name.slice(remoteName.length + 1);
  }
  const separator: number = name.indexOf('/');
  if (separator <= 0 || separator === name.length - 1) {
    return name;
  }
  return name.slice(separator + 1);
}

/** packages/shared `sanitizeNewRefName`. */
export function sanitizeDraftBranchQuery(raw: string): string {
  return raw.trim().replace(/[ \t\n\r\f\v]+/g, '-');
}

export function filterDraftBranchRefs(
  refs: DraftWorkspaceRef[],
  rawQuery: string,
): DraftWorkspaceRef[] {
  const query: string = sanitizeDraftBranchQuery(rawQuery).toLowerCase();
  if (query.length === 0) {
    return refs;
  }
  const out: DraftWorkspaceRef[] = [];
  for (let i: number = 0; i < refs.length; i++) {
    if (refs[i].name.toLowerCase().indexOf(query) >= 0) {
      out.push(refs[i]);
    }
  }
  return out;
}

/** A ref is one row per side and name; the same branch may also sit in a worktree. */
export function draftRefKey(ref: DraftWorkspaceRef): string {
  return `${ref.isRemote ? 'r' : 'l'}:${ref.name}`;
}

/** Page append: an already loaded ref keeps its slot and takes the newer server state. */
export function mergeDraftRefs(
  existing: DraftWorkspaceRef[],
  incoming: DraftWorkspaceRef[],
): DraftWorkspaceRef[] {
  const out: DraftWorkspaceRef[] = existing.slice();
  const slots: Map<string, number> = new Map<string, number>();
  for (let i: number = 0; i < out.length; i++) {
    slots.set(draftRefKey(out[i]), i);
  }
  for (let i: number = 0; i < incoming.length; i++) {
    const key: string = draftRefKey(incoming[i]);
    const at: number | undefined = slots.get(key);
    if (at === undefined) {
      slots.set(key, out.length);
      out.push(incoming[i]);
    } else {
      out[at] = incoming[i];
    }
  }
  return out;
}

/** What the launch should carry; local keeps the chosen checkout or worktree, worktree creates one. */
export function resolveDraftLaunchWorkspace(
  selection: DraftWorkspaceSelection,
  refs: DraftWorkspaceRef[],
): DraftLaunchWorkspace {
  return {
    mode: selection.mode,
    branch: resolveDraftEffectiveBranch(selection.mode, selection.branch, refs),
    worktreePath: selection.mode === 'local' ? selection.worktreePath : '',
    startFromOrigin: selection.mode === 'worktree' ? selection.startFromOrigin : false,
  };
}

/** A response may only land while its request still belongs to the bound draft and project. */
export function isDraftWorkspaceResponseCurrent(
  requestGeneration: number,
  storeGeneration: number,
  requestProjectRoot: string,
  storeProjectRoot: string,
): boolean {
  return requestGeneration === storeGeneration && requestProjectRoot === storeProjectRoot;
}

export function parseDraftListRefsResult(raw: object): DraftWorkspaceListResult {
  const result: RawListRefsResult = raw as RawListRefsResult;
  const rawRefs: RawVcsRef[] = Array.isArray(result.refs) ? result.refs : [];
  const refs: DraftWorkspaceRef[] = [];
  for (let i: number = 0; i < rawRefs.length; i++) {
    const item: RawVcsRef = rawRefs[i];
    const name: string = typeof item.name === 'string' ? item.name.trim() : '';
    if (name.length === 0) {
      continue;
    }
    const parsedRef: DraftWorkspaceRef = {
      name: name,
      isRemote: item.isRemote === true,
      remoteName: typeof item.remoteName === 'string' ? item.remoteName : '',
      current: item.current === true,
      isDefault: item.isDefault === true,
      worktreePath: typeof item.worktreePath === 'string' ? item.worktreePath : '',
      upstreamRef: typeof item.upstreamRef === 'string' ? item.upstreamRef.trim() : '',
    };
    refs.push(parsedRef);
  }
  return {
    refs: refs,
    isRepo: result.isRepo === true,
    isAtRepositoryRoot: typeof result.isAtRepositoryRoot === 'boolean' ? result.isAtRepositoryRoot : null,
    nextCursor:
      typeof result.nextCursor === 'number' && Number.isFinite(result.nextCursor) && result.nextCursor >= 0
        ? Math.floor(result.nextCursor)
        : null,
    totalCount:
      typeof result.totalCount === 'number' && Number.isFinite(result.totalCount) && result.totalCount >= 0
        ? Math.floor(result.totalCount)
        : refs.length,
  };
}

export function parseDraftSwitchRefResult(raw: object): string {
  const result: RawSwitchRefResult = raw as RawSwitchRefResult;
  return typeof result.refName === 'string' ? result.refName.trim() : '';
}

/**
 * Branch state for the new-task draft. Reads `vcs.listRefs` and only ever
 * writes Git from `selectBranch`, which the branch sheet calls on an explicit
 * tap; entry, scroll and background refreshes stay read-only. Every async
 * result is dropped unless its draft and project are still the bound ones.
 */
export class DraftWorkspaceStore {
  private readonly resolveClient: () => RpcClient | null;
  private boundDraftId: string = '';
  private projectRoot: string = '';
  private mode: DraftWorkspaceMode = 'local';
  private selectedBranch: string = '';
  private selectedWorktreePath: string = '';
  private startFromOrigin: boolean = false;
  private refs: DraftWorkspaceRef[] = [];
  private isRepo: boolean = false;
  private isRepoKnown: boolean = false;
  private isAtRepositoryRoot: boolean | null = null;
  private loading: boolean = false;
  private error: string = '';
  private switchingBranch: string = '';
  private bindingGeneration: number = 0;
  private listGeneration: number = 0;
  private switchGeneration: number = 0;
  private query: string = '';
  private pendingQuery: string = '';
  private queryTimer: number = -1;
  private nextCursor: number | null = null;
  private totalCount: number = 0;
  private loadingMore: boolean = false;
  /** A project/server default, only applied while the draft has no explicit user choice. */
  private defaultMode: DraftWorkspaceMode = 'local';
  private defaultStartFromOrigin: boolean = false;
  private hasExplicitSelection: boolean = false;
  private changeHandlers: Array<() => void> = [];
  private savedSelections: Map<string, DraftWorkspaceSelection> = new Map<string, DraftWorkspaceSelection>();

  constructor(resolveClient: () => RpcClient | null) {
    this.resolveClient = resolveClient;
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

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      this.changeHandlers[i]();
    }
  }

  /**
   * Binds the draft and project the store serves. A different draft restores its
   * own selection; a different project starts over so one project's branch can
   * never ride along into another project's draft.
   */
  bindDraft(draftId: string, projectRoot: string, restored: DraftWorkspaceSelection | null): boolean {
    // An unnamed draft cannot be told apart from the next one, so it never inherits a selection.
    const sameDraft: boolean = draftId.length > 0 && draftId === this.boundDraftId;
    const sameRoot: boolean = projectRoot === this.projectRoot;
    if (sameDraft && sameRoot) {
      return false;
    }
    if (!sameDraft && this.boundDraftId.length > 0) {
      if (this.hasExplicitSelection) {
        this.savedSelections.set(this.boundDraftId, this.persistSelection());
      } else {
        this.savedSelections.delete(this.boundDraftId);
      }
    }
    this.boundDraftId = draftId;
    this.projectRoot = projectRoot;
    this.bindingGeneration += 1;
    this.listGeneration += 1;
    this.switchGeneration += 1;
    this.cancelQueryTimer();
    this.query = '';
    this.pendingQuery = '';
    let seed: DraftWorkspaceSelection | null = null;
    if (sameDraft && !sameRoot) {
      // The draft moved to another project; the old project's branch must not follow.
      this.savedSelections.delete(draftId);
      seed = null;
    } else if (restored !== null) {
      seed = restored;
    } else if (draftId.length > 0) {
      const saved: DraftWorkspaceSelection | undefined = this.savedSelections.get(draftId);
      seed = saved !== undefined ? saved : null;
    }
    // Cleared before the seed lands: the default selection derives its branch from the next page.
    this.refs = [];
    this.isRepo = false;
    this.isRepoKnown = false;
    this.isAtRepositoryRoot = null;
    this.loading = false;
    this.loadingMore = false;
    this.nextCursor = null;
    this.totalCount = 0;
    this.error = '';
    this.switchingBranch = '';
    this.applySelection(seed);
    this.emitChange();
    void this.refresh(false);
    return true;
  }

  /** Restores a selection read from the persisted draft, e.g. after the draft reopens. */
  restoreSelection(selection: DraftWorkspaceSelection): void {
    this.applySelection(selection);
    this.emitChange();
  }

  /**
   * A project or server default (`defaultThreadEnvMode`, `newWorktreesStartFromOrigin`).
   * It only seeds a draft that never had an explicit user choice and was not restored
   * from persistence; a settings read that lands late must not undo a user's toggle.
   */
  setDefaults(mode: string, startFromOrigin: boolean): void {
    const nextMode: DraftWorkspaceMode = mode === 'worktree' ? 'worktree' : 'local';
    const nextOrigin: boolean = startFromOrigin === true;
    if (this.defaultMode === nextMode && this.defaultStartFromOrigin === nextOrigin) {
      return;
    }
    this.defaultMode = nextMode;
    this.defaultStartFromOrigin = nextOrigin;
    if (this.hasExplicitSelection) {
      return;
    }
    this.mode = nextMode;
    this.startFromOrigin = nextOrigin;
    this.emitChange();
  }

  private applySelection(selection: DraftWorkspaceSelection | null): void {
    if (selection === null) {
      this.mode = this.defaultMode;
      this.selectedBranch = '';
      this.selectedWorktreePath = '';
      this.startFromOrigin = this.defaultStartFromOrigin;
      this.hasExplicitSelection = false;
      return;
    }
    this.mode = selection.mode === 'worktree' ? 'worktree' : 'local';
    this.selectedBranch = selection.branch;
    this.selectedWorktreePath = selection.mode === 'local' ? selection.worktreePath : '';
    this.startFromOrigin = selection.startFromOrigin;
    this.hasExplicitSelection = true;
  }

  snapshot(): DraftWorkspaceSnapshot {
    const effectiveBranch: string = resolveDraftEffectiveBranch(this.mode, this.selectedBranch, this.refs);
    return {
      mode: this.mode,
      workspaceLabel: resolveDraftWorkspaceLabel(this.mode, this.selectedWorktreePath),
      branchLabel: resolveDraftBranchLabel(this.mode, effectiveBranch, this.startFromOrigin),
      effectiveBranch: effectiveBranch,
      worktreePath: this.selectedWorktreePath,
      startFromOrigin: this.startFromOrigin,
      refs: this.refs,
      isRepo: this.isRepo,
      isRepoKnown: this.isRepoKnown,
      loading: this.loading,
      error: this.error,
      switchingBranch: this.switchingBranch,
      query: this.query,
      pendingQuery: this.pendingQuery,
      totalCount: this.totalCount,
      hasMore: this.nextCursor !== null,
      loadingMore: this.loadingMore,
    };
  }

  persistSelection(): DraftWorkspaceSelection {
    return {
      mode: this.mode,
      branch: this.selectedBranch,
      worktreePath: this.selectedWorktreePath,
      startFromOrigin: this.startFromOrigin,
    };
  }

  launchWorkspace(): DraftLaunchWorkspace {
    return resolveDraftLaunchWorkspace(this.persistSelection(), this.refs);
  }

  setStartFromOrigin(value: boolean): void {
    this.hasExplicitSelection = true;
    if (this.startFromOrigin === value) {
      return;
    }
    this.startFromOrigin = value;
    this.emitChange();
  }

  /** Local ⇄ worktree. Neither direction touches Git; a worktree is created only by the launch. */
  toggleWorkspaceMode(): void {
    this.hasExplicitSelection = true;
    // Start-from-origin is its own choice (apps/mobile keeps the setting across mode toggles);
    // local launches ignore it in resolveDraftLaunchWorkspace.
    if (this.mode === 'local') {
      this.mode = 'worktree';
      this.selectedBranch = '';
      this.selectedWorktreePath = '';
    } else {
      this.mode = 'local';
      this.selectedBranch = findDraftCurrentBranch(this.refs);
      this.selectedWorktreePath = '';
    }
    this.emitChange();
  }

  /** `force` refreshes the cached refs; the automatic entry load reads without one. */
  async refresh(force: boolean): Promise<void> {
    const client: RpcClient | null = this.resolveClient();
    const projectRoot: string = this.projectRoot;
    if (client === null || projectRoot.length === 0) {
      return;
    }
    const bindingGen: number = this.bindingGeneration;
    this.listGeneration += 1;
    const listGen: number = this.listGeneration;
    this.loading = true;
    this.loadingMore = false;
    this.error = '';
    this.emitChange();
    try {
      const payload: DraftListRefsPayload = {
        cwd: projectRoot,
        refKind: 'all',
        limit: DRAFT_WORKSPACE_REF_LIMIT,
      };
      if (force) {
        payload.refresh = true;
      }
      if (this.query.length > 0) {
        payload.query = this.query;
      }
      const raw: object = await client.request(METHOD_VCS_LIST_REFS, payload);
      if (
        bindingGen !== this.bindingGeneration ||
        !isDraftWorkspaceResponseCurrent(listGen, this.listGeneration, projectRoot, this.projectRoot)
      ) {
        return;
      }
      const result: DraftWorkspaceListResult = parseDraftListRefsResult(raw);
      this.refs = result.refs;
      this.isRepo = result.isRepo;
      this.isRepoKnown = true;
      this.isAtRepositoryRoot = result.isAtRepositoryRoot;
      this.nextCursor = result.nextCursor;
      this.totalCount = result.totalCount;
      this.loading = false;
      this.emitChange();
    } catch (caught) {
      if (
        bindingGen !== this.bindingGeneration ||
        !isDraftWorkspaceResponseCurrent(listGen, this.listGeneration, projectRoot, this.projectRoot)
      ) {
        return;
      }
      this.loading = false;
      this.error = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  /**
   * The sheet's search text. The server answers `query` across every ref, so a
   * branch past the first page is still found; until the debounce lands the sheet
   * keeps filtering the loaded refs locally.
   */
  setQuery(raw: string): void {
    const next: string = sanitizeDraftBranchQuery(raw).slice(0, DRAFT_WORKSPACE_QUERY_MAX_LENGTH);
    if (next === this.pendingQuery) {
      return;
    }
    this.pendingQuery = next;
    this.cancelQueryTimer();
    if (next === this.query) {
      return;
    }
    this.queryTimer = setTimeout(() => {
      this.queryTimer = -1;
      this.applyPendingQuery();
    }, DRAFT_WORKSPACE_QUERY_DEBOUNCE_MS);
  }

  /** Opening the sheet starts from an unfiltered list; a stale query must not survive it. */
  clearQuery(): void {
    this.cancelQueryTimer();
    const hadQuery: boolean = this.query.length > 0;
    this.query = '';
    this.pendingQuery = '';
    if (hadQuery) {
      void this.refresh(false);
    }
  }

  private applyPendingQuery(): void {
    if (this.pendingQuery === this.query) {
      return;
    }
    this.query = this.pendingQuery;
    void this.refresh(false);
  }

  private cancelQueryTimer(): void {
    if (this.queryTimer >= 0) {
      clearTimeout(this.queryTimer);
      this.queryTimer = -1;
    }
  }

  /** Appends the server's next page; guarded so a second tap cannot double-append. */
  async loadMoreRefs(): Promise<void> {
    if (this.loadingMore) {
      return;
    }
    const cursor: number | null = this.nextCursor;
    if (cursor === null) {
      return;
    }
    const client: RpcClient | null = this.resolveClient();
    const projectRoot: string = this.projectRoot;
    if (client === null || projectRoot.length === 0) {
      return;
    }
    const bindingGen: number = this.bindingGeneration;
    const listGen: number = this.listGeneration;
    this.loadingMore = true;
    this.error = '';
    this.emitChange();
    try {
      const payload: DraftListRefsPayload = {
        cwd: projectRoot,
        refKind: 'all',
        limit: DRAFT_WORKSPACE_REF_LIMIT,
        cursor: cursor,
      };
      if (this.query.length > 0) {
        payload.query = this.query;
      }
      const raw: object = await client.request(METHOD_VCS_LIST_REFS, payload);
      if (
        bindingGen !== this.bindingGeneration ||
        listGen !== this.listGeneration ||
        projectRoot !== this.projectRoot
      ) {
        return;
      }
      const result: DraftWorkspaceListResult = parseDraftListRefsResult(raw);
      this.refs = mergeDraftRefs(this.refs, result.refs);
      this.nextCursor = result.nextCursor;
      this.totalCount = result.totalCount;
      this.loadingMore = false;
      this.emitChange();
    } catch (caught) {
      if (
        bindingGen !== this.bindingGeneration ||
        listGen !== this.listGeneration ||
        projectRoot !== this.projectRoot
      ) {
        return;
      }
      this.loadingMore = false;
      this.error = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  /**
   * Explicit user choice. Local mode mirrors the official checkout helper: reuse
   * the current branch or an existing worktree, otherwise switch the checkout
   * (`vcs.switchRef`) before the selection is stored. Worktree mode only records
   * a base ref. Nothing is stored when the request fails or the draft changed.
   */
  async selectBranch(ref: DraftWorkspaceRef): Promise<DraftBranchSelectResult> {
    if (this.switchingBranch.length > 0) {
      return this.selectFailure('');
    }
    if (this.projectRoot.length === 0) {
      return this.selectFailure('The selected project is unavailable. Reconnect and try again.');
    }
    if (this.mode === 'worktree') {
      this.hasExplicitSelection = true;
      this.selectedBranch = ref.name;
      this.selectedWorktreePath = '';
      this.emitChange();
      return { ok: true, error: '' };
    }
    if (ref.current && !ref.isRemote) {
      this.hasExplicitSelection = true;
      this.selectedBranch = ref.name;
      this.selectedWorktreePath = '';
      this.markCheckoutBranch(ref.name);
      this.emitChange();
      return { ok: true, error: '' };
    }
    const client: RpcClient | null = this.resolveClient();
    if (client === null) {
      return this.selectFailure('Not connected to the server. Reconnect and choose the branch again.');
    }
    const bindingGen: number = this.bindingGeneration;
    this.switchGeneration += 1;
    const switchGen: number = this.switchGeneration;
    const projectRoot: string = this.projectRoot;
    this.switchingBranch = ref.name;
    this.error = '';
    this.emitChange();
    try {
      const localName: string = ref.isRemote
        ? deriveDraftLocalBranchName(ref.name, ref.remoteName)
        : ref.name;
      const lookupPayload: DraftListRefsPayload = {
        cwd: projectRoot,
        query: localName.slice(0, DRAFT_WORKSPACE_QUERY_MAX_LENGTH),
        refKind: 'local',
        limit: DRAFT_WORKSPACE_REF_LIMIT,
        refresh: true,
      };
      const lookupRaw: object = await client.request(METHOD_VCS_LIST_REFS, lookupPayload);
      if (
        bindingGen !== this.bindingGeneration ||
        !isDraftWorkspaceResponseCurrent(switchGen, this.switchGeneration, projectRoot, this.projectRoot)
      ) {
        return this.selectFailure('');
      }
      const lookup: DraftWorkspaceListResult = parseDraftListRefsResult(lookupRaw);
      const expectedUpstream: string = ref.isRemote ? `refs/remotes/${ref.name}` : '';
      let local: DraftWorkspaceRef | null = null;
      for (let i: number = 0; i < lookup.refs.length; i++) {
        const candidate: DraftWorkspaceRef = lookup.refs[i];
        if (candidate.name !== localName) {
          continue;
        }
        if (ref.isRemote && (candidate.upstreamRef ?? '') !== expectedUpstream) {
          continue;
        }
        local = candidate;
        break;
      }
      if (local !== null && local.current) {
        this.hasExplicitSelection = true;
        this.selectedBranch = local.name;
        this.selectedWorktreePath = '';
        return { ok: true, error: '' };
      }
      if (local !== null && local.worktreePath.length > 0) {
        const atRepositoryRoot: boolean | null =
          lookup.isAtRepositoryRoot !== null ? lookup.isAtRepositoryRoot : this.isAtRepositoryRoot;
        if (atRepositoryRoot === null) {
          return this.selectFailure(
            'The server did not report whether this project is at the repository root, so this worktree cannot be reused safely. Update the server or choose another branch.',
          );
        }
        if (!atRepositoryRoot) {
          return this.selectFailure(
            'This project is a repository subdirectory. Choose another branch or add the repository root as a project to reuse this worktree.',
          );
        }
        this.hasExplicitSelection = true;
        this.selectedBranch = local.name;
        this.selectedWorktreePath = resolveDraftBranchWorktreePath('local', projectRoot, local.worktreePath);
        return { ok: true, error: '' };
      }
      const switchPayload: DraftSwitchRefPayload = { cwd: projectRoot, refName: ref.name };
      const switchedRaw: object = await client.request(METHOD_VCS_SWITCH_REF, switchPayload);
      if (
        bindingGen !== this.bindingGeneration ||
        !isDraftWorkspaceResponseCurrent(switchGen, this.switchGeneration, projectRoot, this.projectRoot)
      ) {
        return this.selectFailure('');
      }
      const switchedName: string = parseDraftSwitchRefResult(switchedRaw);
      this.hasExplicitSelection = true;
      this.selectedBranch = switchedName.length > 0 ? switchedName : ref.name;
      this.selectedWorktreePath = '';
      this.markCheckoutBranch(this.selectedBranch);
      return { ok: true, error: '' };
    } catch (caught) {
      if (
        bindingGen !== this.bindingGeneration ||
        !isDraftWorkspaceResponseCurrent(switchGen, this.switchGeneration, projectRoot, this.projectRoot)
      ) {
        return this.selectFailure('');
      }
      return this.selectFailure(formatErrorMessage(caught as Object));
    } finally {
      if (bindingGen === this.bindingGeneration && switchGen === this.switchGeneration) {
        this.switchingBranch = '';
        this.emitChange();
      }
    }
  }

  /** Keeps the cached refs honest after an explicit checkout, without another read. */
  private markCheckoutBranch(name: string): void {
    this.listGeneration += 1;
    this.loading = false;
    this.loadingMore = false;
    const next: DraftWorkspaceRef[] = [];
    let found: boolean = false;
    for (let i: number = 0; i < this.refs.length; i++) {
      const item: DraftWorkspaceRef = this.refs[i];
      const current: boolean = !item.isRemote && item.name === name;
      found = found || current;
      next.push({
        name: item.name,
        isRemote: item.isRemote,
        remoteName: item.remoteName,
        current: current,
        isDefault: item.isDefault,
        worktreePath: item.worktreePath,
        upstreamRef: item.upstreamRef ?? '',
      });
    }
    if (!found) {
      // A branch outside the loaded page, or a new local tracking ref, is still the checkout now.
      next.unshift({
        name: name,
        isRemote: false,
        remoteName: '',
        current: true,
        isDefault: false,
        worktreePath: '',
        upstreamRef: '',
      });
    }
    this.refs = next;
  }

  private selectFailure(message: string): DraftBranchSelectResult {
    return { ok: false, error: message };
  }

  /** Drops listeners and in-flight results; a dismissed draft never rebinds to the next one. */
  dispose(): void {
    this.bindingGeneration += 1;
    this.listGeneration += 1;
    this.switchGeneration += 1;
    this.cancelQueryTimer();
    this.loading = false;
    this.loadingMore = false;
    this.switchingBranch = '';
    this.changeHandlers = [];
    this.savedSelections.clear();
  }
}
