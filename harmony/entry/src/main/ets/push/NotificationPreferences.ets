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
