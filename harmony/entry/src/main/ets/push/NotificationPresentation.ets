import { NotificationRoute } from './NotificationRoute';

export interface VisibleNotificationThread {
  environmentId: string;
  threadId: string;
}

let nextVisibleLease: number = 0;
let visibleLease: number = 0;
let visibleThread: VisibleNotificationThread | null = null;

/** A fold transition may mount the new pane before destroying the old pane. */
export function openVisibleNotificationThread(environmentId: string, threadId: string): number {
  nextVisibleLease += 1;
  visibleLease = nextVisibleLease;
  updateVisibleNotificationThread(visibleLease, environmentId, threadId);
  return visibleLease;
}

export function updateVisibleNotificationThread(lease: number, environmentId: string, threadId: string): void {
  if (lease !== 0 && lease === visibleLease) {
    visibleThread = environmentId.length > 0 && threadId.length > 0 ? { environmentId, threadId } : null;
  }
}

export function closeVisibleNotificationThread(lease: number): void {
  if (lease !== 0 && lease === visibleLease) {
    visibleLease = 0;
    visibleThread = null;
  }
}

export function shouldPresentNotificationForThread(
  isForeground: boolean,
  environmentId: string | undefined,
  threadId: string | undefined,
): boolean {
  return !(isForeground && visibleThread !== null &&
    environmentId === visibleThread.environmentId && threadId === visibleThread.threadId);
}

/**
 * AGC reuses the relay's single-alert identity [environment, thread, phase, updatedAt].
 * Do not guess a phase from localized text, unbound IDs, or a multi-thread aggregate.
 */
export function agentAlertPreferenceKey(
  fields: Record<string, Object>,
  route: NotificationRoute | null,
): string {
  const alertId: Object | undefined = fields['alert_id'];
  if (fields['t3_kind'] !== 'agent_activity' || fields['alert_path'] === '/' ||
    typeof alertId !== 'string' || route === null || route.environmentId.length === 0) {
    return '';
  }
  try {
    const raw: Object = JSON.parse(alertId) as Object;
    if (!Array.isArray(raw)) {
      return '';
    }
    const values: Object[] = raw as Object[];
    if (values.length !== 4 || values[0] !== route.environmentId || values[1] !== route.threadId) {
      return '';
    }
    const updatedAt: Object = values[3];
    if (!((typeof updatedAt === 'string' && updatedAt.length > 0) ||
      (typeof updatedAt === 'number' && Number.isFinite(updatedAt)))) {
      return '';
    }
    switch (values[2]) {
      case 'waiting_for_approval': return 't3NotifyOnApprovalRequired';
      case 'waiting_for_input': return 't3NotifyOnInputRequired';
      case 'completed': return 't3NotifyOnTurnComplete';
      case 'failed': return 't3NotifyOnFailure';
      default: return '';
    }
  } catch (_caught) {
    return '';
  }
}
