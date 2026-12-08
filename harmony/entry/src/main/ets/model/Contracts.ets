export const ORCHESTRATION_PROTOCOL_VERSION: number = 2;

/** Matches CLIENT_CAPABILITIES_QUERY_PARAM wire list in packages/contracts environment.ts. */
export const CLIENT_CAPABILITIES_VALUE: string =
  'settingsSecretReferences,httpUsageLimitSources';

export const ORCHESTRATION_PROTOCOL_QUERY_PARAM: string = 'orchestrationProtocol';
export const CLIENT_CAPABILITIES_QUERY_PARAM: string = 'clientCapabilities';

export interface ExecutionEnvironmentDescriptor {
  environmentId: string;
  label: string;
  serverVersion: string;
  orchestrationProtocolVersion: number;
  capabilities: Record<string, boolean>;
}

export interface AuthAccessTokenResult {
  accessToken: string;
  tokenType: string;
  expiresIn: number;
  scope: string;
}

export interface WebSocketTicketResult {
  ticket: string;
  expiresAt: string;
}

export interface ShellThreadSummary {
  id: string;
  title: string;
  updatedAt?: string;
  status?: string;
}

export interface ShellStreamItem {
  kind: string;
  sequence?: number;
  thread?: ShellThreadSummary;
  threadId?: string;
  location?: string;
  snapshot?: object;
}

export interface ThreadStreamItem {
  kind: string;
  sequence?: number;
  event?: object;
  snapshot?: object;
  historyCursor?: string | null;
  hasMoreHistory?: boolean;
}

interface EnvironmentWire {
  environmentId: string;
  label: string;
  serverVersion: string;
  orchestrationProtocolVersion?: number;
  capabilities: Record<string, boolean>;
}

interface AuthAccessTokenWire {
  access_token: string;
  token_type: string;
  expires_in: number;
  scope: string;
}

interface WebSocketTicketWire {
  ticket: string;
  expiresAt: string;
}

/**
 * `message.dispatch` delivery: send now, queue behind the active run, or steer it.
 * `targetRunId` is set only for `steer_active`.
 */
export interface MessageDispatchMode {
  type: string;
  targetRunId?: string;
}

export interface MessageDispatchInput {
  threadId: string;
  text: string;
  commandId: string;
  messageId: string;
  attachments?: object[];
  dispatchMode?: MessageDispatchMode;
  modelSelection?: object;
  /** Starts a fresh provider session; needs environment.capabilities.freshContext. */
  freshContext?: boolean;
}

interface MessageDispatchCommand {
  type: string;
  commandId: string;
  threadId: string;
  messageId: string;
  text: string;
  createdBy: string;
  creationSource: string;
  attachments: object[];
  dispatchMode: MessageDispatchMode;
  modelSelection?: object;
  freshContext?: boolean;
}

export function decodeEnvironmentDescriptor(raw: object): ExecutionEnvironmentDescriptor {
  const wire: EnvironmentWire = raw as EnvironmentWire;
  const protocol: number =
    wire.orchestrationProtocolVersion !== undefined ? wire.orchestrationProtocolVersion : 1;
  return {
    environmentId: wire.environmentId,
    label: wire.label,
    serverVersion: wire.serverVersion,
    orchestrationProtocolVersion: protocol,
    capabilities: wire.capabilities,
  };
}

export function decodeAuthAccessTokenResult(raw: object): AuthAccessTokenResult {
  const wire: AuthAccessTokenWire = raw as AuthAccessTokenWire;
  return {
    accessToken: wire.access_token,
    tokenType: wire.token_type,
    expiresIn: wire.expires_in,
    scope: wire.scope,
  };
}

export function decodeWebSocketTicketResult(raw: object): WebSocketTicketResult {
  const wire: WebSocketTicketWire = raw as WebSocketTicketWire;
  return {
    ticket: wire.ticket,
    expiresAt: wire.expiresAt,
  };
}

/** Bound for a later milestone; no caller reaches it yet. */
export function decodeShellStreamItem(raw: object): ShellStreamItem {
  const wire: ShellStreamItem = raw as ShellStreamItem;
  return {
    kind: wire.kind,
    sequence: wire.sequence,
    thread: wire.thread,
    threadId: wire.threadId,
    location: wire.location,
    snapshot: wire.snapshot,
  };
}

/** Bound for a later milestone; no caller reaches it yet. */
export function decodeThreadStreamItem(raw: object): ThreadStreamItem {
  const wire: ThreadStreamItem = raw as ThreadStreamItem;
  return {
    kind: wire.kind,
    sequence: wire.sequence,
    event: wire.event,
    snapshot: wire.snapshot,
    historyCursor: wire.historyCursor,
    hasMoreHistory: wire.hasMoreHistory,
  };
}

export function buildMessageDispatchCommand(input: MessageDispatchInput): object {
  const mode: MessageDispatchMode = input.dispatchMode !== undefined
    ? input.dispatchMode
    : { type: 'start_immediately' };
  const command: MessageDispatchCommand = {
    type: 'message.dispatch',
    commandId: input.commandId,
    threadId: input.threadId,
    messageId: input.messageId,
    text: input.text,
    createdBy: 'user',
    creationSource: 'mobile',
    attachments: input.attachments !== undefined ? input.attachments : [],
    dispatchMode: mode,
  };
  if (input.modelSelection !== undefined) {
    command.modelSelection = input.modelSelection;
  }
  if (input.freshContext === true) {
    command.freshContext = true;
  }
  return command;
}

