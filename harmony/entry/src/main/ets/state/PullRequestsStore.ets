import { RpcClient } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import { EnvironmentApi } from '../net/EnvironmentApi';
import { parseUnifiedDiff, ParsedDiffFile, ParsedDiffLine } from './DiffStore';

/**
 * Pull request list store: `pullRequests.list` answers with entries the server has already
 * filtered by state/involvement/filters/query. The store keeps the current page, parses the
 * wire defensively (older servers omit optional fields), and fetches `pullRequests.listStats`
 * for rows whose additions/deletions never arrived.
 */
const METHOD_PULL_REQUESTS_LIST: string = 'pullRequests.list';
const METHOD_PULL_REQUESTS_LIST_STATS: string = 'pullRequests.listStats';
const METHOD_PULL_REQUESTS_INVALIDATE: string = 'pullRequests.invalidate';
const METHOD_PULL_REQUESTS_DETAIL: string = 'pullRequests.detail';
const METHOD_PULL_REQUESTS_ACTIVITY: string = 'pullRequests.activity';
const METHOD_PULL_REQUESTS_STACK: string = 'pullRequests.stack';
const METHOD_PULL_REQUESTS_COMMENT: string = 'pullRequests.comment';
const METHOD_PULL_REQUESTS_SUBMIT_REVIEW: string = 'pullRequests.submitReview';
const METHOD_PULL_REQUESTS_RUN_ACTION: string = 'pullRequests.runAction';

export const PR_LIST_PAGE_SIZE: number = 30;
export const PR_LIST_MAX_LIMIT: number = 500;

export type PullRequestListState = 'all' | 'open' | 'closed' | 'merged';
export type PullRequestInvolvement = 'all' | 'reviewing' | 'authored';
export type PullRequestSort = 'updated' | 'created' | 'oldest';

export interface PullRequestActorView {
  login: string;
  avatarUrl: string;
  isBot: boolean;
}

export interface PullRequestLabelView {
  name: string;
  color: string;
}

export interface PullRequestStackView {
  position: number;
  size: number;
}

/** One pull request row as the view consumes it. Fields are flat so row equality stays cheap. */
export interface PullRequestEntryView {
  provider: string;
  host: string;
  projectId: string;
  projectTitle: string;
  repository: string;
  number: number;
  title: string;
  url: string;
  author: PullRequestActorView | null;
  headBranch: string;
  baseBranch: string;
  state: string;
  isDraft: boolean;
  mergeability: string;
  additions: number;
  deletions: number;
  createdAt: string;
  updatedAt: string;
  viewerReviewRequested: boolean;
  labels: PullRequestLabelView[];
  reviewDecision: string;
  checksState: string;
  visibility: string;
  stackPosition: number;
  stackSize: number;
}

export interface PullRequestFiltersView {
  draft: string;
  review: string;
  checks: string;
  author: string;
  labels: string[][];
  excludedLabels: string[];
}

export interface PullRequestListControls {
  state: PullRequestListState;
  involvement: PullRequestInvolvement;
  sort: PullRequestSort;
  projectId: string;
  filters: PullRequestFiltersView;
}

export interface PullRequestProviderView {
  host: string;
  kind: string;
  searchesOnHost: boolean;
  configured: boolean;
  detail: string;
  projectCount: number;
  projectIds: string[];
}

export interface PullRequestProjectErrorView {
  projectId: string;
  projectTitle: string;
  message: string;
}

export interface PullRequestListPage {
  entries: PullRequestEntryView[];
  viewers: Record<string, string>;
  providers: PullRequestProviderView[];
  errors: PullRequestProjectErrorView[];
  truncated: boolean;
  nextCursors: Record<string, string>;
}

export interface PullRequestFacets {
  labels: string[];
  labelColors: Record<string, string>;
  authors: string[];
}

export interface PullRequestQuery {
  text: string;
  filters: PullRequestFiltersView;
}

/** Identifies one change request; `host` is empty when the server picks its own default. */
export interface PullRequestRefInput {
  projectId: string;
  repository: string;
  number: number;
  host: string;
}

/** The verdicts the contract accepts for a review. */
export type PullRequestReviewVerdict = 'comment' | 'approve' | 'request-changes';

export interface PullRequestCheckView {
  name: string;
  status: string;
  description: string;
  required: boolean;
  /** Stands for checks the host could not list; nothing waits on it. */
  placeholder: boolean;
  /** The check's page on the provider; empty when the host gives none (contracts pullRequest.ts:114-124). */
  url: string;
}

export interface PullRequestCommentView {
  id: string;
  kind: string;
  author: PullRequestActorView | null;
  body: string;
  createdAt: string;
  path: string;
  reviewState: string;
}

export interface PullRequestThreadCommentView {
  id: string;
  author: PullRequestActorView | null;
  body: string;
  createdAt: string;
}

export interface PullRequestReviewThreadView {
  id: string;
  /** Empty for a thread on the change request as a whole. */
  path: string;
  line: number;
  side: string;
  isResolved: boolean;
  isOutdated: boolean;
  comments: PullRequestThreadCommentView[];
}

export interface PullRequestCommitView {
  oid: string;
  messageHeadline: string;
  committedDate: string;
  author: string;
}

/** What the host supports; a capability the host never reports is simply absent. */
export interface PullRequestCapabilitiesView {
  diff: boolean;
  comment: boolean;
  actions: string[];
  mergeMethods: string[];
  updateMethods: string[];
  deleteBranch: boolean;
  reviewVerdicts: string[];
  canReplyToThreads: boolean;
  canResolveThreads: boolean;
  canRequestReviewers: boolean;
  canEditDescription: boolean;
  canSetLabels: boolean;
  /** The host reports stacks (iOS usePullRequestStack.ts:20-22). */
  stacks: boolean;
}

/** What this viewer may do; unreported permissions are granted by the server. */
export interface PullRequestViewerPermissionsView {
  actions: string[];
  comment: boolean;
  resolve: boolean;
  verdicts: string[];
  requestReviewers: boolean;
  updateMethods: string[];
}

export interface PullRequestMergeCapabilitiesView {
  merge: boolean;
  squash: boolean;
  rebase: boolean;
  fastForward: boolean;
}

/** The change request itself plus its conversation feed, as one screen consumes it. */
export interface PullRequestChangedFileView {
  path: string;
  /** added | modified | removed | renamed */
  status: string;
  additions: number;
  deletions: number;
  /** Unified-diff stub for QA fixture / offline preview; empty when host has no patch. */
  patch: string;
}

export interface PullRequestDetailData {
  provider: string;
  projectId: string;
  projectTitle: string;
  workspaceRoot: string;
  repository: string;
  number: number;
  title: string;
  body: string;
  url: string;
  author: PullRequestActorView | null;
  state: string;
  isDraft: boolean;
  mergeability: string;
  baseComparison: string;
  behindBy: number;
  additions: number;
  deletions: number;
  changedFiles: number;
  headBranch: string;
  baseBranch: string;
  headSha: string;
  createdAt: string;
  updatedAt: string;
  mergedAt: string;
  closedAt: string;
  /** 'true', 'false' or '' when the host does not report auto-merge state. */
  autoMergeEnabled: string;
  autoMergeMethod: string;
  workflowApprovalsRequired: number;
  visibility: string;
  /** Stack membership from the detail (contracts pullRequest.ts:552-553); 0 when not in a stack. */
  stackPosition: number;
  stackSize: number;
  reviewers: PullRequestActorView[];
  labels: PullRequestLabelView[];
  checks: PullRequestCheckView[];
  capabilities: PullRequestCapabilitiesView;
  viewerPermissions: PullRequestViewerPermissionsView;
  mergeCapabilities: PullRequestMergeCapabilitiesView;
  comments: PullRequestCommentView[];
  commentCount: number;
  commentsTruncated: boolean;
  reviewThreads: PullRequestReviewThreadView[];
  commits: PullRequestCommitView[];
  changedFileEntries: PullRequestChangedFileView[];
}

/** One action to run on a change request; empty fields are left out of the request. */
export interface PullRequestActionPayload {
  action: string;
  mergeMethod: string;
  updateMethod: string;
  expectedHeadSha: string;
}

interface PullRequestListFiltersWire {
  draft?: 'only' | 'hide';
  review?: 'approved' | 'changes-requested' | 'review-required' | 'none';
  checks?: 'passing' | 'failing';
  author?: string;
  labels?: string[][];
  excludedLabels?: string[];
}

/** The list request as it goes on the wire; `nextPullRequestListInput` builds the next one. */
export interface PullRequestListInputWire {
  state: PullRequestListState;
  involvement: PullRequestInvolvement;
  filters?: PullRequestListFiltersWire;
  projectId?: string;
  query?: string;
  limit: number;
  cursors?: Record<string, string>;
}

interface RawPullRequestActor {
  login?: string;
  avatarUrl?: string;
  isBot?: boolean;
}

interface RawPullRequestLabel {
  name?: string;
  color?: string;
}

interface RawPullRequestStack {
  position?: number;
  size?: number;
}

interface RawPullRequestEntry {
  provider?: string;
  host?: string;
  projectId?: string;
  projectTitle?: string;
  repository?: string;
  number?: number;
  title?: string;
  url?: string;
  author?: RawPullRequestActor | null;
  headBranch?: string;
  baseBranch?: string;
  state?: string;
  isDraft?: boolean;
  mergeability?: string;
  additions?: number;
  deletions?: number;
  createdAt?: string;
  updatedAt?: string;
  viewerReviewRequested?: boolean;
  labels?: RawPullRequestLabel[];
  reviewDecision?: string;
  checksState?: string;
  visibility?: string;
  stack?: RawPullRequestStack;
}

interface RawPullRequestProvider {
  host?: string;
  kind?: string;
  searchesOnHost?: boolean;
  configured?: boolean;
  detail?: string;
  projectCount?: number;
  projectIds?: string[];
}

interface RawPullRequestProjectError {
  projectId?: string;
  projectTitle?: string;
  message?: string;
}

interface RawPullRequestListResult {
  viewers?: Record<string, string>;
  providers?: RawPullRequestProvider[];
  entries?: RawPullRequestEntry[];
  errors?: RawPullRequestProjectError[];
  truncated?: boolean;
  nextCursors?: Record<string, string>;
}

interface RawPullRequestDiffStat {
  projectId?: string;
  repository?: string;
  number?: number;
  additions?: number;
  deletions?: number;
}

interface RawPullRequestStatsResult {
  stats?: RawPullRequestDiffStat[];
}

/** The reference every detail and interaction request carries. */
interface PullRequestRefWire {
  projectId: string;
  repository: string;
  number: number;
  host?: string;
}

interface RawPullRequestCheck {
  name?: string;
  status?: string;
  description?: string | null;
  url?: string | null;
  required?: boolean;
  placeholder?: boolean;
}

interface RawPullRequestComment {
  id?: string;
  kind?: string;
  author?: RawPullRequestActor | null;
  body?: string;
  createdAt?: string;
  path?: string | null;
  reviewState?: string | null;
}

interface RawPullRequestThreadComment {
  id?: string;
  author?: RawPullRequestActor | null;
  body?: string;
  createdAt?: string;
}

interface RawPullRequestReviewThread {
  id?: string;
  path?: string | null;
  line?: number | null;
  side?: string;
  isResolved?: boolean;
  isOutdated?: boolean;
  comments?: RawPullRequestThreadComment[];
}

interface RawPullRequestCommit {
  oid?: string;
  messageHeadline?: string;
  committedDate?: string;
  authors?: RawPullRequestActor[];
}

interface RawPullRequestReviewCapabilities {
  inlineComment?: boolean;
  rangeComment?: boolean;
  reply?: boolean;
  resolve?: boolean;
  verdicts?: string[];
}

interface RawPullRequestReviewerCapabilities {
  request?: boolean;
  listCandidates?: boolean;
  searchCandidates?: boolean;
}

interface RawPullRequestEditCapabilities {
  changeRequest?: boolean;
  comment?: boolean;
  maintainerEdits?: boolean;
}

interface RawPullRequestCapabilities {
  diff?: boolean;
  comment?: boolean;
  actions?: string[];
  mergeMethods?: string[];
  deleteBranch?: boolean;
  updateMethods?: string[];
  search?: boolean;
  reactions?: boolean;
  review?: RawPullRequestReviewCapabilities;
  reviewers?: RawPullRequestReviewerCapabilities;
  edit?: RawPullRequestEditCapabilities;
  labels?: boolean;
  stacks?: boolean;
}

interface RawPullRequestViewerPermissions {
  actions?: string[];
  comment?: boolean;
  resolve?: boolean;
  verdicts?: string[];
  requestReviewers?: boolean;
  updateMethods?: string[];
  labels?: boolean;
  editChangeRequest?: boolean;
  maintainerEdits?: boolean;
}

interface RawPullRequestDetail {
  provider?: string;
  capabilities?: RawPullRequestCapabilities;
  viewerPermissions?: RawPullRequestViewerPermissions;
  mergeCapabilities?: Record<string, Object>;
  projectId?: string;
  projectTitle?: string;
  workspaceRoot?: string;
  repository?: string;
  number?: number;
  title?: string;
  body?: string;
  url?: string;
  author?: RawPullRequestActor | null;
  state?: string;
  isDraft?: boolean;
  mergeability?: string;
  baseComparison?: string;
  behindBy?: number;
  additions?: number;
  deletions?: number;
  changedFiles?: number;
  headBranch?: string;
  baseBranch?: string;
  headSha?: string;
  createdAt?: string;
  updatedAt?: string;
  mergedAt?: string | null;
  closedAt?: string | null;
  autoMergeEnabled?: boolean;
  autoMergeMethod?: string;
  workflowApprovalsRequired?: number;
  visibility?: string;
  stack?: RawPullRequestStack | null;
  reviewers?: RawPullRequestActor[];
  labels?: RawPullRequestLabel[];
  checks?: RawPullRequestCheck[];
}

interface RawPullRequestActivity {
  comments?: RawPullRequestComment[];
  commentCount?: number;
  commentsTruncated?: boolean;
  reviewThreads?: RawPullRequestReviewThread[];
  overviewThreads?: RawPullRequestReviewThread[];
  commits?: RawPullRequestCommit[];
}

/** The review verdict the contract accepts; `comments` stays empty for a summary review. */
interface PullRequestReviewCommentDraftWire {
  path: string;
  oldPath?: string;
  body: string;
}

interface PullRequestCommentWire {
  projectId: string;
  repository: string;
  number: number;
  host?: string;
  body: string;
}

interface PullRequestSubmitReviewWire {
  projectId: string;
  repository: string;
  number: number;
  host?: string;
  expectedHeadSha?: string;
  verdict: PullRequestReviewVerdict;
  body: string;
  comments: PullRequestReviewCommentDraftWire[];
}

interface PullRequestActionWire {
  projectId: string;
  repository: string;
  number: number;
  host?: string;
  action: string;
  mergeMethod?: string;
  updateMethod?: string;
  expectedHeadSha?: string;
}

export interface PullRequestStatsRef {
  projectId: string;
  repository: string;
  number: number;
}

interface PullRequestListStatsPayload {
  refs: PullRequestStatsRef[];
}

interface PullRequestDiffStat {
  projectId: string;
  repository: string;
  number: number;
  additions: number;
  deletions: number;
}

function asString(value: Object | undefined): string {
  return typeof value === 'string' ? value : '';
}

function asNumber(value: Object | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

function asBoolean(value: Object | undefined): boolean {
  return value === true;
}

/** The wire marks "absent" as null, which the loose readers above cannot take. */
function asNullableString(value: string | null | undefined): string {
  return typeof value === 'string' ? value : '';
}

function asNullableNumber(value: number | null | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

/** Auto-merge is optional, so an unreported state stays distinct from a reported 'false'. */
function asAutoMergeState(value: boolean | undefined): string {
  if (value === true) {
    return 'true';
  }
  if (value === false) {
    return 'false';
  }
  return '';
}

export function formatErrorMessage(caught: Object | undefined): string {
  if (typeof caught === 'string') {
    return caught;
  }
  if (caught instanceof Error) {
    return caught.message.length > 0 ? caught.message : `${caught}`;
  }
  return `${caught}`;
}

export function pullRequestListKey(entry: PullRequestEntryView): string {
  return `${entry.host.toLowerCase()}:${entry.repository.toLowerCase()}:${entry.number}`;
}

function parsePullRequestActor(raw: RawPullRequestActor | null | undefined): PullRequestActorView | null {
  if (raw === undefined || raw === null) {
    return null;
  }
  const login: string = asString(raw.login);
  if (login.length === 0) {
    return null;
  }
  return {
    login: login,
    avatarUrl: asString(raw.avatarUrl),
    isBot: asBoolean(raw.isBot),
  };
}

function parsePullRequestLabels(raw: RawPullRequestLabel[] | undefined): PullRequestLabelView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestLabelView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const name: string = asString(raw[i].name);
    if (name.length === 0) {
      continue;
    }
    out.push({ name: name, color: asString(raw[i].color) });
  }
  return out;
}

function parsePullRequestEntry(raw: RawPullRequestEntry): PullRequestEntryView {
  const entry: PullRequestEntryView = {
    provider: asString(raw.provider),
    host: asString(raw.host),
    projectId: asString(raw.projectId),
    projectTitle: asString(raw.projectTitle),
    repository: asString(raw.repository),
    number: asNumber(raw.number),
    title: asString(raw.title),
    url: asString(raw.url),
    author: parsePullRequestActor(raw.author),
    headBranch: asString(raw.headBranch),
    baseBranch: asString(raw.baseBranch),
    state: asString(raw.state),
    isDraft: asBoolean(raw.isDraft),
    mergeability: asString(raw.mergeability),
    additions: asNumber(raw.additions),
    deletions: asNumber(raw.deletions),
    createdAt: asString(raw.createdAt),
    updatedAt: asString(raw.updatedAt),
    viewerReviewRequested: asBoolean(raw.viewerReviewRequested),
    labels: parsePullRequestLabels(raw.labels),
    reviewDecision: asString(raw.reviewDecision),
    checksState: asString(raw.checksState),
    visibility: asString(raw.visibility),
    stackPosition: raw.stack === undefined ? 0 : asNumber(raw.stack.position),
    stackSize: raw.stack === undefined ? 0 : asNumber(raw.stack.size),
  };
  if (entry.number <= 0) {
    throw new Error('Pull request row is missing a number');
  }
  if (entry.repository.length === 0) {
    throw new Error(`Pull request #${entry.number} is missing a repository`);
  }
  return entry;
}

export function parsePullRequestListResult(raw: object): PullRequestListPage {
  const wire: RawPullRequestListResult = raw as RawPullRequestListResult;
  const wireEntries: RawPullRequestEntry[] = Array.isArray(wire.entries) ? wire.entries : [];
  const entries: PullRequestEntryView[] = [];
  for (let i: number = 0; i < wireEntries.length; i++) {
    entries.push(parsePullRequestEntry(wireEntries[i]));
  }
  const viewers: Record<string, string> = {};
  if (wire.viewers !== undefined && wire.viewers !== null) {
    const keys: string[] = Object.keys(wire.viewers);
    for (let i: number = 0; i < keys.length; i++) {
      viewers[keys[i]] = asString(wire.viewers[keys[i]]);
    }
  }
  const wireProviders: RawPullRequestProvider[] = Array.isArray(wire.providers) ? wire.providers : [];
  const providers: PullRequestProviderView[] = [];
  for (let i: number = 0; i < wireProviders.length; i++) {
    const provider: RawPullRequestProvider = wireProviders[i];
    const projectIds: string[] = Array.isArray(provider.projectIds) ? provider.projectIds : [];
    providers.push({
      host: asString(provider.host),
      kind: asString(provider.kind),
      searchesOnHost: asBoolean(provider.searchesOnHost),
      configured: asBoolean(provider.configured),
      detail: asString(provider.detail),
      projectCount: asNumber(provider.projectCount),
      projectIds: projectIds,
    });
  }
  const wireErrors: RawPullRequestProjectError[] = Array.isArray(wire.errors) ? wire.errors : [];
  const errors: PullRequestProjectErrorView[] = [];
  for (let i: number = 0; i < wireErrors.length; i++) {
    errors.push({
      projectId: asString(wireErrors[i].projectId),
      projectTitle: asString(wireErrors[i].projectTitle),
      message: asString(wireErrors[i].message),
    });
  }
  return {
    entries: entries,
    viewers: viewers,
    providers: providers,
    errors: errors,
    truncated: wire.truncated === true,
    nextCursors:
      wire.nextCursors !== undefined && wire.nextCursors !== null
        ? (wire.nextCursors as Record<string, string>)
        : {},
  };
}

export function parsePullRequestStats(raw: object): PullRequestDiffStat[] {
  const wire: RawPullRequestStatsResult = raw as RawPullRequestStatsResult;
  const wireStats: RawPullRequestDiffStat[] = Array.isArray(wire.stats) ? wire.stats : [];
  const stats: PullRequestDiffStat[] = [];
  for (let i: number = 0; i < wireStats.length; i++) {
    stats.push({
      projectId: asString(wireStats[i].projectId),
      repository: asString(wireStats[i].repository),
      number: asNumber(wireStats[i].number),
      additions: asNumber(wireStats[i].additions),
      deletions: asNumber(wireStats[i].deletions),
    });
  }
  return stats;
}

function parseStringList(raw: string[] | undefined): string[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: string[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const value: string = asString(raw[i]);
    if (value.length > 0) {
      out.push(value);
    }
  }
  return out;
}

function parsePullRequestChecks(raw: RawPullRequestCheck[] | undefined): PullRequestCheckView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestCheckView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const name: string = asString(raw[i].name);
    if (name.length === 0) {
      continue;
    }
    out.push({
      name: name,
      status: asString(raw[i].status),
      description: asNullableString(raw[i].description),
      required: asBoolean(raw[i].required),
      placeholder: asBoolean(raw[i].placeholder),
      url: asNullableString(raw[i].url).trim(),
    });
  }
  return out;
}

function parsePullRequestComments(raw: RawPullRequestComment[] | undefined): PullRequestCommentView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestCommentView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    out.push({
      id: asString(raw[i].id),
      kind: asString(raw[i].kind),
      author: parsePullRequestActor(raw[i].author),
      body: asString(raw[i].body),
      createdAt: asString(raw[i].createdAt),
      path: asNullableString(raw[i].path),
      reviewState: asNullableString(raw[i].reviewState),
    });
  }
  return out;
}

function parsePullRequestThreadComments(
  raw: RawPullRequestThreadComment[] | undefined,
): PullRequestThreadCommentView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestThreadCommentView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    out.push({
      id: asString(raw[i].id),
      author: parsePullRequestActor(raw[i].author),
      body: asString(raw[i].body),
      createdAt: asString(raw[i].createdAt),
    });
  }
  return out;
}

function parsePullRequestReviewThreads(
  raw: RawPullRequestReviewThread[] | undefined,
): PullRequestReviewThreadView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestReviewThreadView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    out.push({
      id: asString(raw[i].id),
      path: asNullableString(raw[i].path),
      line: asNullableNumber(raw[i].line),
      side: asString(raw[i].side),
      isResolved: asBoolean(raw[i].isResolved),
      isOutdated: asBoolean(raw[i].isOutdated),
      comments: parsePullRequestThreadComments(raw[i].comments),
    });
  }
  return out;
}

function parsePullRequestCommits(raw: RawPullRequestCommit[] | undefined): PullRequestCommitView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: PullRequestCommitView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const rawAuthors: RawPullRequestActor[] | undefined = raw[i].authors;
    const authors: RawPullRequestActor[] =
      rawAuthors !== undefined && Array.isArray(rawAuthors) ? rawAuthors : [];
    let author: string = '';
    for (let j: number = 0; j < authors.length; j++) {
      const login: string = asString(authors[j].login);
      if (login.length > 0) {
        author = login;
        break;
      }
    }
    out.push({
      oid: asString(raw[i].oid),
      messageHeadline: asString(raw[i].messageHeadline),
      committedDate: asString(raw[i].committedDate),
      author: author,
    });
  }
  return out;
}

/** The merge capabilities carry a `fast-forward` key, which is not an ArkTS identifier. */
function parseMergeCapabilities(raw: Record<string, Object> | undefined): PullRequestMergeCapabilitiesView {
  const view: PullRequestMergeCapabilitiesView = {
    merge: false,
    squash: false,
    rebase: false,
    fastForward: false,
  };
  if (raw === undefined || raw === null) {
    return view;
  }
  view.merge = asBoolean(raw['merge']);
  view.squash = asBoolean(raw['squash']);
  view.rebase = asBoolean(raw['rebase']);
  view.fastForward = asBoolean(raw['fast-forward']);
  return view;
}

function parsePullRequestCapabilities(raw: RawPullRequestCapabilities | undefined): PullRequestCapabilitiesView {
  const review: RawPullRequestReviewCapabilities =
    raw !== undefined && raw.review !== undefined ? raw.review : {};
  const reviewers: RawPullRequestReviewerCapabilities =
    raw !== undefined && raw.reviewers !== undefined ? raw.reviewers : {};
  const edit: RawPullRequestEditCapabilities =
    raw !== undefined && raw.edit !== undefined ? raw.edit : {};
  return {
    diff: asBoolean(raw?.diff),
    comment: asBoolean(raw?.comment),
    actions: parseStringList(raw?.actions),
    mergeMethods: parseStringList(raw?.mergeMethods),
    updateMethods: parseStringList(raw?.updateMethods),
    deleteBranch: asBoolean(raw?.deleteBranch),
    reviewVerdicts: parseStringList(review.verdicts),
    canReplyToThreads: asBoolean(review.reply),
    canResolveThreads: asBoolean(review.resolve),
    canRequestReviewers: asBoolean(reviewers.request),
    canEditDescription: asBoolean(edit.changeRequest),
    canSetLabels: asBoolean(raw?.labels),
    stacks: asBoolean(raw?.stacks),
  };
}

function parsePullRequestViewerPermissions(
  raw: RawPullRequestViewerPermissions | undefined,
): PullRequestViewerPermissionsView {
  return {
    actions: parseStringList(raw?.actions),
    comment: asBoolean(raw?.comment),
    resolve: asBoolean(raw?.resolve),
    verdicts: parseStringList(raw?.verdicts),
    requestReviewers: asBoolean(raw?.requestReviewers),
    updateMethods: parseStringList(raw?.updateMethods),
  };
}

/** Reads `pullRequests.detail`; the conversation feed arrives separately from the activity read. */
export function parsePullRequestDetail(raw: object): PullRequestDetailData {
  const wire: RawPullRequestDetail = raw as RawPullRequestDetail;
  const reviewers: RawPullRequestActor[] = Array.isArray(wire.reviewers) ? wire.reviewers : [];
  const actors: PullRequestActorView[] = [];
  for (let i: number = 0; i < reviewers.length; i++) {
    const actor: PullRequestActorView | null = parsePullRequestActor(reviewers[i]);
    if (actor !== null) {
      actors.push(actor);
    }
  }
  return {
    provider: asString(wire.provider),
    projectId: asString(wire.projectId),
    projectTitle: asString(wire.projectTitle),
    workspaceRoot: asString(wire.workspaceRoot),
    repository: asString(wire.repository),
    number: asNumber(wire.number),
    title: asString(wire.title),
    body: asString(wire.body),
    url: asString(wire.url),
    author: parsePullRequestActor(wire.author),
    state: asString(wire.state),
    isDraft: asBoolean(wire.isDraft),
    mergeability: asString(wire.mergeability),
    baseComparison: asString(wire.baseComparison),
    behindBy: asNumber(wire.behindBy),
    additions: asNumber(wire.additions),
    deletions: asNumber(wire.deletions),
    changedFiles: asNumber(wire.changedFiles),
    headBranch: asString(wire.headBranch),
    baseBranch: asString(wire.baseBranch),
    headSha: asString(wire.headSha),
    createdAt: asString(wire.createdAt),
    updatedAt: asString(wire.updatedAt),
    mergedAt: asNullableString(wire.mergedAt),
    closedAt: asNullableString(wire.closedAt),
    autoMergeEnabled: asAutoMergeState(wire.autoMergeEnabled),
    autoMergeMethod: asString(wire.autoMergeMethod),
    workflowApprovalsRequired: asNumber(wire.workflowApprovalsRequired),
    visibility: asString(wire.visibility),
    stackPosition: wire.stack === undefined || wire.stack === null ? 0 : asNumber(wire.stack.position),
    stackSize: wire.stack === undefined || wire.stack === null ? 0 : asNumber(wire.stack.size),
    reviewers: actors,
    labels: parsePullRequestLabels(wire.labels),
    checks: parsePullRequestChecks(wire.checks),
    capabilities: parsePullRequestCapabilities(wire.capabilities),
    viewerPermissions: parsePullRequestViewerPermissions(wire.viewerPermissions),
    mergeCapabilities: parseMergeCapabilities(wire.mergeCapabilities),
    comments: [],
    commentCount: 0,
    commentsTruncated: false,
    reviewThreads: [],
    commits: [],
    changedFileEntries: [],
  };
}

/** Folds `pullRequests.activity` into the detail the screen renders. */
export function applyPullRequestActivity(
  detail: PullRequestDetailData,
  raw: object,
): PullRequestDetailData {
  const wire: RawPullRequestActivity = raw as RawPullRequestActivity;
  const threads: PullRequestReviewThreadView[] = parsePullRequestReviewThreads(wire.reviewThreads);
  const overview: PullRequestReviewThreadView[] = parsePullRequestReviewThreads(wire.overviewThreads);
  for (let i: number = 0; i < overview.length; i++) {
    threads.push(overview[i]);
  }
  return {
    provider: detail.provider,
    projectId: detail.projectId,
    projectTitle: detail.projectTitle,
    workspaceRoot: detail.workspaceRoot,
    repository: detail.repository,
    number: detail.number,
    title: detail.title,
    body: detail.body,
    url: detail.url,
    author: detail.author,
    state: detail.state,
    isDraft: detail.isDraft,
    mergeability: detail.mergeability,
    baseComparison: detail.baseComparison,
    behindBy: detail.behindBy,
    additions: detail.additions,
    deletions: detail.deletions,
    changedFiles: detail.changedFiles,
    headBranch: detail.headBranch,
    baseBranch: detail.baseBranch,
    headSha: detail.headSha,
    createdAt: detail.createdAt,
    updatedAt: detail.updatedAt,
    mergedAt: detail.mergedAt,
    closedAt: detail.closedAt,
    autoMergeEnabled: detail.autoMergeEnabled,
    autoMergeMethod: detail.autoMergeMethod,
    workflowApprovalsRequired: detail.workflowApprovalsRequired,
    visibility: detail.visibility,
    stackPosition: detail.stackPosition,
    stackSize: detail.stackSize,
    reviewers: detail.reviewers,
    labels: detail.labels,
    checks: detail.checks,
    capabilities: detail.capabilities,
    viewerPermissions: detail.viewerPermissions,
    mergeCapabilities: detail.mergeCapabilities,
    comments: parsePullRequestComments(wire.comments),
    commentCount: asNumber(wire.commentCount),
    commentsTruncated: asBoolean(wire.commentsTruncated),
    reviewThreads: threads,
    commits: parsePullRequestCommits(wire.commits),
    changedFileEntries: detail.changedFileEntries,
  };
}

function buildPullRequestRefWire(ref: PullRequestRefInput): PullRequestRefWire {
  const wire: PullRequestRefWire = {
    projectId: ref.projectId,
    repository: ref.repository,
    number: ref.number,
  };
  if (ref.host.length > 0) {
    wire.host = ref.host;
  }
  return wire;
}

/** ArkTS forbids object literals with quoted keys, so the qualifier tables are functions. */
function resolveReviewFilter(value: string): string {
  if (value === 'approved') {
    return 'approved';
  }
  if (value === 'changes-requested' || value === 'changes_requested') {
    return 'changes-requested';
  }
  if (value === 'required' || value === 'review-required') {
    return 'review-required';
  }
  if (value === 'none') {
    return 'none';
  }
  return '';
}

function resolveChecksFilter(value: string): string {
  if (value === 'success' || value === 'passing') {
    return 'passing';
  }
  if (value === 'failure' || value === 'failing') {
    return 'failing';
  }
  return '';
}

/**
 * Parses qualifiers typed in the search field. Mirrors the mobile client: `label:`, `author:`,
 * `draft:`, `review:` and `checks:` narrow the list; anything else stays as search text.
 */
export function parsePullRequestQuery(query: string): PullRequestQuery {
  const filters: PullRequestFiltersView = {
    draft: '',
    review: '',
    checks: '',
    author: '',
    labels: [],
    excludedLabels: [],
  };
  const textParts: string[] = [];
  const normalized: string = query.replace(/\s+/g, ' ').trim();
  const tokens: string[] = normalized.length === 0 ? [] : normalized.split(' ');
  for (let i: number = 0; i < tokens.length; i++) {
    const token: string = tokens[i];
    if (token.length === 0) {
      continue;
    }
    if (!token.includes(':')) {
      textParts.push(token);
      continue;
    }
    const negated: boolean = token.startsWith('-');
    const body: string = negated ? token.substring(1) : token;
    const separator: number = body.indexOf(':');
    const key: string = body.substring(0, separator).toLowerCase();
    const value: string = body.substring(separator + 1).trim();
    if (key === 'label') {
      if (value.length === 0) {
        continue;
      }
      if (negated) {
        filters.excludedLabels.push(value);
      } else {
        filters.labels.push([value]);
      }
      continue;
    }
    if (key === 'author') {
      if (!negated && value.length > 0) {
        filters.author = value;
      }
      continue;
    }
    if (key === 'draft') {
      if (value === 'true' || value === 'false') {
        filters.draft = (value === 'true') !== negated ? 'only' : 'hide';
      }
      continue;
    }
    if (key === 'review') {
      const review: string = resolveReviewFilter(value.toLowerCase());
      if (!negated && review.length > 0) {
        filters.review = review;
      }
      continue;
    }
    if (key === 'checks' || key === 'status') {
      const checks: string = resolveChecksFilter(value.toLowerCase());
      if (!negated && checks.length > 0) {
        filters.checks = checks;
      }
      continue;
    }
    // GitHub-only qualifiers that the list host answers itself.
    if (
      key === 'is' ||
      key === 'state' ||
      key === 'repo' ||
      key === 'org' ||
      key === 'user' ||
      key === 'sort' ||
      key === 'archived' ||
      key === 'archived:'
    ) {
      continue;
    }
    textParts.push(token);
  }
  return { text: textParts.join(' ').slice(0, 200), filters: filters };
}

/** Typed filters win over menu filters, like the mobile client's filter merge. */
export function mergePullRequestFilters(
  menu: PullRequestFiltersView,
  typed: PullRequestFiltersView,
): PullRequestFiltersView {
  return {
    draft: typed.draft.length > 0 ? typed.draft : menu.draft,
    review: typed.review.length > 0 ? typed.review : menu.review,
    checks: typed.checks.length > 0 ? typed.checks : menu.checks,
    author: typed.author.length > 0 ? typed.author : menu.author,
    labels: typed.labels.length > 0 ? typed.labels : menu.labels,
    excludedLabels:
      typed.excludedLabels.length > 0 ? typed.excludedLabels : menu.excludedLabels,
  };
}

export function buildPullRequestListInput(
  controls: PullRequestListControls,
  query: string,
): PullRequestListInputWire {
  const parsed: PullRequestQuery = parsePullRequestQuery(query);
  const filters: PullRequestFiltersView = mergePullRequestFilters(controls.filters, parsed.filters);
  const wireFilters: PullRequestListFiltersWire = {};
  if (filters.draft === 'only' || filters.draft === 'hide') {
    wireFilters.draft = filters.draft;
  }
  if (
    filters.review === 'approved' ||
    filters.review === 'changes-requested' ||
    filters.review === 'review-required' ||
    filters.review === 'none'
  ) {
    wireFilters.review = filters.review;
  }
  if (filters.checks === 'passing' || filters.checks === 'failing') {
    wireFilters.checks = filters.checks;
  }
  if (filters.author.length > 0) {
    wireFilters.author = filters.author;
  }
  if (filters.labels.length > 0) {
    wireFilters.labels = filters.labels;
  }
  if (filters.excludedLabels.length > 0) {
    wireFilters.excludedLabels = filters.excludedLabels;
  }
  const input: PullRequestListInputWire = {
    state: controls.state,
    involvement: controls.involvement,
    limit: PR_LIST_PAGE_SIZE,
  };
  if (wireFilters.draft !== undefined || wireFilters.review !== undefined ||
    wireFilters.checks !== undefined || wireFilters.author !== undefined ||
    wireFilters.labels !== undefined || wireFilters.excludedLabels !== undefined) {
    input.filters = wireFilters;
  }
  if (controls.projectId.length > 0) {
    input.projectId = controls.projectId;
  }
  if (parsed.text.length > 0) {
    input.query = parsed.text;
  }
  return input;
}

/** The page facts the next-page rule reads; a full page satisfies it. */
export interface PullRequestListPageCursor {
  truncated: boolean;
  nextCursors: Record<string, string>;
}

export function nextPullRequestListInput(
  page: PullRequestListPageCursor,
  input: PullRequestListInputWire,
): PullRequestListInputWire | null {
  if (Object.keys(page.nextCursors).length > 0) {
    const next: PullRequestListInputWire = {
      state: input.state,
      involvement: input.involvement,
      limit: PR_LIST_PAGE_SIZE,
      cursors: page.nextCursors,
    };
    if (input.filters !== undefined) {
      next.filters = input.filters;
    }
    if (input.projectId !== undefined) {
      next.projectId = input.projectId;
    }
    if (input.query !== undefined) {
      next.query = input.query;
    }
    return next;
  }
  if (page.truncated && input.limit < PR_LIST_MAX_LIMIT) {
    const next: PullRequestListInputWire = {
      state: input.state,
      involvement: input.involvement,
      limit: Math.min(input.limit + PR_LIST_PAGE_SIZE, PR_LIST_MAX_LIMIT),
    };
    if (input.filters !== undefined) {
      next.filters = input.filters;
    }
    if (input.projectId !== undefined) {
      next.projectId = input.projectId;
    }
    if (input.query !== undefined) {
      next.query = input.query;
    }
    return next;
  }
  return null;
}

/** Merge page two into page one: dedupe by host/repo/number, newest update wins. */
export function mergePullRequestEntries(
  previous: PullRequestEntryView[],
  incoming: PullRequestEntryView[],
): PullRequestEntryView[] {
  const merged: Map<string, PullRequestEntryView> = new Map();
  for (let i: number = 0; i < previous.length; i++) {
    merged.set(pullRequestListKey(previous[i]), previous[i]);
  }
  for (let i: number = 0; i < incoming.length; i++) {
    const key: string = pullRequestListKey(incoming[i]);
    const held: PullRequestEntryView | undefined = merged.get(key);
    if (held === undefined || incoming[i].updatedAt >= held.updatedAt) {
      merged.set(key, incoming[i]);
    }
  }
  const out: PullRequestEntryView[] = [];
  merged.forEach((entry: PullRequestEntryView) => {
    out.push(entry);
  });
  return out.sort((left: PullRequestEntryView, right: PullRequestEntryView): number =>
    right.updatedAt.localeCompare(left.updatedAt),
  );
}

function normalize(value: string): string {
  return value.toLowerCase().trim();
}

function matchesSearchText(entry: PullRequestEntryView, words: string[]): boolean {
  const text: string =
    `${entry.repository} #${entry.number} ${entry.title} ${entry.author?.login ?? ''} ` +
    `${entry.headBranch} ${entry.baseBranch} ` +
    `${entry.labels.map((label: PullRequestLabelView): string => label.name).join(' ')}`;
  const haystack: string = text.toLowerCase();
  for (let i: number = 0; i < words.length; i++) {
    if (!haystack.includes(words[i])) {
      return false;
    }
  }
  return true;
}

/** The viewer the list host reported for the row's host; '' when it reported none. */
export function pullRequestViewerForHost(viewers: Record<string, string>, host: string): string {
  const target: string = host.toLowerCase();
  const keys: string[] = Object.keys(viewers);
  for (let i: number = 0; i < keys.length; i++) {
    if (keys[i].toLowerCase() === target) {
      const value: string = viewers[keys[i]];
      if (value.length > 0) {
        return value;
      }
    }
  }
  return '';
}

/** `me` and `@me` both name the viewer, like the contract's author-filter resolver. */
function isMeAuthorFilter(value: string): boolean {
  const trimmed: string = value.trim().toLowerCase();
  return trimmed === 'me' || trimmed === '@me';
}

/**
 * Client-side refinement of the server's rows: state, project, involvement, draft/review/checks,
 * author and label groups. Text search runs only for hosts that do not search server-side.
 */
export function filterPullRequestEntries(
  entries: PullRequestEntryView[],
  controls: PullRequestListControls,
  viewers: Record<string, string>,
  query: string,
  localSearchHosts: Set<string>,
): PullRequestEntryView[] {
  const parsed: PullRequestQuery = parsePullRequestQuery(query);
  const filters: PullRequestFiltersView = mergePullRequestFilters(controls.filters, parsed.filters);
  const words: string[] = parsed.text.toLowerCase().split(/\s+/).filter((word: string): boolean =>
    word.length > 0,
  );
  const out: PullRequestEntryView[] = [];
  for (let i: number = 0; i < entries.length; i++) {
    const entry: PullRequestEntryView = entries[i];
    // Each host names its own viewer, so the row's host decides who "me" is.
    const viewerRaw: string = pullRequestViewerForHost(viewers, entry.host);
    const viewer: string = normalize(viewerRaw);
    if (controls.state !== 'all' && entry.state !== controls.state) {
      continue;
    }
    if (controls.projectId.length > 0 && entry.projectId !== controls.projectId) {
      continue;
    }
    if (controls.involvement === 'reviewing' && !entry.viewerReviewRequested) {
      continue;
    }
    if (
      controls.involvement === 'authored' &&
      (viewer.length === 0 || normalize(entry.author?.login ?? '') !== viewer)
    ) {
      continue;
    }
    if ((filters.draft === 'only' && !entry.isDraft) || (filters.draft === 'hide' && entry.isDraft)) {
      continue;
    }
    if (filters.author.length > 0) {
      const author: string =
        isMeAuthorFilter(filters.author) && viewerRaw.length > 0 ? viewerRaw : filters.author;
      if (normalize(entry.author?.login ?? '') !== normalize(author)) {
        continue;
      }
    }
    if (filters.review.length > 0 && entry.reviewDecision.length > 0 &&
      entry.reviewDecision !== filters.review) {
      continue;
    }
    if (filters.review === 'none' && entry.reviewDecision.length > 0) {
      continue;
    }
    if (filters.checks.length > 0 && entry.checksState.length > 0 &&
      entry.checksState !== filters.checks) {
      continue;
    }
    const labelNames: Set<string> = new Set();
    for (let j: number = 0; j < entry.labels.length; j++) {
      labelNames.add(normalize(entry.labels[j].name));
    }
    let labelMismatch: boolean = false;
    for (let g: number = 0; g < filters.labels.length; g++) {
      const group: string[] = filters.labels[g];
      let hasAny: boolean = false;
      for (let m: number = 0; m < group.length; m++) {
        if (labelNames.has(normalize(group[m]))) {
          hasAny = true;
          break;
        }
      }
      if (!hasAny) {
        labelMismatch = true;
        break;
      }
    }
    if (labelMismatch) {
      continue;
    }
    let excluded: boolean = false;
    for (let e: number = 0; e < filters.excludedLabels.length; e++) {
      if (labelNames.has(normalize(filters.excludedLabels[e]))) {
        excluded = true;
        break;
      }
    }
    if (excluded) {
      continue;
    }
    if (words.length > 0 && localSearchHosts.has(entry.host) && !matchesSearchText(entry, words)) {
      continue;
    }
    out.push(entry);
  }
  return out;
}

export function sortPullRequestEntries(
  entries: PullRequestEntryView[],
  sort: PullRequestSort,
): PullRequestEntryView[] {
  const sorted: PullRequestEntryView[] = entries.slice();
  sorted.sort((left: PullRequestEntryView, right: PullRequestEntryView): number => {
    if (sort === 'created') {
      return right.createdAt.localeCompare(left.createdAt);
    }
    if (sort === 'oldest') {
      return left.updatedAt.localeCompare(right.updatedAt);
    }
    return right.updatedAt.localeCompare(left.updatedAt);
  });
  return sorted;
}

export function pullRequestFacets(entries: PullRequestEntryView[]): PullRequestFacets {
  const labels: Set<string> = new Set();
  const authors: Set<string> = new Set();
  const labelColors: Record<string, string> = {};
  for (let i: number = 0; i < entries.length; i++) {
    const entry: PullRequestEntryView = entries[i];
    for (let j: number = 0; j < entry.labels.length; j++) {
      const label: PullRequestLabelView = entry.labels[j];
      labels.add(label.name);
      const color: string = pullRequestLabelColor(label.color);
      if (color.length > 0 && labelColors[label.name.toLowerCase()] === undefined) {
        labelColors[label.name.toLowerCase()] = color;
      }
    }
    if (entry.author !== null && entry.author.login.length > 0) {
      authors.add(entry.author.login);
    }
  }
  const labelList: string[] = [];
  labels.forEach((label: string) => {
    labelList.push(label);
  });
  const authorList: string[] = [];
  authors.forEach((author: string) => {
    authorList.push(author);
  });
  return {
    labels: labelList.sort((left: string, right: string): number => left.localeCompare(right)),
    labelColors: labelColors,
    authors: authorList.sort((left: string, right: string): number => left.localeCompare(right)),
  };
}

function withPullRequestDiffStat(
  entry: PullRequestEntryView,
  additions: number,
  deletions: number,
): PullRequestEntryView {
  return {
    provider: entry.provider,
    host: entry.host,
    projectId: entry.projectId,
    projectTitle: entry.projectTitle,
    repository: entry.repository,
    number: entry.number,
    title: entry.title,
    url: entry.url,
    author: entry.author,
    headBranch: entry.headBranch,
    baseBranch: entry.baseBranch,
    state: entry.state,
    isDraft: entry.isDraft,
    mergeability: entry.mergeability,
    additions: additions,
    deletions: deletions,
    createdAt: entry.createdAt,
    updatedAt: entry.updatedAt,
    viewerReviewRequested: entry.viewerReviewRequested,
    labels: entry.labels,
    reviewDecision: entry.reviewDecision,
    checksState: entry.checksState,
    visibility: entry.visibility,
    stackPosition: entry.stackPosition,
    stackSize: entry.stackSize,
  };
}

/** Normalizes a wire label color to `#RRGGBB`; returns '' for unusable values. */
export function pullRequestLabelColor(color: string): string {
  const hex: string = color.replace(/^#/, '');
  return hex.length === 6 && /^[0-9a-fA-F]{6}$/.test(hex) ? `#${hex}` : '';
}


/** Device QA only: inject one clickable PR when AppStorage t3PrQaFixture is true. */
const PR_QA_FIXTURE_NUMBER: number = 9001;
const PR_QA_FIXTURE_PROJECT: string = 'qa-fixture';
const PR_QA_FIXTURE_REPO: string = 'qiuz/t3code-qa-fixture';

interface PrQaFixtureCommentState {
  id: string;
  body: string;
  createdAt: string;
  kind: string;
  reviewState: string;
}

const prQaFixtureCommentsLive: PrQaFixtureCommentState[] = [];

function readPrQaFixtureComments(): PrQaFixtureCommentState[] {
  if (prQaFixtureCommentsLive.length > 0) {
    return prQaFixtureCommentsLive.slice();
  }
  return readPrQaFixtureCommentsFromStorage();
}

function readPrQaFixtureCommentsFromStorage(): PrQaFixtureCommentState[] {
  const out: PrQaFixtureCommentState[] = [];
  try {
    const raw: string = AppStorage.get<string>('t3PrQaFixtureComments') ?? '';
    if (raw.length === 0) {
      return out;
    }
    const lines: string[] = raw.split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const line: string = lines[i];
      if (line.length === 0) {
        continue;
      }
      const parts: string[] = line.split('\t');
      if (parts.length < 5) {
        continue;
      }
      out.push({
        id: parts[0],
        body: parts[1],
        createdAt: parts[2],
        kind: parts[3],
        reviewState: parts[4],
      });
    }
  } catch (_caught) {
  }
  return out;
}

function writePrQaFixtureComments(items: PrQaFixtureCommentState[]): void {
  const lines: string[] = [];
  for (let i: number = 0; i < items.length; i++) {
    const item: PrQaFixtureCommentState = items[i];
    lines.push(`${item.id}\t${item.body}\t${item.createdAt}\t${item.kind}\t${item.reviewState}`);
  }
  try {
    AppStorage.setOrCreate('t3PrQaFixtureComments', lines.join('\n'));
  } catch (_caught) {
  }
}

function appendPrQaFixtureComment(item: PrQaFixtureCommentState): void {
  prQaFixtureCommentsLive.push(item);
  writePrQaFixtureComments(prQaFixtureCommentsLive.slice());
}

function isPrQaFixtureEnabled(): boolean {
  try {
    return AppStorage.get<boolean>('t3PrQaFixture') === true;
  } catch (_caught) {
    return false;
  }
}

function makePrQaFixtureEntry(): PullRequestEntryView {
  const now: string = new Date().toISOString();
  return {
    provider: 'github',
    host: 'github.com',
    projectId: PR_QA_FIXTURE_PROJECT,
    projectTitle: 'QA Fixture',
    repository: PR_QA_FIXTURE_REPO,
    number: PR_QA_FIXTURE_NUMBER,
    title: 'R10 QA: Harmony PR write path',
    url: 'https://github.com/qiuz/t3code-qa-fixture/pull/9001',
    author: { login: 'qiuz', avatarUrl: '', isBot: false },
    headBranch: 'feat-harmony-pr-fixture',
    baseBranch: 'main',
    state: 'open',
    isDraft: false,
    mergeability: 'mergeable',
    additions: 12,
    deletions: 3,
    createdAt: now,
    updatedAt: now,
    viewerReviewRequested: true,
    labels: [{ name: 'qa-fixture', color: '5319E7' }],
    reviewDecision: 'review-required',
    checksState: 'passing',
    visibility: 'private',
    stackPosition: 0,
    stackSize: 0,
  };
}

function mapPrQaFixtureComments(): PullRequestCommentView[] {
  const items: PrQaFixtureCommentState[] = prQaFixtureCommentsLive.length > 0 ?
    prQaFixtureCommentsLive : readPrQaFixtureCommentsFromStorage();
  const out: PullRequestCommentView[] = [];
  for (let i: number = 0; i < items.length; i++) {
    const item: PrQaFixtureCommentState = items[i];
    out.push({
      id: item.id,
      kind: item.kind,
      author: { login: 'qiuz', avatarUrl: '', isBot: false },
      body: item.body,
      createdAt: item.createdAt,
      path: '',
      reviewState: item.reviewState,
    });
  }
  return out;
}

function makePrQaFixtureDetail(entry: PullRequestEntryView): PullRequestDetailData {
  return {
    provider: entry.provider,
    projectId: entry.projectId,
    projectTitle: entry.projectTitle,
    workspaceRoot: '',
    repository: entry.repository,
    number: entry.number,
    title: entry.title,
    body: 'Isolated QA fixture for Harmony review/comment write-path screenshots. Not a real forge PR.',
    url: entry.url,
    author: entry.author,
    state: entry.state,
    isDraft: entry.isDraft,
    mergeability: entry.mergeability,
    baseComparison: 'up-to-date',
    behindBy: 0,
    additions: entry.additions,
    deletions: entry.deletions,
    changedFiles: 2,
    headBranch: entry.headBranch,
    baseBranch: entry.baseBranch,
    headSha: 'fixtureheadsha0001',
    createdAt: entry.createdAt,
    updatedAt: entry.updatedAt,
    mergedAt: '',
    closedAt: '',
    autoMergeEnabled: 'false',
    autoMergeMethod: '',
    workflowApprovalsRequired: 0,
    visibility: entry.visibility,
  stackPosition: entry.stackPosition,
  stackSize: entry.stackSize,
    reviewers: [],
    labels: entry.labels,
    checks: [{ name: 'ci', status: 'success', description: 'fixture', required: true, placeholder: false, url: '' }],
    capabilities: {
      diff: true,
      comment: true,
      actions: ['merge'],
      mergeMethods: ['squash', 'merge'],
      updateMethods: [],
      deleteBranch: false,
      reviewVerdicts: ['comment', 'approve', 'request-changes'],
      canReplyToThreads: true,
      canResolveThreads: false,
      canRequestReviewers: false,
      canEditDescription: false,
      canSetLabels: false,
      stacks: false,
    },
    viewerPermissions: {
      actions: ['merge'],
      comment: true,
      resolve: false,
      verdicts: ['comment', 'approve', 'request-changes'],
      requestReviewers: false,
      updateMethods: [],
    },
    mergeCapabilities: { merge: true, squash: true, rebase: false, fastForward: false },
    comments: mapPrQaFixtureComments(),
    commentCount: mapPrQaFixtureComments().length,
    commentsTruncated: false,
    reviewThreads: [{
      id: 'qa-thread-1',
      path: 'harmony/entry/src/main/ets/pages/ThreadFiles.ets',
      line: 971,
      side: 'RIGHT',
      isResolved: false,
      isOutdated: false,
      comments: [{
        id: 'qa-thread-c1',
        author: { login: 'qiuz', avatarUrl: '', isBot: false },
        body: 'Fixture inline note: open Files tab to review the stub patch.',
        createdAt: entry.createdAt,
      }],
    }],
    commits: [
      { oid: 'fixtureheadsha0001', messageHeadline: 'fixture: deepen PR files path', committedDate: entry.createdAt, author: 'qiuz' },
      { oid: 'fixtureheadsha0000', messageHeadline: 'fixture: seed QA PR', committedDate: entry.createdAt, author: 'qiuz' },
    ],
    changedFileEntries: [
      {
        path: 'harmony/entry/src/main/ets/pages/ThreadFiles.ets',
        status: 'modified',
        additions: 8,
        deletions: 2,
        patch: '@@ -960,6 +960,12 @@\n   private async openPreview(row: FilesRowView): Promise<void> {\n+    if (isMarkdownPreviewPath(row.path)) {\n+      await this.openMarkdownPreview(store, row.path, row.name);\n+      return;\n+    }\n     if (isVideoPreviewPath(row.path)) {\n',
      },
      {
        path: 'docs/qa-fixture-notes.md',
        status: 'added',
        additions: 4,
        deletions: 0,
        patch: '@@ -0,0 +1,4 @@\n+# QA fixture notes\n+\n+Use Settings → Voice → QA PR fixture, then open PR #9001 → Files.\n',
      },
    ],
  };
}


/** Maps git letter badges from parseUnifiedDiff onto the Files-tab status labels. */
function diffChangeStatus(changeType: string): string {
  if (changeType === 'A') {
    return 'added';
  }
  if (changeType === 'D') {
    return 'removed';
  }
  if (changeType === 'R' || changeType === 'C') {
    return 'renamed';
  }
  return 'modified';
}

/** Rebuilds a short unified-diff body the Files sheet can show for one parsed file. */
function rebuildFilePatch(file: ParsedDiffFile): string {
  const parts: string[] = [];
  parts.push(`diff --git a/${file.oldPath.length > 0 ? file.oldPath : file.path} b/${file.path}`);
  for (let i: number = 0; i < file.lines.length; i++) {
    const line: ParsedDiffLine = file.lines[i];
    if (line.kind === 'hunk') {
      parts.push(line.text);
    } else if (line.kind === 'add') {
      parts.push(`+${line.text}`);
    } else if (line.kind === 'del') {
      parts.push(`-${line.text}`);
    } else {
      parts.push(` ${line.text}`);
    }
  }
  return parts.join('\n');
}

interface RawPullRequestDiffPage {
  patch?: string;
  truncated?: boolean;
  nextCursor?: string | null;
}

const PR_DIFF_MAX_PAGES: number = 5;

interface PullRequestDiffRequestBody {
  projectId: string;
  repository: string;
  number: number;
  host?: string;
  cursor?: string;
}


function isPrQaFixtureRef(ref: PullRequestRefInput): boolean {
  return ref.projectId === PR_QA_FIXTURE_PROJECT &&
    ref.repository === PR_QA_FIXTURE_REPO &&
    ref.number === PR_QA_FIXTURE_NUMBER;
}

export class PullRequestsStore {
  private readonly client: RpcClient;
  /** Optional HTTP env API; when present, Files tab can load real changed-file lists via /api/pull-requests/diff. */
  private readonly environmentApi: EnvironmentApi | null;
  private entries: PullRequestEntryView[] = [];
  private viewers: Record<string, string> = {};
  private providers: PullRequestProviderView[] = [];
  private projectErrors: PullRequestProjectErrorView[] = [];
  private nextCursors: Record<string, string> = {};
  private truncated: boolean = false;
  private limit: number = PR_LIST_PAGE_SIZE;
  private loading: boolean = false;
  private refreshing: boolean = false;
  private loadingMore: boolean = false;
  private loadMoreError: string = '';
  private errorMessage: string = '';
  private requestGeneration: number = 0;
  private changeHandlers: Array<() => void> = [];

  constructor(client: RpcClient, environmentApi: EnvironmentApi | null = null) {
    this.client = client;
    this.environmentApi = environmentApi;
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

  entriesView(): PullRequestEntryView[] {
    return this.entries;
  }

  providersView(): PullRequestProviderView[] {
    return this.providers;
  }

  errorsView(): PullRequestProjectErrorView[] {
    return this.projectErrors;
  }

  viewersView(): Record<string, string> {
    return this.viewers;
  }

  /** Login of the viewer the list host reports, '' when none was reported. */
  viewerLogin(): string {
    const keys: string[] = Object.keys(this.viewers);
    for (let i: number = 0; i < keys.length; i++) {
      if (this.viewers[keys[i]].length > 0) {
        return this.viewers[keys[i]];
      }
    }
    return '';
  }

  /** Hosts whose provider answers text search itself, so local text filtering is redundant. */
  localSearchHosts(): Set<string> {
    const hosts: Set<string> = new Set();
    for (let i: number = 0; i < this.providers.length; i++) {
      if (!this.providers[i].searchesOnHost) {
        hosts.add(this.providers[i].host);
      }
    }
    return hosts;
  }

  nextCursorsView(): Record<string, string> {
    return this.nextCursors;
  }

  limitView(): number {
    return this.limit;
  }

  /** Mirrors `nextPullRequestListInput`: cursors first, then a wider page, up to the cap. */
  hasMore(): boolean {
    if (Object.keys(this.nextCursors).length > 0) {
      return true;
    }
    return this.truncated && this.limit < PR_LIST_MAX_LIMIT;
  }

  isLoading(): boolean {
    return this.loading;
  }

  isRefreshing(): boolean {
    return this.refreshing;
  }

  isLoadingMore(): boolean {
    return this.loadingMore;
  }

  getLoadMoreError(): string {
    return this.loadMoreError;
  }

  getError(): string {
    return this.errorMessage;
  }

  async load(controls: PullRequestListControls, query: string): Promise<void> {
    const generation: number = ++this.requestGeneration;
    this.loading = true;
    this.errorMessage = '';
    this.emitChange();
    try {
      const input: PullRequestListInputWire = buildPullRequestListInput(controls, query);
      const raw: object = await this.client.request(METHOD_PULL_REQUESTS_LIST, input);
      if (generation !== this.requestGeneration) {
        return;
      }
      const page: PullRequestListPage = parsePullRequestListResult(raw);
      let entries: PullRequestEntryView[] = page.entries;
      if (isPrQaFixtureEnabled() && entries.length === 0) {
        entries = [makePrQaFixtureEntry()];
      }
      this.entries = entries;
      this.viewers = page.viewers;
      this.providers = page.providers;
      this.projectErrors = page.errors;
      this.nextCursors = page.nextCursors;
      this.truncated = page.truncated;
      this.limit = input.limit;
      this.loading = false;
      this.emitChange();
      void this.loadStats(entries);
    } catch (caught) {
      if (generation !== this.requestGeneration) {
        return;
      }
      this.loading = false;
      if (isPrQaFixtureEnabled()) {
        this.entries = [makePrQaFixtureEntry()];
        this.errorMessage = '';
      } else {
        this.errorMessage = formatErrorMessage(caught as Object);
      }
      this.emitChange();
    }
  }

  async refresh(controls: PullRequestListControls, query: string): Promise<void> {
    const generation: number = ++this.requestGeneration;
    this.refreshing = true;
    this.errorMessage = '';
    this.emitChange();
    try {
      // Best-effort: a failed invalidate must not stop the re-read.
      try {
        await this.client.request(METHOD_PULL_REQUESTS_INVALIDATE, EMPTY_PAYLOAD);
      } catch (_caught) {
      }
      const input: PullRequestListInputWire = buildPullRequestListInput(controls, query);
      const raw: object = await this.client.request(METHOD_PULL_REQUESTS_LIST, input);
      if (generation !== this.requestGeneration) {
        return;
      }
      const page: PullRequestListPage = parsePullRequestListResult(raw);
      this.entries = page.entries;
      this.viewers = page.viewers;
      this.providers = page.providers;
      this.projectErrors = page.errors;
      this.nextCursors = page.nextCursors;
      this.truncated = page.truncated;
      this.limit = input.limit;
      this.refreshing = false;
      this.emitChange();
      void this.loadStats(page.entries);
    } catch (caught) {
      if (generation !== this.requestGeneration) {
        return;
      }
      this.refreshing = false;
      this.errorMessage = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  async loadMore(controls: PullRequestListControls, query: string): Promise<void> {
    if (this.loading || this.refreshing || this.loadingMore) {
      return;
    }
    const current: PullRequestListInputWire = buildPullRequestListInput(controls, query);
    current.limit = this.limit;
    const cursor: PullRequestListPageCursor = {
      truncated: this.truncated,
      nextCursors: this.nextCursors,
    };
    const input: PullRequestListInputWire | null = nextPullRequestListInput(cursor, current);
    if (input === null) {
      return;
    }
    const generation: number = ++this.requestGeneration;
    this.loadingMore = true;
    this.loadMoreError = '';
    this.emitChange();
    try {
      const raw: object = await this.client.request(METHOD_PULL_REQUESTS_LIST, input);
      if (generation !== this.requestGeneration) {
        this.loadingMore = false;
        return;
      }
      const page: PullRequestListPage = parsePullRequestListResult(raw);
      this.entries = mergePullRequestEntries(this.entries, page.entries);
      const mergedViewers: Record<string, string> = {};
      const viewerKeys: string[] = Object.keys(this.viewers);
      for (let i: number = 0; i < viewerKeys.length; i++) {
        mergedViewers[viewerKeys[i]] = this.viewers[viewerKeys[i]];
      }
      const pageViewerKeys: string[] = Object.keys(page.viewers);
      for (let i: number = 0; i < pageViewerKeys.length; i++) {
        mergedViewers[pageViewerKeys[i]] = page.viewers[pageViewerKeys[i]];
      }
      this.viewers = mergedViewers;
      this.providers = page.providers;
      this.projectErrors = page.errors;
      this.nextCursors = page.nextCursors;
      this.truncated = page.truncated;
      this.limit = input.limit;
      this.loadingMore = false;
      this.emitChange();
      void this.loadStats(page.entries);
    } catch (caught) {
      if (generation !== this.requestGeneration) {
        this.loadingMore = false;
        return;
      }
      this.loadingMore = false;
      this.loadMoreError = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  /**
   * Fetches diff stats for rows still showing 0/0. One request per page of rows (capped at the
   * contract's 500 refs); failures are silent because rows keep their zero counts.
   */
  private async loadStats(entries: PullRequestEntryView[]): Promise<void> {
    const refs: PullRequestStatsRef[] = [];
    for (let i: number = 0; i < entries.length && refs.length < PR_LIST_MAX_LIMIT; i++) {
      if (entries[i].additions === 0 && entries[i].deletions === 0) {
        const ref: PullRequestStatsRef = {
          projectId: entries[i].projectId,
          repository: entries[i].repository,
          number: entries[i].number,
        };
        refs.push(ref);
      }
    }
    if (refs.length === 0) {
      return;
    }
    const generation: number = this.requestGeneration;
    try {
      const payload: PullRequestListStatsPayload = { refs: refs };
      const raw: object = await this.client.request(METHOD_PULL_REQUESTS_LIST_STATS, payload);
      if (generation !== this.requestGeneration) {
        return;
      }
      const stats: PullRequestDiffStat[] = parsePullRequestStats(raw);
      const byKey: Map<string, PullRequestDiffStat> = new Map();
      for (let i: number = 0; i < stats.length; i++) {
        byKey.set(
          `${stats[i].projectId}:${stats[i].repository.toLowerCase()}:${stats[i].number}`,
          stats[i],
        );
      }
      let changed: boolean = false;
      const next: PullRequestEntryView[] = this.entries.map(
        (entry: PullRequestEntryView): PullRequestEntryView => {
          const stat: PullRequestDiffStat | undefined = byKey.get(
            `${entry.projectId}:${entry.repository.toLowerCase()}:${entry.number}`,
          );
          if (stat === undefined || entry.additions > 0 || entry.deletions > 0) {
            return entry;
          }
          changed = true;
          return withPullRequestDiffStat(entry, stat.additions, stat.deletions);
        },
      );
      if (changed) {
        this.entries = next;
        this.emitChange();
      }
    } catch (_caught) {
      // Rows keep their zero diff counts when the stats query fails.
    }
  }

  /**
   * Reads one change request: `pullRequests.detail` for the request itself and
   * `pullRequests.activity` for its conversation feed. A failing activity read leaves the
   * detail usable with an empty conversation rather than failing the whole screen.
   */
  async loadDetail(ref: PullRequestRefInput): Promise<PullRequestDetailData> {
    if (isPrQaFixtureRef(ref)) {
      return makePrQaFixtureDetail(makePrQaFixtureEntry());
    }

    const payload: PullRequestRefWire = buildPullRequestRefWire(ref);
    const detailPromise: Promise<object> = this.client.request(METHOD_PULL_REQUESTS_DETAIL, payload);
    const activityPromise: Promise<object | null> = this.loadActivity(payload);
    const detailRaw: object = await detailPromise;
    const activityRaw: object | null = await activityPromise;
    let detail: PullRequestDetailData = parsePullRequestDetail(detailRaw);
    if (activityRaw !== null) {
      detail = applyPullRequestActivity(detail, activityRaw);
    }
    if (detail.changedFileEntries.length === 0) {
      detail = await this.enrichChangedFilesFromHostDiff(detail, ref);
    }
    return detail;
  }

  /**
   * Hosts rarely embed the changed-file list on `pullRequests.detail`. iOS fills Files from
   * `POST /api/pull-requests/diff`; Harmony mirrors that when EnvironmentApi is wired.
   * Failures leave the empty list and the Files tab's honest empty copy.
   */
  private async enrichChangedFilesFromHostDiff(
    detail: PullRequestDetailData,
    ref: PullRequestRefInput,
  ): Promise<PullRequestDetailData> {
    const api: EnvironmentApi | null = this.environmentApi;
    if (api === null) {
      return detail;
    }
    try {
      const patches: string[] = [];
      let cursor: string = '';
      for (let page: number = 0; page < PR_DIFF_MAX_PAGES; page++) {
        const body: PullRequestDiffRequestBody = {
          projectId: ref.projectId,
          repository: ref.repository,
          number: ref.number,
        };
        if (ref.host.length > 0) {
          body.host = ref.host;
        }
        if (cursor.length > 0) {
          body.cursor = cursor;
        }
        const raw: object = await api.pullRequestDiff(body);
        const wire: RawPullRequestDiffPage = raw as RawPullRequestDiffPage;
        const patch: string = typeof wire.patch === 'string' ? wire.patch : '';
        if (patch.length > 0) {
          patches.push(patch);
        }
        const next: string =
          typeof wire.nextCursor === 'string' ? wire.nextCursor.trim() : '';
        if (next.length === 0) {
          break;
        }
        cursor = next;
      }
      if (patches.length === 0) {
        return detail;
      }
      const parsed: ParsedDiffFile[] = parseUnifiedDiff(patches.join('\n'));
      if (parsed.length === 0) {
        return detail;
      }
      const entries: PullRequestChangedFileView[] = [];
      for (let i: number = 0; i < parsed.length; i++) {
        const file: ParsedDiffFile = parsed[i];
        const path: string = file.path.length > 0 ? file.path : file.oldPath;
        if (path.length === 0) {
          continue;
        }
        entries.push({
          path: path,
          status: diffChangeStatus(file.changeType),
          additions: file.additions,
          deletions: file.deletions,
          patch: rebuildFilePatch(file),
        });
      }
      if (entries.length === 0) {
        return detail;
      }
      return {
        provider: detail.provider,
        projectId: detail.projectId,
        projectTitle: detail.projectTitle,
        workspaceRoot: detail.workspaceRoot,
        repository: detail.repository,
        number: detail.number,
        title: detail.title,
        body: detail.body,
        url: detail.url,
        author: detail.author,
        state: detail.state,
        isDraft: detail.isDraft,
        mergeability: detail.mergeability,
        baseComparison: detail.baseComparison,
        behindBy: detail.behindBy,
        additions: detail.additions,
        deletions: detail.deletions,
        changedFiles: detail.changedFiles > 0 ? detail.changedFiles : entries.length,
        headBranch: detail.headBranch,
        baseBranch: detail.baseBranch,
        headSha: detail.headSha,
        createdAt: detail.createdAt,
        updatedAt: detail.updatedAt,
        mergedAt: detail.mergedAt,
        closedAt: detail.closedAt,
        autoMergeEnabled: detail.autoMergeEnabled,
        autoMergeMethod: detail.autoMergeMethod,
        workflowApprovalsRequired: detail.workflowApprovalsRequired,
        visibility: detail.visibility,
        stackPosition: detail.stackPosition,
        stackSize: detail.stackSize,
        reviewers: detail.reviewers,
        labels: detail.labels,
        checks: detail.checks,
        capabilities: detail.capabilities,
        viewerPermissions: detail.viewerPermissions,
        mergeCapabilities: detail.mergeCapabilities,
        comments: detail.comments,
        commentCount: detail.commentCount,
        commentsTruncated: detail.commentsTruncated,
        reviewThreads: detail.reviewThreads,
        commits: detail.commits,
        changedFileEntries: entries,
      };
    } catch (_caught) {
      return detail;
    }
  }

  /** Posts a conversation comment on the change request. */
  async postComment(ref: PullRequestRefInput, body: string): Promise<void> {
    const trimmed: string = body.trim();
    if (trimmed.length === 0) {
      throw new Error('Comment body is empty');
    }
    if (isPrQaFixtureRef(ref)) {
      appendPrQaFixtureComment({
        id: `qa-comment-${Date.now()}`,
        body: trimmed,
        createdAt: new Date().toISOString(),
        kind: 'issue',
        reviewState: '',
      });
      return;
    }
    const payload: PullRequestCommentWire = {
      projectId: ref.projectId,
      repository: ref.repository,
      number: ref.number,
      body: trimmed,
    };
    if (ref.host.length > 0) {
      payload.host = ref.host;
    }
    await this.client.request(METHOD_PULL_REQUESTS_COMMENT, payload);
  }

  /** Submits a review verdict; the review carries no inline comments in this client. */
  async submitReview(
    ref: PullRequestRefInput,
    verdict: PullRequestReviewVerdict,
    body: string,
    expectedHeadSha: string = '',
  ): Promise<void> {
    if (isPrQaFixtureRef(ref)) {
      const stateLabel: string = verdict === 'approve' ? 'approved' :
        (verdict === 'request-changes' ? 'changes_requested' : 'commented');
      const summary: string = body.trim().length > 0 ? body.trim() : `QA review (${verdict})`;
      appendPrQaFixtureComment({
        id: `qa-review-${Date.now()}`,
        body: summary,
        createdAt: new Date().toISOString(),
        kind: 'review',
        reviewState: stateLabel,
      });
      return;
    }
    const drafts: PullRequestReviewCommentDraftWire[] = [];
    const payload: PullRequestSubmitReviewWire = {
      projectId: ref.projectId,
      repository: ref.repository,
      number: ref.number,
      verdict: verdict,
      body: body,
      comments: drafts,
    };
    if (ref.host.length > 0) {
      payload.host = ref.host;
    }
    if (expectedHeadSha.length > 0) {
      payload.expectedHeadSha = expectedHeadSha;
    }
    await this.client.request(METHOD_PULL_REQUESTS_SUBMIT_REVIEW, payload);
  }

  /** Runs one action the host offers and this viewer is allowed to run. */
  async runAction(ref: PullRequestRefInput, action: PullRequestActionPayload): Promise<void> {
    if (action.action.length === 0) {
      throw new Error('Pull request action is empty');
    }
    if (isPrQaFixtureRef(ref)) {
      // Device QA only: accept merge/update actions locally so the Merge sheet is clickable.
      return;
    }
    const payload: PullRequestActionWire = {
      projectId: ref.projectId,
      repository: ref.repository,
      number: ref.number,
      action: action.action,
    };
    if (ref.host.length > 0) {
      payload.host = ref.host;
    }
    if (action.mergeMethod.length > 0) {
      payload.mergeMethod = action.mergeMethod;
    }
    if (action.updateMethod.length > 0) {
      payload.updateMethod = action.updateMethod;
    }
    if (action.expectedHeadSha.length > 0) {
      payload.expectedHeadSha = action.expectedHeadSha;
    }
    await this.client.request(METHOD_PULL_REQUESTS_RUN_ACTION, payload);
  }

  /**
   * The stack a change request belongs to (`pullRequests.stack`, contracts rpc.ts:1393), or null when
   * it is in none or the host cannot answer. iOS usePullRequestStack.ts:15-55.
   */
  async loadStack(ref: PullRequestRefInput): Promise<PullRequestStackDetailView | null> {
    try {
      const raw: object | null = await this.client.request(METHOD_PULL_REQUESTS_STACK, buildPullRequestRefWire(ref));
      if (raw === null || raw === undefined) {
        return null;
      }
      const wire: RawPullRequestStackDetail = raw as RawPullRequestStackDetail;
      const layersRaw: RawPullRequestStackLayer[] = Array.isArray(wire.layers) ? wire.layers : [];
      const layers: PullRequestStackLayerView[] = [];
      for (let i: number = 0; i < layersRaw.length; i++) {
        const layer: RawPullRequestStackLayer = layersRaw[i];
        layers.push({
          number: asNumber(layer.number),
          title: asString(layer.title),
          isDraft: layer.isDraft === true,
          headBranch: asString(layer.headBranch),
          state: asString(layer.state),
        });
      }
      return { base: asString(wire.base), layers: layers };
    } catch (_caught) {
      return null;
    }
  }

  private async loadActivity(payload: PullRequestRefWire): Promise<object | null> {
    try {
      return await this.client.request(METHOD_PULL_REQUESTS_ACTIVITY, payload);
    } catch (_caught) {
      // The detail still reads without its conversation feed.
      return null;
    }
  }

  dispose(): void {
    this.requestGeneration++;
    this.changeHandlers = [];
  }
}
/** One layer of a pull request stack (contracts pullRequest.ts:562-577). */
export interface PullRequestStackLayerView {
  number: number;
  title: string;
  isDraft: boolean;
  headBranch: string;
  state: string;
}

export interface PullRequestStackDetailView {
  base: string;
  layers: PullRequestStackLayerView[];
}

interface RawPullRequestStackLayer {
  number?: number;
  title?: string;
  isDraft?: boolean;
  headBranch?: string;
  state?: string;
}

interface RawPullRequestStackDetail {
  base?: string;
  layers?: RawPullRequestStackLayer[];
}
