/**
 * An assistant citation targets an exact environment, thread, and message,
 * like the iOS scopedThreadKey. This store has no navigation or RPC authority.
 */
const PENDING_JUMP_MS: number = 30000;

interface PendingJump {
  environmentId: string;
  threadId: string;
  messageId: string;
  at: number;
}

let pending: PendingJump | null = null;
const listeners: Set<() => void> = new Set<() => void>();

function notify(): void {
  listeners.forEach((listener: () => void): void => listener());
}

export function requestThreadMessageJump(environmentId: string, threadId: string, messageId: string): void {
  if (environmentId.length === 0 || threadId.length === 0 || messageId.length === 0) {
    return;
  }
  pending = { environmentId: environmentId, threadId: threadId, messageId: messageId, at: Date.now() };
  notify();
}

export function pendingThreadMessageJump(environmentId: string, threadId: string): string | null {
  const current: PendingJump | null = pending;
  if (current === null || current.environmentId !== environmentId || current.threadId !== threadId ||
    Date.now() - current.at >= PENDING_JUMP_MS) {
    return null;
  }
  return current.messageId;
}

export function finishThreadMessageJump(environmentId: string, threadId: string, messageId: string): void {
  if (pending === null || pending.environmentId !== environmentId || pending.threadId !== threadId ||
    pending.messageId !== messageId) {
    return;
  }
  pending = null;
  notify();
}

export function subscribeThreadMessageJump(listener: () => void): () => void {
  listeners.add(listener);
  return (): void => {
    listeners.delete(listener);
  };
}
