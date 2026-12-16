/**
 * iOS threadMessageJump.ts (1b01cd525b, features/threads/threadMessageJump.ts:1-44): a quote's "Go to message"
 * opens its thread at that message. The thread view reads the request while it shows that thread and finishes it
 * once the feed is there or the message cannot be found. A request whose thread never showed lapses after 30 s.
 */
const PENDING_JUMP_MS: number = 30000;

interface PendingJump {
  threadId: string;
  messageId: string;
  at: number;
}

let pending: PendingJump | null = null;
const listeners: Set<() => void> = new Set<() => void>();

function notify(): void {
  listeners.forEach((listener: () => void): void => listener());
}

export function requestThreadMessageJump(threadId: string, messageId: string): void {
  pending = { threadId: threadId, messageId: messageId, at: Date.now() };
  notify();
}

export function pendingThreadMessageJump(threadId: string): string | null {
  const current: PendingJump | null = pending;
  if (current === null || current.threadId !== threadId || Date.now() - current.at >= PENDING_JUMP_MS) {
    return null;
  }
  return current.messageId;
}

export function finishThreadMessageJump(threadId: string): void {
  if (pending === null || pending.threadId !== threadId) {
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
