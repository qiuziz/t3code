import { AgentAlertPhase, allowsAgentAlert, terminalAlertPhase } from './NotificationPreferences';
/**
 * Local completion alerts when a run settles while the app is backgrounded.
 *
 * Kill-app / lock-screen delivery without a live WS still needs infra/relay
 * `platform=harmonyos` + AGC Push rights. This module only covers the case
 * where the process is alive, the socket is still receiving, and the UI is
 * not in the foreground — publish a SERVICE_INFORMATION local notification.
 *
 * Copy density mirrors apps/mobile + relay agentActivityAlerts:
 * title = thread title (≤120), body = "Done|Failed: {project}" or
 * "Agent work completed|failed". Harmony has no Live Activity; this local
 * banner is the product substitute.
 */
import { publishLocalPushNotification } from './PushLocalNotifier';
import { clearLiveAgentActivity } from './LiveActivityBridge';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x3200;
const TAG: string = 'CompletionNotifier';
const APP_FOREGROUND_KEY: string = 't3AppForeground';
const MAX_RECENT_EVENTS: number = 512;
const TITLE_MAX: number = 120;
const BODY_MAX: number = 608;

const recentEvents: Set<string> = new Set<string>();
const eventOrder: string[] = [];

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

function collapseSpaces(text: string): string {
  const parts: string[] = text.trim().split(' ');
  const kept: string[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    if (parts[i].length > 0) {
      kept.push(parts[i]);
    }
  }
  return kept.join(' ');
}

function clipText(text: string, maxChars: number): string {
  if (text.length <= maxChars) {
    return text;
  }
  if (maxChars <= 1) {
    return text.substring(0, maxChars);
  }
  return `${text.substring(0, maxChars - 1)}…`;
}

/** Maps run/thread settle status onto iOS alert status labels (Done / Failed). */
function statusLabel(status: string): string {
  const lower: string = status.toLowerCase();
  if (lower === 'failed' || lower === 'error' || lower === 'cancelled' || lower === 'canceled') {
    return 'Failed';
  }
  return 'Done';
}

/**
 * iOS/Android terminal alert body: `${Done|Failed}: ${projectTitle}`, with the
 * Live Activity fallback strings when the project title is empty.
 */
export function bodyForCompletion(status: string, projectTitle: string): string {
  const label: string = statusLabel(status);
  const project: string = collapseSpaces(projectTitle);
  if (project.length > 0) {
    return clipText(`${label}: ${project}`, BODY_MAX);
  }
  if (label === 'Failed') {
    return 'Agent work failed';
  }
  return 'Agent work completed';
}

export function titleForCompletion(title: string): string {
  const trimmed: string = collapseSpaces(title);
  if (trimmed.length === 0) {
    return 'T3 Code';
  }
  return clipText(trimmed, TITLE_MAX);
}

/**
 * Best-effort: notify when a previously-working thread settles and the app
 * is not in the foreground. Never throws.
 */
export function clearThreadLiveActivity(threadId: string): void {
  void clearLiveAgentActivity(threadId);
}

export function notifyRunCompletedIfBackgrounded(
  threadId: string, title: string, status: string, projectTitle: string, environmentId: string, runId: string,
): void {
  const phase: AgentAlertPhase | null = terminalAlertPhase(status);
  if (phase !== null) {
    notifyAgentAlertIfBackgrounded(threadId, title, phase, bodyForCompletion(status, projectTitle), environmentId, runId);
  }
}

export function notifyAgentAlertIfBackgrounded(
  threadId: string, title: string, phase: AgentAlertPhase, body: string, environmentId: string, eventKey: string,
): void {
  if (threadId.length === 0 || environmentId.length === 0 || eventKey.length === 0 ||
    isAppForeground() || !allowsAgentAlert(phase)) return;
  const key: string = JSON.stringify([environmentId, threadId, phase, eventKey]);
  if (recentEvents.has(key)) return;
  recentEvents.add(key);
  eventOrder.push(key);
  if (eventOrder.length > MAX_RECENT_EVENTS) {
    const evicted: string | undefined = eventOrder.shift();
    if (evicted !== undefined) recentEvents.delete(evicted);
  }
  hilog.info(DOMAIN, TAG, 'background agent alert phase=%{public}s', phase);
  void publishLocalPushNotification({
    title: titleForCompletion(title),
    body: body,
    notificationId: notificationIdForThread(key),
    threadId: threadId,
    environmentId: environmentId,
  });
}
