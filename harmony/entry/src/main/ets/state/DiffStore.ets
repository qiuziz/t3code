import { RpcClient } from '../rpc/RpcClient';

const METHOD_GET_TURN_DIFF: string = 'orchestration.getTurnDiff';
const METHOD_GET_FULL_THREAD_DIFF: string = 'orchestration.getFullThreadDiff';

export interface TurnDiff {
  threadId: string;
  fromTurnCount: number;
  toTurnCount: number;
  diff: string;
  repositories?: object[];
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

interface RawTurnDiff {
  threadId?: string;
  fromTurnCount?: number;
  toTurnCount?: number;
  diff?: string;
  repositories?: object[];
}

function normalizeNonNegativeInt(value: number, fieldName: string): number {
  if (!Number.isFinite(value) || value < 0 || Math.floor(value) !== value) {
    throw new Error(`${fieldName} must be a non-negative integer`);
  }
  return value;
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
    return {
      threadId: threadId,
      fromTurnCount: fromTurnCount,
      toTurnCount: toTurnCount,
      diff: diff,
      repositories: wire.repositories,
    };
  }
  return {
    threadId: threadId,
    fromTurnCount: fromTurnCount,
    toTurnCount: toTurnCount,
    diff: diff,
  };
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
}
