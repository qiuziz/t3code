export const PENDING_NEW_TASK_SHORTCUT_KEY: string = 't3PendingNewTaskShortcutDeadline';
export const NEW_TASK_SHORTCUT_PARAM: string = 't3.launcherAction';
export const NEW_TASK_SHORTCUT_VALUE: string = 'new-unsent-v1';
export const NEW_TASK_SHORTCUT_TIMEOUT_MS: number = 30_000;

export function isNewTaskShortcut(uri: string, fields: Record<string, Object> | null | undefined): boolean {
  if (uri.length > 0 || fields === undefined || fields === null || fields[NEW_TASK_SHORTCUT_PARAM] !== NEW_TASK_SHORTCUT_VALUE) {
    return false;
  }
  // Only the named unprivileged action is interpreted. Do not accept prompt/target overrides.
  for (const key of Object.keys(fields)) {
    if (key !== NEW_TASK_SHORTCUT_PARAM && !key.startsWith('ohos.')) {
      return false;
    }
  }
  return true;
}

export function newTaskShortcutPending(deadline: number, now: number): boolean {
  return Number.isFinite(now) && Number.isFinite(deadline) && deadline > now &&
    deadline - now <= NEW_TASK_SHORTCUT_TIMEOUT_MS;
}

