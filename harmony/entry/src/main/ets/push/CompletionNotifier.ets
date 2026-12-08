/**
 * Local completion alerts when a run settles while the app is backgrounded.
 *
 * Kill-app / lock-screen delivery without a live WS still needs infra/relay
 * `platform=harmonyos` + AGC Push rights. This module only covers the case
 * where the process is alive, the socket is still receiving, and the UI is
 * not in the foreground — publish a SERVICE_INFORMATION local notification.
 */
import { publishLocalPushNotification } from './PushLocalNotifier';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x3200;
const TAG: string = 'CompletionNotifier';
const APP_FOREGROUND_KEY: string = 't3AppForeground';
const DEBOUNCE_MS: number = 4000;

const lastNotifiedAtByThread: Map<string, number> = new Map<string, number>();

function isAppForeground(): boolean {
  try {
    const value: boolean | undefined = AppStorage.get<boolean>(APP_FOREGROUND_KEY);
    if (value === undefined) {
      return true;
    }
    return value;
  } catch (_caught) {
    return true;
  }
}

function notificationIdForThread(threadId: string): number {
  let hash: number = 0;
  for (let i: number = 0; i < threadId.length; i++) {
    hash = ((hash << 5) - hash) + threadId.charCodeAt(i);
    hash = hash | 0;
  }
  const abs: number = hash < 0 ? -hash : hash;
  return 42000000 + (abs % 1000000);
}

function bodyForStatus(status: string): string {
  const lower: string = status.toLowerCase();
  if (lower === 'failed' || lower === 'error' || lower === 'cancelled' || lower === 'canceled') {
    return `Run ${lower}`;
  }
  return 'Run completed';
}

/**
 * Best-effort: notify when a previously-working thread settles and the app
 * is not in the foreground. Never throws.
 */
export function notifyRunCompletedIfBackgrounded(
  threadId: string,
  title: string,
  status: string,
): void {
  if (threadId.length === 0) {
    return;
  }
  if (isAppForeground()) {
    return;
  }
  const now: number = Date.now();
  const last: number | undefined = lastNotifiedAtByThread.get(threadId);
  if (last !== undefined && now - last < DEBOUNCE_MS) {
    return;
  }
  lastNotifiedAtByThread.set(threadId, now);
  const safeTitle: string = title.trim().length > 0 ? title.trim() : 'T3 Code';
  const body: string = bodyForStatus(status);
  hilog.info(
    DOMAIN,
    TAG,
    'background completion notify thread=%{public}s status=%{public}s',
    threadId.length > 12 ? threadId.substring(0, 12) : threadId,
    status,
  );
  void publishLocalPushNotification({
    title: safeTitle,
    body: body,
    notificationId: notificationIdForThread(threadId),
  });
}
