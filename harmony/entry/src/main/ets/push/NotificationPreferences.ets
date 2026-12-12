export type AgentAlertPhase = 'completed' | 'failed' | 'waiting_for_approval' | 'waiting_for_input';

export function installNotificationPreferences(): void {
  PersistentStorage.persistProp('t3NotifyOnTurnComplete', true);
  PersistentStorage.persistProp('t3NotifyOnApprovalRequired', true);
  const previous: boolean = AppStorage.get<boolean>('t3NotifyOnApprovalRequired') !== false;
  PersistentStorage.persistProp('t3NotifyOnInputRequired', previous);
  PersistentStorage.persistProp('t3NotifyOnFailure', true);
  PersistentStorage.persistProp('t3LiveActivityEnabled', true);
}

export function allowsLiveActivity(): boolean {
  return AppStorage.get<boolean>('t3LiveActivityEnabled') !== false;
}

export function allowsAgentAlert(phase: AgentAlertPhase): boolean {
  if (phase === 'completed') return AppStorage.get<boolean>('t3NotifyOnTurnComplete') !== false;
  if (phase === 'failed') return AppStorage.get<boolean>('t3NotifyOnFailure') !== false;
  if (phase === 'waiting_for_input') return AppStorage.get<boolean>('t3NotifyOnInputRequired') !== false;
  return AppStorage.get<boolean>('t3NotifyOnApprovalRequired') !== false;
}

export function terminalAlertPhase(status: string): AgentAlertPhase | null {
  if (status === 'completed') return 'completed';
  if (status === 'failed' || status === 'error') return 'failed';
  return null;
}

export function requestAlertPhase(kind: string): AgentAlertPhase | null {
  if (kind === 'user_input') return 'waiting_for_input';
  if (kind === 'command' || kind === 'file-read' || kind === 'file-change' ||
    kind === 'mcp-elicitation' || kind === 'permission') return 'waiting_for_approval';
  return null;
}
