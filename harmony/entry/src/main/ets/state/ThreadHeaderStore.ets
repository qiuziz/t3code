import { RpcClient, RpcSubscription } from '../rpc/RpcClient';
import { formatErrorMessage } from '../model/ViewModels';

/**
 * The thread top bar's Git controls, backed by the orchestration `subscribeVcsStatus` stream.
 * The wire shape is contracts `VcsStatusStreamEvent`: tagged events (`snapshot`, `localUpdated`,
 * `remoteUpdated`) whose local/remote halves arrive separately and must be merged.
 *
 * Scope: `orchestration:read` for the stream, `source-control:write` for `vcs.pull`,
 * `vcs.refreshStatus`, `vcs.init` and `git.runStackedAction` — all are in the token
 * PairingAuth requests. Only an explicit menu tap calls a write method.
 */
const METHOD_SUBSCRIBE_VCS_STATUS: string = 'subscribeVcsStatus';
const METHOD_VCS_PULL: string = 'vcs.pull';
const METHOD_VCS_REFRESH_STATUS: string = 'vcs.refreshStatus';
const METHOD_VCS_INIT: string = 'vcs.init';
const METHOD_GIT_RUN_STACKED_ACTION: string = 'git.runStackedAction';

/** The header keeps a bounded list of changed files for the overview sheet. */
const MAX_TRACKED_CHANGED_FILES: number = 200;

/** The stacked actions contracts `GitStackedAction` accepts. */
export const THREAD_HEADER_GIT_ACTION_COMMIT: string = 'commit';
export const THREAD_HEADER_GIT_ACTION_COMMIT_PUSH: string = 'commit_push';
export const THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR: string = 'commit_push_pr';
export const THREAD_HEADER_GIT_ACTION_PUSH: string = 'push';
export const THREAD_HEADER_GIT_ACTION_CREATE_PR: string = 'create_pr';
/** Harmony-only: the server's `vcs.init` is not a stacked action. */
export const THREAD_HEADER_GIT_ACTION_INIT: string = 'init';
/** Harmony-only: the menu opens the change request the server already reported. */
export const THREAD_HEADER_GIT_ACTION_OPEN_PR: string = 'open_pr';
/** Harmony-only: the menu pulls the branch with `vcs.pull`. */
export const THREAD_HEADER_GIT_ACTION_PULL: string = 'pull';

/** One changed file of contracts `VcsStatusLocalResult.workingTree.files`. */
export interface ThreadHeaderGitChangedFile {
  path: string;
  insertions: number;
  deletions: number;
}

/** The local half of contracts `VcsStatusLocalResult`, flattened for the menu. */
export interface ThreadHeaderGitLocal {
  isRepo: boolean;
  /** Empty when the checkout is on a detached HEAD. */
  branch: string;
  /** Contracts `isDefaultRef`: the checkout sits on the repository's default branch. */
  isDefaultBranch: boolean;
  /** Contracts `hasPrimaryRemote`: the repository has an `origin`-like remote. */
  hasPrimaryRemote: boolean;
  hasWorkingTreeChanges: boolean;
  changedFileCount: number;
  changedFiles: ThreadHeaderGitChangedFile[];
  insertions: number;
  deletions: number;
}

/** The remote half of contracts `VcsStatusRemoteResult`, flattened for the menu. */
export interface ThreadHeaderGitRemote {
  hasUpstream: boolean;
  aheadCount: number;
  behindCount: number;
  /**
   * Contracts `aheadOfDefaultCount`, falling back to `aheadCount` when the server omits it.
   * iOS reads the same `aheadOfDefaultCount ?? aheadCount` pair.
   */
  aheadOfDefaultCount: number;
  /** 0 when the branch has no change request. */
  prNumber: number;
  /** Empty when the branch has no change request. */
  prState: string;
  /** Empty when the branch has no change request. */
  prUrl: string;
  /** Empty when the branch has no change request. */
  prTitle: string;
}

/** What the Git menu shows and what its quick action is allowed to do. */
export interface ThreadHeaderGitStatus {
  isRepo: boolean;
  branch: string;
  isDefaultBranch: boolean;
  hasPrimaryRemote: boolean;
  hasWorkingTreeChanges: boolean;
  changedFileCount: number;
  changedFiles: ThreadHeaderGitChangedFile[];
  insertions: number;
  deletions: number;
  hasUpstream: boolean;
  aheadCount: number;
  behindCount: number;
  aheadOfDefaultCount: number;
  prNumber: number;
  prState: string;
  prUrl: string;
  prTitle: string;
}

/** What one Git menu entry is allowed to do, mirroring apps/mobile `gitActions.ts`. */
export interface ThreadHeaderGitMenuState {
  isRepo: boolean;
  /** False while the server has not reported a status yet. */
  isStatusKnown: boolean;
  isDefaultBranch: boolean;
  isBusy: boolean;
  hasBranch: boolean;
  hasChanges: boolean;
  hasOpenPr: boolean;
  hasUpstream: boolean;
  hasPrimaryRemote: boolean;
  isAhead: boolean;
  isBehind: boolean;
  isDiverged: boolean;
  aheadOfDefaultCount: number;
  canCommit: boolean;
  canCommitPush: boolean;
  canCommitPushCreatePr: boolean;
  canPush: boolean;
  canCreatePr: boolean;
  canPull: boolean;
  canInitRepo: boolean;
  /** The action the primary Git entry runs; '' when the status allows none. */
  quickAction: string;
  quickActionLabel: string;
  quickActionHint: string;
  /** True when the quick action writes to the default branch and needs the explicit confirm. */
  quickActionNeedsDefaultBranchConfirm: boolean;
}

/** What the caller asks `git.runStackedAction` to run. */
export interface ThreadHeaderGitActionInput {
  action: string;
  commitMessage?: string;
  featureBranch?: boolean;
  threadId?: string;
  projectId?: string;
}

/** What a finished `git.runStackedAction` produced. */
export interface ThreadHeaderGitActionResult {
  /** The branch the action created, when it created one. */
  branch: string;
  /** The change request the action opened, when it opened one. */
  prUrl: string;
  /** The server's toast title. */
  title: string;
  /** The server's toast description. */
  description: string;
}

interface RawWorkingTreeFile {
  path?: string;
  insertions?: number;
  deletions?: number;
}

interface RawWorkingTree {
  files?: object[];
  insertions?: number;
  deletions?: number;
}

interface RawVcsLocal {
  isRepo?: boolean;
  refName?: string | null;
  isDefaultRef?: boolean;
  hasPrimaryRemote?: boolean;
  hasWorkingTreeChanges?: boolean;
  workingTree?: RawWorkingTree;
}

interface RawVcsPr {
  number?: number;
  title?: string;
  url?: string;
  state?: string;
}

interface RawVcsRemote {
  hasUpstream?: boolean;
  aheadCount?: number;
  behindCount?: number;
  aheadOfDefaultCount?: number;
  pr?: RawVcsPr | null;
}

interface RawVcsStatusEvent {
  _tag?: string;
  type?: string;
  local?: object;
  remote?: object | null;
}

interface VcsStatusSubscriptionPayload {
  cwd: string;
  includeRemote: boolean;
}

interface VcsPullPayload {
  cwd: string;
}

interface VcsRefreshStatusPayload {
  cwd: string;
}

interface VcsInitPayload {
  cwd: string;
}

interface GitRunStackedActionPayload {
  actionId: string;
  cwd: string;
  action: string;
  /** `undefined` drops the key in `JSON.stringify`, so the server sees it as absent. */
  commitMessage?: string;
  featureBranch?: boolean;
  threadId?: string;
  projectId?: string;
}

interface RawGitActionBranch {
  status?: string;
  name?: string;
}

interface RawGitActionPr {
  status?: string;
  url?: string;
  number?: number;
}

interface RawGitActionToastCta {
  kind?: string;
  url?: string;
}

interface RawGitActionToast {
  title?: string;
  description?: string;
  cta?: RawGitActionToastCta;
}

interface RawGitActionResult {
  branch?: RawGitActionBranch;
  pr?: RawGitActionPr;
  toast?: RawGitActionToast;
}

interface RawGitActionProgressEvent {
  kind?: string;
  actionId?: string;
  phase?: string | null;
  label?: string;
  text?: string;
  message?: string;
  result?: RawGitActionResult;
}

interface ChunkBatchWrapper {
  values?: object[];
  items?: object[];
}

export function emptyThreadHeaderGitStatus(): ThreadHeaderGitStatus {
  return {
    isRepo: false,
    branch: '',
    isDefaultBranch: false,
    hasPrimaryRemote: false,
    hasWorkingTreeChanges: false,
    changedFileCount: 0,
    changedFiles: [],
    insertions: 0,
    deletions: 0,
    hasUpstream: false,
    aheadCount: 0,
    behindCount: 0,
    aheadOfDefaultCount: 0,
    prNumber: 0,
    prState: '',
    prUrl: '',
    prTitle: '',
  };
}

/** Parses one `VcsStatusLocalResult` (older servers omit optional fields). */
export function parseThreadHeaderGitLocal(raw: object): ThreadHeaderGitLocal {
  const wire: RawVcsLocal = raw as RawVcsLocal;
  const refName: string = typeof wire.refName === 'string' ? wire.refName.trim() : '';
  const workingTree: RawWorkingTree | undefined = wire.workingTree;
  const rawFiles: object[] =
    workingTree !== undefined && Array.isArray(workingTree.files) ? workingTree.files : [];
  const changedFiles: ThreadHeaderGitChangedFile[] = [];
  for (let i = 0; i < rawFiles.length && changedFiles.length < MAX_TRACKED_CHANGED_FILES; i++) {
    const file: RawWorkingTreeFile = rawFiles[i] as RawWorkingTreeFile;
    const path: string = typeof file.path === 'string' ? file.path : '';
    if (path.length === 0) {
      continue;
    }
    changedFiles.push({
      path: path,
      insertions: typeof file.insertions === 'number' ? file.insertions : 0,
      deletions: typeof file.deletions === 'number' ? file.deletions : 0,
    });
  }
  const insertions: number =
    workingTree !== undefined && typeof workingTree.insertions === 'number' ? workingTree.insertions : 0;
  const deletions: number =
    workingTree !== undefined && typeof workingTree.deletions === 'number' ? workingTree.deletions : 0;
  return {
    isRepo: wire.isRepo === true,
    branch: refName,
    isDefaultBranch: wire.isDefaultRef === true,
    hasPrimaryRemote: wire.hasPrimaryRemote === true,
    hasWorkingTreeChanges: wire.hasWorkingTreeChanges === true,
    changedFileCount: rawFiles.length,
    changedFiles: changedFiles,
    insertions: insertions,
    deletions: deletions,
  };
}

/** Parses one `VcsStatusRemoteResult`; `null` means the branch has no remote state. */
export function parseThreadHeaderGitRemote(raw: object | null): ThreadHeaderGitRemote | null {
  if (raw === null) {
    return null;
  }
  const wire: RawVcsRemote = raw as RawVcsRemote;
  const pr: RawVcsPr | null = wire.pr !== undefined ? wire.pr : null;
  const aheadCount: number = typeof wire.aheadCount === 'number' ? wire.aheadCount : 0;
  return {
    hasUpstream: wire.hasUpstream === true,
    aheadCount: aheadCount,
    behindCount: typeof wire.behindCount === 'number' ? wire.behindCount : 0,
    aheadOfDefaultCount:
      typeof wire.aheadOfDefaultCount === 'number' ? wire.aheadOfDefaultCount : aheadCount,
    prNumber: pr !== null && typeof pr.number === 'number' ? pr.number : 0,
    prState: pr !== null && typeof pr.state === 'string' ? pr.state : '',
    prUrl: pr !== null && typeof pr.url === 'string' ? pr.url : '',
    prTitle: pr !== null && typeof pr.title === 'string' ? pr.title : '',
  };
}

/** Merges the halves the stream delivers separately. */
export function mergeThreadHeaderGitStatus(
  local: ThreadHeaderGitLocal,
  remote: ThreadHeaderGitRemote | null,
): ThreadHeaderGitStatus {
  return {
    isRepo: local.isRepo,
    branch: local.branch,
    isDefaultBranch: local.isDefaultBranch,
    hasPrimaryRemote: local.hasPrimaryRemote,
    hasWorkingTreeChanges: local.hasWorkingTreeChanges,
    changedFileCount: local.changedFileCount,
    changedFiles: local.changedFiles,
    insertions: local.insertions,
    deletions: local.deletions,
    hasUpstream: remote !== null && remote.hasUpstream,
    aheadCount: remote !== null ? remote.aheadCount : 0,
    behindCount: remote !== null ? remote.behindCount : 0,
    aheadOfDefaultCount: remote !== null ? remote.aheadOfDefaultCount : 0,
    prNumber: remote !== null ? remote.prNumber : 0,
    prState: remote !== null ? remote.prState : '',
    prUrl: remote !== null ? remote.prUrl : '',
    prTitle: remote !== null ? remote.prTitle : '',
  };
}

/**
 * iOS `ThreadGitControls` compactMenuStatus: `3 changed · 1 ahead · PR #12`.
 * The PR label uses the generic `PR` token because the Harmony client has no
 * per-provider terminology map yet.
 */
export function threadHeaderGitSummary(status: ThreadHeaderGitStatus | null): string {
  if (status === null) {
    return 'Checking status';
  }
  if (!status.isRepo) {
    return 'Not a repo';
  }
  const parts: string[] = [];
  if (status.hasWorkingTreeChanges) {
    parts.push(`${status.changedFileCount} changed`);
  } else if (status.aheadCount === 0 && status.behindCount === 0) {
    parts.push('Clean');
  }
  if (status.aheadCount > 0) {
    parts.push(`${status.aheadCount} ahead`);
  }
  if (status.behindCount > 0) {
    parts.push(`${status.behindCount} behind`);
  }
  if (status.prState === 'open' && status.prNumber > 0) {
    parts.push(`PR #${status.prNumber}`);
  }
  return parts.join(' · ');
}

/** iOS `compactMenuBranchLabel`: middle-ellipsis at 24 characters. */
export function compactThreadHeaderBranch(branch: string): string {
  const value: string = branch.trim();
  if (value.length <= 24) {
    return value;
  }
  const headLength: number = Math.ceil(23 / 2);
  const tailLength: number = Math.floor(23 / 2);
  return `${value.substring(0, headLength)}…${value.substring(value.length - tailLength)}`;
}

/**
 * iOS `resolveQuickAction`'s pull branch: pull only when the branch is behind, not diverged,
 * and the working tree is clean.
 */
export function threadHeaderCanPull(status: ThreadHeaderGitStatus | null, busy: boolean): boolean {
  if (status === null || busy) {
    return false;
  }
  return (
    status.isRepo &&
    !status.hasWorkingTreeChanges &&
    status.behindCount > 0 &&
    status.aheadCount === 0
  );
}

/**
 * The Git menu's gates, mirroring apps/mobile `gitActions.ts`: `buildMenuItems` for the
 * per-entry gates and `resolveQuickAction` for the primary action.
 *
 * Two rules go beyond the iOS menu, because the server enforces them:
 * - a change request cannot be opened from the default branch (`ensurePrHeadIsNotBase`),
 * - `featureBranch` is only accepted for commit actions.
 */
export function resolveThreadHeaderGitMenuState(
  status: ThreadHeaderGitStatus | null,
  isBusy: boolean,
): ThreadHeaderGitMenuState {
  // An unknown status is not a folder without a repository: iOS assumes it is a repository
  // until the server says otherwise, so "Init Git" waits for a real `isRepo: false`.
  const isRepo: boolean = status === null ? true : status.isRepo;
  const isDefaultBranch: boolean = status !== null && status.isDefaultBranch;
  const hasBranch: boolean = status !== null && status.branch.length > 0;
  const hasChanges: boolean = status !== null && status.hasWorkingTreeChanges;
  const hasOpenPr: boolean = status !== null && status.prState === 'open' && status.prNumber > 0;
  const hasUpstream: boolean = status !== null && status.hasUpstream;
  const hasPrimaryRemote: boolean = status !== null && status.hasPrimaryRemote;
  const isAhead: boolean = status !== null && status.aheadCount > 0;
  const isBehind: boolean = status !== null && status.behindCount > 0;
  const isDiverged: boolean = isAhead && isBehind;
  const aheadOfDefaultCount: number = status !== null ? status.aheadOfDefaultCount : 0;
  // iOS `canPushWithoutUpstream`: a branch without an upstream can still push to `origin`.
  const canReachRemote: boolean = hasUpstream || hasPrimaryRemote;

  const canCommit: boolean = !isBusy && isRepo && hasChanges;
  // iOS falls back to a plain commit when the branch is behind or has no reachable remote.
  const canCommitPush: boolean =
    !isBusy && isRepo && hasBranch && hasChanges && !isBehind && canReachRemote;
  const canCommitPushCreatePr: boolean = canCommitPush && !hasOpenPr && !isDefaultBranch;
  const canPush: boolean =
    !isBusy && isRepo && hasBranch && !hasChanges && !isBehind && isAhead && canReachRemote;
  const canCreatePr: boolean =
    !isBusy &&
    isRepo &&
    hasBranch &&
    !hasOpenPr &&
    !isDefaultBranch &&
    aheadOfDefaultCount > 0 &&
    !isBehind &&
    canReachRemote;
  const canPull: boolean =
    !isBusy && isRepo && hasBranch && !hasChanges && isBehind && !isDiverged;
  const canInitRepo: boolean = !isBusy && status !== null && !status.isRepo;

  let quickAction: string = '';
  let quickActionLabel: string = 'Commit';
  let quickActionHint: string = '';

  if (isBusy) {
    quickActionHint = 'Git action in progress.';
  } else if (status === null) {
    quickActionHint = 'Git status is unavailable.';
  } else if (!isRepo) {
    quickAction = THREAD_HEADER_GIT_ACTION_INIT;
    quickActionLabel = 'Init Git';
  } else if (!hasBranch) {
    quickActionHint = 'Create and checkout a branch before pushing or opening a PR.';
  } else if (hasChanges) {
    if (isBehind || (!hasUpstream && !hasPrimaryRemote)) {
      quickAction = THREAD_HEADER_GIT_ACTION_COMMIT;
      quickActionLabel = 'Commit';
    } else if (hasOpenPr || isDefaultBranch) {
      quickAction = THREAD_HEADER_GIT_ACTION_COMMIT_PUSH;
      quickActionLabel = 'Commit & push';
    } else if (canCommitPushCreatePr) {
      quickAction = THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR;
      quickActionLabel = 'Commit, push & create PR';
    } else {
      quickAction = THREAD_HEADER_GIT_ACTION_COMMIT_PUSH;
      quickActionLabel = 'Commit & push';
    }
  } else if (!hasUpstream) {
    if (!hasPrimaryRemote) {
      if (hasOpenPr && !isAhead) {
        quickAction = THREAD_HEADER_GIT_ACTION_OPEN_PR;
        quickActionLabel = 'View PR';
      } else {
        quickActionHint = 'Add an "origin" remote before pushing or creating a PR.';
      }
    } else if (!isAhead) {
      if (hasOpenPr) {
        quickAction = THREAD_HEADER_GIT_ACTION_OPEN_PR;
        quickActionLabel = 'View PR';
      } else {
        quickActionHint = 'No local commits to push.';
      }
    } else if (hasOpenPr || isDefaultBranch) {
      quickAction = THREAD_HEADER_GIT_ACTION_PUSH;
      quickActionLabel = 'Push';
    } else if (canCreatePr) {
      quickAction = THREAD_HEADER_GIT_ACTION_CREATE_PR;
      quickActionLabel = 'Push & create PR';
    } else {
      quickActionHint = 'No local commits to push.';
    }
  } else if (isDiverged) {
    quickActionHint = 'Branch has diverged from upstream. Rebase/merge first.';
  } else if (isBehind) {
    quickAction = THREAD_HEADER_GIT_ACTION_PULL;
    quickActionLabel = 'Pull';
  } else if (isAhead) {
    if (hasOpenPr || isDefaultBranch) {
      quickAction = THREAD_HEADER_GIT_ACTION_PUSH;
      quickActionLabel = 'Push';
    } else if (canCreatePr) {
      quickAction = THREAD_HEADER_GIT_ACTION_CREATE_PR;
      quickActionLabel = 'Push & create PR';
    } else {
      quickActionHint = 'No local commits to push.';
    }
  } else if (hasOpenPr) {
    quickAction = THREAD_HEADER_GIT_ACTION_OPEN_PR;
    quickActionLabel = 'View PR';
  } else if (aheadOfDefaultCount > 0 && !isDefaultBranch) {
    quickAction = THREAD_HEADER_GIT_ACTION_CREATE_PR;
    quickActionLabel = 'Create PR';
  } else {
    quickActionHint = 'Branch is up to date. No action needed.';
  }

  return {
    isRepo: isRepo,
    isStatusKnown: status !== null,
    isDefaultBranch: isDefaultBranch,
    isBusy: isBusy,
    hasBranch: hasBranch,
    hasChanges: hasChanges,
    hasOpenPr: hasOpenPr,
    hasUpstream: hasUpstream,
    hasPrimaryRemote: hasPrimaryRemote,
    isAhead: isAhead,
    isBehind: isBehind,
    isDiverged: isDiverged,
    aheadOfDefaultCount: aheadOfDefaultCount,
    canCommit: canCommit,
    canCommitPush: canCommitPush,
    canCommitPushCreatePr: canCommitPushCreatePr,
    canPush: canPush,
    canCreatePr: canCreatePr,
    canPull: canPull,
    canInitRepo: canInitRepo,
    quickAction: quickAction,
    quickActionLabel: quickActionLabel,
    quickActionHint: quickActionHint,
    quickActionNeedsDefaultBranchConfirm: threadHeaderGitActionNeedsDefaultBranchConfirm(
      quickAction,
      isDefaultBranch,
    ),
  };
}

/**
 * iOS `requiresDefaultBranchConfirmation`: push and change-request actions write to the
 * repository's default branch, so the user has to confirm them explicitly.
 */
export function threadHeaderGitActionNeedsDefaultBranchConfirm(
  action: string,
  isDefaultBranch: boolean,
): boolean {
  if (!isDefaultBranch) {
    return false;
  }
  return (
    action === THREAD_HEADER_GIT_ACTION_PUSH ||
    action === THREAD_HEADER_GIT_ACTION_CREATE_PR ||
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH ||
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR
  );
}

/**
 * The server rejects `featureBranch` for actions without a commit step
 * ("Feature-branch checkout is only supported for commit actions"), so only the commit
 * family may create a branch while it runs.
 */
export function threadHeaderGitActionAllowsFeatureBranch(action: string): boolean {
  return (
    action === THREAD_HEADER_GIT_ACTION_COMMIT ||
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH ||
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR
  );
}

/** iOS `getGitActionDisabledReason`: why one menu entry is greyed out. */
export function threadHeaderGitDisabledReason(
  menu: ThreadHeaderGitMenuState,
  action: string,
): string {
  if (menu.isBusy) {
    return 'Git action in progress.';
  }
  if (!menu.isStatusKnown) {
    return 'Git status is unavailable.';
  }
  if (!menu.isRepo) {
    return 'This workspace is not a git repository.';
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT) {
    return menu.hasChanges
      ? 'Commit is currently unavailable.'
      : 'Worktree is clean. Make changes before committing.';
  }
  if (
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH ||
    action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR
  ) {
    if (!menu.hasBranch) {
      return 'Detached HEAD: checkout a branch before pushing.';
    }
    if (menu.isBehind) {
      return 'Branch is behind upstream. Pull/rebase before pushing.';
    }
    if (!menu.hasUpstream && !menu.hasPrimaryRemote) {
      return 'Add an "origin" remote before pushing.';
    }
    if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR && menu.hasOpenPr) {
      return 'This branch already has an open PR.';
    }
    if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR && menu.isDefaultBranch) {
      return 'Create a feature branch before opening a PR.';
    }
    return 'Commit is currently unavailable.';
  }
  if (action === THREAD_HEADER_GIT_ACTION_PUSH) {
    if (!menu.hasBranch) {
      return 'Detached HEAD: checkout a branch before pushing.';
    }
    if (menu.hasChanges) {
      return 'Commit or stash local changes before pushing.';
    }
    if (menu.isBehind) {
      return 'Branch is behind upstream. Pull/rebase before pushing.';
    }
    if (!menu.hasUpstream && !menu.hasPrimaryRemote) {
      return 'Add an "origin" remote before pushing.';
    }
    if (!menu.isAhead) {
      return 'No local commits to push.';
    }
    return 'Push is currently unavailable.';
  }
  if (action === THREAD_HEADER_GIT_ACTION_CREATE_PR) {
    if (menu.hasOpenPr) {
      return 'This branch already has an open PR.';
    }
    if (!menu.hasBranch) {
      return 'Detached HEAD: checkout a branch before creating a PR.';
    }
    if (menu.isDefaultBranch) {
      return 'Create a feature branch before opening a PR.';
    }
    if (!menu.hasUpstream && !menu.hasPrimaryRemote) {
      return 'Add an "origin" remote before creating a PR.';
    }
    if (menu.aheadOfDefaultCount <= 0) {
      return 'No local commits to include in a PR.';
    }
    if (menu.isBehind) {
      return 'Branch is behind upstream. Pull/rebase before creating a PR.';
    }
    return 'Create PR is currently unavailable.';
  }
  if (action === THREAD_HEADER_GIT_ACTION_PULL) {
    if (menu.isDiverged) {
      return 'Branch has diverged from upstream. Rebase/merge first.';
    }
    if (menu.hasChanges) {
      return 'Commit or stash local changes before pulling.';
    }
    if (!menu.isBehind) {
      return 'Branch is not behind upstream.';
    }
    return 'Pull is currently unavailable.';
  }
  return 'This action is unavailable.';
}

function unwrapThreadHeaderChunk(chunk: object): object[] {
  const wrapper: ChunkBatchWrapper = chunk as ChunkBatchWrapper;
  if (Array.isArray(wrapper.values)) {
    return wrapper.values;
  }
  if (Array.isArray(wrapper.items)) {
    return wrapper.items;
  }
  return [chunk];
}

function parseGitActionResult(raw: RawGitActionResult | undefined): ThreadHeaderGitActionResult {
  const result: ThreadHeaderGitActionResult = {
    branch: '',
    prUrl: '',
    title: '',
    description: '',
  };
  if (raw === undefined) {
    return result;
  }
  const branch: RawGitActionBranch | undefined = raw.branch;
  if (branch !== undefined && typeof branch.name === 'string' && branch.name.length > 0) {
    result.branch = branch.name;
  }
  const pr: RawGitActionPr | undefined = raw.pr;
  if (pr !== undefined && typeof pr.url === 'string' && pr.url.length > 0) {
    result.prUrl = pr.url;
  }
  const toast: RawGitActionToast | undefined = raw.toast;
  if (toast !== undefined) {
    if (typeof toast.title === 'string') {
      result.title = toast.title;
    }
    if (typeof toast.description === 'string') {
      result.description = toast.description;
    }
    const cta: RawGitActionToastCta | undefined = toast.cta;
    if (
      cta !== undefined &&
      cta.kind === 'open_pr' &&
      typeof cta.url === 'string' &&
      cta.url.length > 0 &&
      result.prUrl.length === 0
    ) {
      result.prUrl = cta.url;
    }
  }
  return result;
}

export class ThreadHeaderStore {
  private readonly client: RpcClient;
  private subscription: RpcSubscription<object> | null = null;
  private cwdValue: string = '';
  private localValue: ThreadHeaderGitLocal | null = null;
  private remoteValue: ThreadHeaderGitRemote | null = null;
  private errorValue: string = '';
  private busyValue: boolean = false;
  private progressValue: string = '';
  private actionCounter: number = 0;
  private changeHandler: (() => void) | null = null;

  constructor(client: RpcClient) {
    this.client = client;
  }

  /** Starts (or restarts) the VCS status stream for the thread's workspace root. */
  watch(cwd: string): void {
    const normalized: string = cwd.trim();
    if (normalized === this.cwdValue && this.subscription !== null) {
      return;
    }
    this.interruptSubscription();
    this.cwdValue = normalized;
    this.localValue = null;
    this.remoteValue = null;
    this.errorValue = '';
    this.progressValue = '';
    if (normalized.length === 0) {
      this.emitChange();
      return;
    }

    const payload: VcsStatusSubscriptionPayload = { cwd: normalized, includeRemote: true };
    let created: RpcSubscription<object> | null = null;
    try {
      created = this.client.subscribe<object>(METHOD_SUBSCRIBE_VCS_STATUS, payload);
    } catch (caught) {
      this.errorValue = formatErrorMessage(caught as Object);
      this.emitChange();
      return;
    }
    if (created === null) {
      return;
    }
    const sub: RpcSubscription<object> = created;
    this.subscription = sub;
    sub.onChunk((chunk: object): void => {
      if (this.subscription !== sub) {
        return;
      }
      const values: object[] = unwrapThreadHeaderChunk(chunk);
      let changed: boolean = false;
      for (let i: number = 0; i < values.length; i++) {
        if (this.applyEvent(values[i])) {
          changed = true;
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
        this.emitChange();
      })
      .catch((caught: Object): void => {
        if (this.subscription !== sub) {
          return;
        }
        this.subscription = null;
        this.errorValue = formatErrorMessage(caught);
        this.emitChange();
      });
  }

  /** Stops the stream. Safe to call when nothing is watched. */
  unwatch(): void {
    this.interruptSubscription();
    this.cwdValue = '';
  }

  status(): ThreadHeaderGitStatus | null {
    const local: ThreadHeaderGitLocal | null = this.localValue;
    if (local === null) {
      return null;
    }
    return mergeThreadHeaderGitStatus(local, this.remoteValue);
  }

  error(): string {
    return this.errorValue;
  }

  /** True while a Git action runs; the menu greys out every write entry. */
  isBusy(): boolean {
    return this.busyValue;
  }

  /** The running action's phase or hook output, empty when nothing runs. */
  progressLabel(): string {
    return this.progressValue;
  }

  /** One view owns the store at a time, so a later owner replaces the earlier handler. */
  setOnChange(handler: () => void): void {
    this.changeHandler = handler;
  }

  /** `vcs.pull` for the watched workspace. Only called from an explicit menu tap. */
  async pull(): Promise<void> {
    const cwd: string = this.cwdValue;
    if (cwd.length === 0) {
      throw new Error('This thread has no workspace folder to pull.');
    }
    const payload: VcsPullPayload = { cwd: cwd };
    this.errorValue = '';
    await this.client.request(METHOD_VCS_PULL, payload);
  }

  /** `vcs.refreshStatus` for the watched workspace; the result replaces the streamed halves. */
  async refreshStatus(): Promise<ThreadHeaderGitStatus | null> {
    const cwd: string = this.cwdValue;
    if (cwd.length === 0) {
      throw new Error('This thread has no workspace folder to refresh.');
    }
    const payload: VcsRefreshStatusPayload = { cwd: cwd };
    this.errorValue = '';
    const raw: object = await this.client.request(METHOD_VCS_REFRESH_STATUS, payload);
    // `VcsRefreshStatusResult` flattens the local and the remote halves into one object,
    // so the same parsers read it.
    this.localValue = parseThreadHeaderGitLocal(raw);
    this.remoteValue = parseThreadHeaderGitRemote(raw);
    this.emitChange();
    return this.status();
  }

  /** `vcs.init` for the watched workspace. Only called from an explicit menu tap. */
  async initRepo(): Promise<void> {
    const cwd: string = this.cwdValue;
    if (cwd.length === 0) {
      throw new Error('This thread has no workspace folder to initialize.');
    }
    if (this.busyValue) {
      throw new Error('Another Git action is already running.');
    }
    const payload: VcsInitPayload = { cwd: cwd };
    this.busyValue = true;
    this.progressValue = 'Initializing Git…';
    this.errorValue = '';
    this.emitChange();
    try {
      await this.client.request(METHOD_VCS_INIT, payload);
      await this.refreshStatus();
    } catch (caught) {
      const message: string = formatErrorMessage(caught as Object);
      this.errorValue = message;
      throw new Error(message);
    } finally {
      this.busyValue = false;
      this.progressValue = '';
      this.emitChange();
    }
  }

  /**
   * `git.runStackedAction` for the watched workspace. The RPC is a stream: it reports the
   * action's phases and ends with `action_finished` or `action_failed`.
   */
  async runStackedAction(input: ThreadHeaderGitActionInput): Promise<ThreadHeaderGitActionResult> {
    const cwd: string = this.cwdValue;
    if (cwd.length === 0) {
      throw new Error('This thread has no workspace folder.');
    }
    const commitMessage: string =
      input.commitMessage !== undefined ? input.commitMessage.trim() : '';
    const threadId: string = input.threadId !== undefined ? input.threadId.trim() : '';
    const projectId: string = input.projectId !== undefined ? input.projectId.trim() : '';
    const payload: GitRunStackedActionPayload = {
      actionId: this.nextActionId(),
      cwd: cwd,
      action: input.action,
      commitMessage: commitMessage.length > 0 ? commitMessage : undefined,
      featureBranch: input.featureBranch === true ? true : undefined,
      threadId: threadId.length > 0 ? threadId : undefined,
      projectId: projectId.length > 0 ? projectId : undefined,
    };
    this.busyValue = true;
    this.progressValue = '';
    this.errorValue = '';
    this.emitChange();
    try {
      const result: ThreadHeaderGitActionResult = await this.consumeStackedAction(payload);
      return result;
    } catch (caught) {
      const message: string = formatErrorMessage(caught as Object);
      this.errorValue = message;
      throw new Error(message);
    } finally {
      this.busyValue = false;
      this.progressValue = '';
      this.emitChange();
    }
  }

  private nextActionId(): string {
    this.actionCounter += 1;
    return `harmony-git-action:${this.actionCounter}:${Date.now()}`;
  }

  private consumeStackedAction(
    payload: GitRunStackedActionPayload,
  ): Promise<ThreadHeaderGitActionResult> {
    return new Promise<ThreadHeaderGitActionResult>(
      (resolve: (value: ThreadHeaderGitActionResult) => void, reject: (reason: Error) => void): void => {
        let created: RpcSubscription<object> | null = null;
        try {
          created = this.client.subscribe<object>(METHOD_GIT_RUN_STACKED_ACTION, payload);
        } catch (caught) {
          reject(new Error(formatErrorMessage(caught as Object)));
          return;
        }
        if (created === null) {
          reject(new Error('Could not start the Git action.'));
          return;
        }
        const sub: RpcSubscription<object> = created;
        let settled: boolean = false;
        sub.onChunk((chunk: object): void => {
          const event: RawGitActionProgressEvent = chunk as RawGitActionProgressEvent;
          const kind: string = typeof event.kind === 'string' ? event.kind : '';
          if (kind === 'action_finished') {
            settled = true;
            resolve(parseGitActionResult(event.result));
            return;
          }
          if (kind === 'action_failed') {
            settled = true;
            const message: string =
              typeof event.message === 'string' && event.message.length > 0
                ? event.message
                : 'Git action failed.';
            reject(new Error(message));
            return;
          }
          if (kind === 'phase_started') {
            const label: string = typeof event.label === 'string' ? event.label : '';
            if (label.length > 0) {
              this.progressValue = label;
              this.emitChange();
            }
            return;
          }
          if (kind === 'hook_output') {
            const text: string = typeof event.text === 'string' ? event.text : '';
            if (text.length > 0) {
              this.progressValue = text;
              this.emitChange();
            }
          }
        });
        sub.done
          .then((): void => {
            if (!settled) {
              reject(new Error('Git action ended without a result.'));
            }
          })
          .catch((caught: Object): void => {
            if (!settled) {
              settled = true;
              reject(new Error(formatErrorMessage(caught)));
            }
          });
      },
    );
  }

  private applyEvent(raw: object): boolean {
    const event: RawVcsStatusEvent = raw as RawVcsStatusEvent;
    const tag: string = typeof event._tag === 'string'
      ? event._tag
      : typeof event.type === 'string'
        ? event.type
        : '';
    if (tag === 'snapshot') {
      this.localValue = event.local !== undefined ? parseThreadHeaderGitLocal(event.local) : null;
      this.remoteValue = event.remote !== undefined ? parseThreadHeaderGitRemote(event.remote) : null;
      return true;
    }
    if (tag === 'localUpdated' && event.local !== undefined) {
      this.localValue = parseThreadHeaderGitLocal(event.local);
      return true;
    }
    if (tag === 'remoteUpdated') {
      this.remoteValue = event.remote !== undefined ? parseThreadHeaderGitRemote(event.remote) : null;
      return true;
    }
    return false;
  }

  private interruptSubscription(): void {
    const sub: RpcSubscription<object> | null = this.subscription;
    this.subscription = null;
    if (sub !== null) {
      sub.interrupt();
    }
  }

  private emitChange(): void {
    if (this.changeHandler !== null) {
      this.changeHandler();
    }
  }
}
