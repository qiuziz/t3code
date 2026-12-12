import { EnvironmentApi } from '../net/EnvironmentApi';
import {
  IssueEditAuthority, IssueEditPayload, IssueEditReady, IssueEditRef, isIssueEditableRef, issueTextEditAllowed, saveIssueTextEdit,
} from '../model/IssueTextEdit';
import { RpcClient } from '../rpc/RpcClient';
import { formatErrorMessage } from '../model/ViewModels';

const METHOD_ISSUES_LIST: string = 'issues.list';
const METHOD_ISSUES_DETAIL: string = 'issues.detail';
const METHOD_ISSUES_UPDATE: string = 'issues.update';
const METHOD_ISSUES_COMMENT: string = 'issues.comment';
const METHOD_ISSUES_SET_STATE: string = 'issues.setState';

export type IssueListStateFilter = 'open' | 'closed' | 'all';
export type IssueInvolvementFilter = 'all' | 'assigned' | 'authored' | 'mentioned';

export interface IssueActorView {
  login: string;
  avatarUrl: string;
  isBot: boolean;
}

export interface IssueLabelView {
  name: string;
  color: string;
}

export interface IssueStateView {
  category: string;
  name: string;
  closeReason: string;
}

export interface IssueEntryView extends IssueEditRef {
  displayKey: string;
  title: string;
  url: string;
  author: IssueActorView | null;
  state: IssueStateView;
  createdAt: string;
  updatedAt: string;
  closedAt: string;
  assignees: IssueActorView[];
  labels: IssueLabelView[];
  commentCount: number;
  projectTitle: string;
}

export interface IssueCommentView {
  id: string;
  author: IssueActorView | null;
  body: string;
  createdAt: string;
  url: string;
}

export interface IssueViewerPermissionsView {
  setState: boolean;
  comment: boolean;
  edit: boolean;
  labels: boolean;
  assignees: boolean;
}

export interface IssueDetailData {
  entry: IssueEntryView;
  writable: boolean;
  editCapability: boolean;
  states: IssueStateView[];
  body: string;
  comments: IssueCommentView[];
  viewerPermissions: IssueViewerPermissionsView;
}

export interface IssueProjectErrorView {
  projectId: string;
  projectTitle: string;
  message: string;
}

export interface IssueListControls {
  state: IssueListStateFilter;
  involvement: IssueInvolvementFilter;
  projectId: string;
  query: string;
}

interface IssueListInputWire {
  state: IssueListStateFilter;
  involvement?: IssueInvolvementFilter;
  projectId?: string;
  query?: string;
  limit: number;
  sort: string;
}

interface IssueRefWire {
  projectId: string;
  tracker: string;
  host?: string;
  scope: string;
  key: string;
  refresh?: boolean;
}

interface IssueCommentWire {
  projectId: string;
  tracker: string;
  host?: string;
  scope: string;
  key: string;
  body: string;
}

interface IssueSetStateWire {
  projectId: string;
  tracker: string;
  host?: string;
  scope: string;
  key: string;
  state: string;
}

interface RawIssueActor {
  login?: string;
  avatarUrl?: string;
  isBot?: boolean;
}

interface RawIssueLabel {
  name?: string;
  color?: string;
}

interface RawIssueState {
  category?: string;
  name?: string;
  closeReason?: string | null;
}

interface RawIssueEntry {
  tracker?: string;
  host?: string;
  scope?: string;
  key?: string;
  displayKey?: string;
  title?: string;
  url?: string;
  author?: RawIssueActor | null;
  state?: RawIssueState;
  createdAt?: string;
  updatedAt?: string;
  closedAt?: string | null;
  assignees?: RawIssueActor[];
  labels?: RawIssueLabel[];
  commentCount?: number;
  projectId?: string;
  projectTitle?: string;
}

interface RawIssueProjectError {
  projectId?: string;
  projectTitle?: string;
  message?: string;
}

interface RawIssueListResult {
  entries?: RawIssueEntry[];
  errors?: RawIssueProjectError[];
}

interface RawIssueComment {
  id?: string;
  author?: RawIssueActor | null;
  body?: string;
  createdAt?: string;
  url?: string;
}

interface RawIssueViewerPermissions {
  setState?: boolean;
  comment?: boolean;
  edit?: boolean;
  labels?: boolean;
  assignees?: boolean;
}

interface RawIssueCapabilities {
  edit?: boolean;
}

interface RawIssueDetail extends RawIssueEntry {
  capabilities?: RawIssueCapabilities;
  writable?: boolean;
  states?: RawIssueState[];
  body?: string;
  comments?: RawIssueComment[];
  viewerPermissions?: RawIssueViewerPermissions;
}

function asStr(value: Object | null | undefined): string {
  return typeof value === 'string' ? value : '';
}

function asNum(value: Object | null | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

function asBool(value: Object | null | undefined): boolean {
  return value === true;
}

function parseActor(raw: RawIssueActor | null | undefined): IssueActorView | null {
  if (raw === undefined || raw === null) {
    return null;
  }
  const login: string = asStr(raw.login);
  if (login.length === 0) {
    return null;
  }
  return {
    login: login,
    avatarUrl: asStr(raw.avatarUrl),
    isBot: asBool(raw.isBot),
  };
}

function parseActors(raw: RawIssueActor[] | undefined): IssueActorView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: IssueActorView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const actor: IssueActorView | null = parseActor(raw[i]);
    if (actor !== null) {
      out.push(actor);
    }
  }
  return out;
}

function parseLabels(raw: RawIssueLabel[] | undefined): IssueLabelView[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const out: IssueLabelView[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const name: string = asStr(raw[i].name);
    if (name.length > 0) {
      out.push({ name: name, color: asStr(raw[i].color) });
    }
  }
  return out;
}

function parseState(raw: RawIssueState | undefined): IssueStateView {
  return {
    category: raw !== undefined ? asStr(raw.category) : 'open',
    name: raw !== undefined ? asStr(raw.name) : 'open',
    closeReason: raw !== undefined ? asStr(raw.closeReason) : '',
  };
}

function parseEntry(raw: RawIssueEntry): IssueEntryView {
  const key: string = asStr(raw.key);
  const displayKey: string = asStr(raw.displayKey);
  return {
    tracker: asStr(raw.tracker),
    host: asStr(raw.host),
    scope: asStr(raw.scope),
    key: key,
    displayKey: displayKey.length > 0 ? displayKey : (key.length > 0 ? `#${key}` : ''),
    title: asStr(raw.title),
    url: asStr(raw.url),
    author: parseActor(raw.author),
    state: parseState(raw.state),
    createdAt: asStr(raw.createdAt),
    updatedAt: asStr(raw.updatedAt),
    closedAt: asStr(raw.closedAt),
    assignees: parseActors(raw.assignees),
    labels: parseLabels(raw.labels),
    commentCount: asNum(raw.commentCount),
    projectId: asStr(raw.projectId),
    projectTitle: asStr(raw.projectTitle),
  };
}

function parseDetail(raw: object): IssueDetailData {
  const wire: RawIssueDetail = raw as RawIssueDetail;
  const states: IssueStateView[] = [];
  if (Array.isArray(wire.states)) {
    for (let i: number = 0; i < wire.states.length; i++) {
      states.push(parseState(wire.states[i]));
    }
  }
  const comments: IssueCommentView[] = [];
  if (Array.isArray(wire.comments)) {
    for (let i: number = 0; i < wire.comments.length; i++) {
      const c: RawIssueComment = wire.comments[i];
      comments.push({
        id: asStr(c.id),
        author: parseActor(c.author),
        body: asStr(c.body),
        createdAt: asStr(c.createdAt),
        url: asStr(c.url),
      });
    }
  }
  const perms: RawIssueViewerPermissions | undefined = wire.viewerPermissions;
  const entry: IssueEntryView = parseEntry(wire);
  return {
    entry: entry,
    writable: asBool(wire.writable),
    editCapability: wire.capabilities?.edit === true && isIssueEditableRef(entry) &&
      (wire.host === undefined || typeof wire.host === 'string') &&
      typeof wire.title === 'string' && wire.title.trim().length > 0 && typeof wire.body === 'string',
    states: states,
    body: asStr(wire.body),
    comments: comments,
    viewerPermissions: {
      setState: perms !== undefined ? asBool(perms.setState) : asBool(wire.writable),
      comment: perms !== undefined ? asBool(perms.comment) : asBool(wire.writable),
      edit: perms !== undefined ? asBool(perms.edit) : false,
      labels: perms !== undefined ? asBool(perms.labels) : false,
      assignees: perms !== undefined ? asBool(perms.assignees) : false,
    },
  };
}

export function issueLabelHex(color: string): string {
  const cleaned: string = color.replace(/^#/, '');
  return cleaned.length === 6 && /^[0-9a-fA-F]{6}$/.test(cleaned) ? `#${cleaned}` : '';
}

export class IssuesStore {
  private readonly client: RpcClient;
  private readonly api: EnvironmentApi | null;
  private disposed: boolean = false;
  private textEditInFlight: boolean = false;
  private entries: IssueEntryView[] = [];
  private projectErrors: IssueProjectErrorView[] = [];
  private loading: boolean = false;
  private refreshing: boolean = false;
  private errorMessage: string = '';
  private generation: number = 0;
  private changeHandlers: Array<() => void> = [];

  constructor(client: RpcClient, api: EnvironmentApi | null = null) {
    this.client = client;
    this.api = api;
  }

  onChange(handler: () => void): void {
    if (this.changeHandlers.indexOf(handler) < 0) {
      this.changeHandlers.push(handler);
    }
  }

  removeChangeHandler(handler: () => void): void {
    const idx: number = this.changeHandlers.indexOf(handler);
    if (idx >= 0) {
      this.changeHandlers.splice(idx, 1);
    }
  }

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      this.changeHandlers[i]();
    }
  }

  entriesView(): IssueEntryView[] {
    return this.entries;
  }

  errorsView(): IssueProjectErrorView[] {
    return this.projectErrors;
  }

  isLoading(): boolean {
    return this.loading;
  }

  isRefreshing(): boolean {
    return this.refreshing;
  }

  getError(): string {
    return this.errorMessage;
  }

  private buildListInput(controls: IssueListControls): IssueListInputWire {
    const input: IssueListInputWire = {
      state: controls.state,
      limit: 40,
      sort: 'updated',
    };
    if (controls.involvement !== 'all') {
      input.involvement = controls.involvement;
    }
    if (controls.projectId.length > 0) {
      input.projectId = controls.projectId;
    }
    const q: string = controls.query.trim();
    if (q.length > 0) {
      input.query = q;
    }
    return input;
  }

  async load(controls: IssueListControls, isRefresh: boolean = false): Promise<void> {
    const gen: number = ++this.generation;
    if (isRefresh) {
      this.refreshing = true;
    } else {
      this.loading = true;
    }
    this.errorMessage = '';
    this.emitChange();
    try {
      const payload: IssueListInputWire = this.buildListInput(controls);
      const raw: object = await this.client.request(METHOD_ISSUES_LIST, payload);
      if (gen !== this.generation) {
        return;
      }
      const wire: RawIssueListResult = raw as RawIssueListResult;
      const parsed: IssueEntryView[] = [];
      if (Array.isArray(wire.entries)) {
        for (let i: number = 0; i < wire.entries.length; i++) {
          parsed.push(parseEntry(wire.entries[i]));
        }
      }
      const errors: IssueProjectErrorView[] = [];
      if (Array.isArray(wire.errors)) {
        for (let i: number = 0; i < wire.errors.length; i++) {
          errors.push({
            projectId: asStr(wire.errors[i].projectId),
            projectTitle: asStr(wire.errors[i].projectTitle),
            message: asStr(wire.errors[i].message),
          });
        }
      }
      this.entries = parsed;
      this.projectErrors = errors;
      this.loading = false;
      this.refreshing = false;
      this.emitChange();
    } catch (caught) {
      if (gen !== this.generation) {
        return;
      }
      this.loading = false;
      this.refreshing = false;
      this.errorMessage = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  async loadDetail(entry: IssueEntryView, refresh: boolean = false): Promise<IssueDetailData> {
    const payload: IssueRefWire = {
      projectId: entry.projectId,
      tracker: entry.tracker,
      scope: entry.scope,
      key: entry.key,
    };
    if (entry.host.length > 0) {
      payload.host = entry.host;
    }
    if (refresh) {
      payload.refresh = true;
    }
    const raw: object = await this.client.request(METHOD_ISSUES_DETAIL, payload);
    return parseDetail(raw);
  }

  async editIssueText(entry: IssueEntryView, field: string, original: string, text: string,
    owner: () => boolean): Promise<boolean> {
    const api: EnvironmentApi | null = this.api;
    if (api === null || this.disposed || this.textEditInFlight || !owner()) return false;
    this.textEditInFlight = true;
    try {
      return await saveIssueTextEdit(entry, field, original, text,
        (): boolean => !this.disposed && owner(),
        async (): Promise<boolean> => {
          const session: IssueEditAuthority = (await api.pairedSessionState()) as IssueEditAuthority;
          return issueTextEditAllowed(session);
        },
        async (): Promise<IssueEditReady> => {
          const issue: IssueDetailData = await this.loadDetail(entry, true);
          return {
            ref: issue.entry, value: { title: issue.entry.title, body: issue.body },
            allowed: issue.writable && issue.editCapability && issue.viewerPermissions.edit,
          };
        },
        async (payload: IssueEditPayload): Promise<void> => {
          await this.client.request(METHOD_ISSUES_UPDATE, payload);
        });
    } finally {
      this.textEditInFlight = false;
    }
  }

  async postComment(entry: IssueEntryView, body: string): Promise<void> {
    const trimmed: string = body.trim();
    if (trimmed.length === 0) {
      throw new Error('Comment body is empty');
    }
    const payload: IssueCommentWire = {
      projectId: entry.projectId,
      tracker: entry.tracker,
      scope: entry.scope,
      key: entry.key,
      body: trimmed,
    };
    if (entry.host.length > 0) {
      payload.host = entry.host;
    }
    await this.client.request(METHOD_ISSUES_COMMENT, payload);
  }

  async setState(entry: IssueEntryView, stateName: string): Promise<void> {
    const payload: IssueSetStateWire = {
      projectId: entry.projectId,
      tracker: entry.tracker,
      scope: entry.scope,
      key: entry.key,
      state: stateName,
    };
    if (entry.host.length > 0) {
      payload.host = entry.host;
    }
    await this.client.request(METHOD_ISSUES_SET_STATE, payload);
  }

  dispose(): void {
    this.disposed = true;
    this.generation++;
    this.changeHandlers = [];
  }
}
