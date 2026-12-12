/** Mirrors the iOS v2.5.0 trailing-action policy; position 0 is the primary. */
export type ThreadSwipeActionKind = 'settle' | 'unsettle' | 'unsnooze' | 'archive' | 'snooze';
export type ThreadSwipeAuthorization = 'operate' | 'triage' | 'read-only';

export interface ThreadSwipePolicyInput {
  variant: 'card' | 'slim';
  settlementSupported: boolean;
  snoozeSupported: boolean;
  snoozable: boolean;
  snoozed: boolean;
  authorization: ThreadSwipeAuthorization;
}

export interface ThreadSwipePolicy {
  primary: ThreadSwipeActionKind | null;
  secondary: ThreadSwipeActionKind | null;
}

export function threadSwipeRenderKey(key: string, policy: ThreadSwipePolicy): string {
  return key + ':swipe:' + (policy.primary ?? 'none') + ':' + (policy.secondary ?? 'none');
}

export function resolveThreadSwipePolicy(input: ThreadSwipePolicyInput): ThreadSwipePolicy {
  let primary: ThreadSwipeActionKind = 'archive';
  if (input.snoozed) {
    primary = 'unsnooze';
  } else if (input.settlementSupported) {
    primary = input.variant === 'slim' ? 'unsettle' : 'settle';
  }
  if (input.authorization === 'read-only' || (input.authorization === 'triage' && primary === 'archive')) {
    return { primary: null, secondary: null };
  }
  return { primary: primary, secondary: !input.snoozed && input.snoozeSupported && input.snoozable ? 'snooze' : null };
}

export interface ThreadSnoozeSwipeState {
  pendingApproval: boolean;
  pendingRequestKind: string;
  pendingThreadWait: boolean;
  pendingGuestMessageCount: number;
  runtimeStatus: string;
  latestUserMessageAt: string;
  latestRunRequestedAt: string;
  latestRunStartedAt: string;
  latestRunCompletedAt: string;
}

const QUEUED_TURN_GRACE_MS: number = 2 * 60 * 1000;

export function canShowThreadSnoozeSwipe(input: ThreadSnoozeSwipeState, nowMs: number): boolean {
  if (input.pendingApproval || input.pendingThreadWait || input.pendingGuestMessageCount > 0 ||
    (input.pendingRequestKind.length > 0 && input.pendingRequestKind !== 'user_input')) {
    return false;
  }
  if (input.runtimeStatus === 'preparing' || input.runtimeStatus === 'queued' || input.runtimeStatus === 'starting') {
    return false;
  }
  const userMessageAt: number = Date.parse(input.latestUserMessageAt);
  if (input.runtimeStatus === 'error' || !Number.isFinite(userMessageAt) || !Number.isFinite(nowMs) ||
    Math.abs(nowMs - userMessageAt) > QUEUED_TURN_GRACE_MS) {
    return true;
  }
  return [input.latestRunRequestedAt, input.latestRunStartedAt, input.latestRunCompletedAt]
    .some((time: string): boolean => time.length > 0 && Date.parse(time) >= userMessageAt);
}
