import { visibleWorkspaceNavigationTabs } from './WorkspaceNavigationPrefs';

export interface WorkspaceCommand {
  id: string;
  page: string;
  english: string;
  chinese: string;
}

export function workspaceCommands(prefs: string): WorkspaceCommand[] {
  const tabs: string[] = visibleWorkspaceNavigationTabs(prefs);
  const result: WorkspaceCommand[] = [];
  for (const id of tabs) {
    if (id === 'threads') {
      result.push({ id: id, page: '', english: 'Go to Chats', chinese: '前往会话' });
    } else if (id === 'issues') {
      result.push({ id: id, page: 'issues', english: 'Go to Issues', chinese: '前往问题' });
    } else if (id === 'workflows') {
      result.push({ id: id, page: 'workflows', english: 'Go to Workflows', chinese: '前往工作流' });
    }
  }
  result.push({ id: 'settings', page: 'settings', english: 'Go to Settings', chinese: '前往设置' });
  return result;
}

export function workspaceCommandById(prefs: string, id: string): WorkspaceCommand | null {
  return workspaceCommands(prefs).find((command: WorkspaceCommand): boolean => command.id === id) ?? null;
}
