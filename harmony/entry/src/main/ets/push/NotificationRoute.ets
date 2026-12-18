/**
 * Platform-neutral notification target contract. Keep the pair atomic across
 * Ability/AppStorage; thread IDs only have meaning within an environment.
 */
export interface NotificationRoute {
  environmentId: string;
  threadId: string;
  eventId: string;
}

function id(value: Object | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

function tuple(value: Object | undefined): string[] {
  if (typeof value !== 'string') {
    return [];
  }
  try {
    const parsed: Object = JSON.parse(value) as Object;
    if (Array.isArray(parsed)) {
      const values: Object[] = parsed as Object[];
      return values.map((item: Object): string => id(item));
    }
  } catch (_caught) {
  }
  return [];
}

function routeFromPath(value: Object | undefined): string[] {
  const input: string = id(value);
  const match: RegExpMatchArray | null = input.match(/^\/threads\/([^/?#]+)\/([^/?#]+)\/?$/);
  if (match === null) {
    return [];
  }
  try {
    return [decodeURIComponent(match[1]), decodeURIComponent(match[2])];
  } catch (_caught) {
    return [];
  }
}

/**
 * New relay Wants use t3_* parameters. ReceiveMessage also supports the legacy
 * alert_group/alert_id/alert_path payload already deployed by the relay.
 * An aggregate "/" alert has no single thread. Conflicts never auto-navigate.
 */
export function notificationRouteFromFields(fields: Record<string, Object>): NotificationRoute | null {
  if (id(fields['alert_path']) === '/') {
    return null;
  }
  const path: string[] = routeFromPath(fields['alert_path']);
  const group: string[] = tuple(fields['alert_group']);
  const alert: string[] = tuple(fields['alert_id']);
  const envs: string[] = [
    id(fields['t3_environment_id']), id(fields['environmentId']), id(fields['environment_id']),
    path[0] ?? '', group[0] ?? '', alert[0] ?? '',
  ].filter((value: string): boolean => value.length > 0);
  const threads: string[] = [
    id(fields['t3_thread_id']), id(fields['threadId']), id(fields['thread_id']),
    path[1] ?? '', group[1] ?? '', alert[1] ?? '',
  ].filter((value: string): boolean => value.length > 0);
  if (threads.length === 0 || threads.some((value: string): boolean => value !== threads[0]) ||
    envs.some((value: string): boolean => value !== envs[0])) {
    return null;
  }
  return {
    environmentId: envs[0] ?? '',
    threadId: threads[0],
    eventId: id(fields['t3_event_id']) || id(fields['eventId']) || id(fields['event_id']) || id(fields['alert_id']),
  };
}

export function parseNotificationRoute(raw: string): NotificationRoute | null {
  if (raw.length === 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    return notificationRouteFromFields(parsed as Record<string, Object>);
  } catch (_caught) {
    return null;
  }
}

/** Remote retries of the same bound event replace their own local notification. */
export function remoteNotificationId(route: NotificationRoute): number | undefined {
  if (route.environmentId.length === 0 || route.threadId.length === 0 || route.eventId.length === 0) {
    return undefined;
  }
  const key: string = JSON.stringify([route.environmentId, route.threadId, route.eventId]);
  let hash: number = 0;
  for (let i: number = 0; i < key.length; i++) {
    hash = (((hash << 5) - hash) + key.charCodeAt(i)) | 0;
  }
  // A separate ID range from temporary incoming alerts and WebSocket alerts.
  return 100000000 + ((hash >>> 0) % 2000000000);
}
