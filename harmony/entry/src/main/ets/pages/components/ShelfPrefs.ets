/**
 * Thread list shelf expand/collapse prefs.
 * Mirrors apps/mobile use-thread-list-v2-shelf-preferences.ts (+ Unsent, which
 * Harmony surfaces as its own collapsible section).
 *
 * Call installShelfPreferencePersistence() once early (EntryAbility / Index)
 * before ThreadList mounts so PersistentStorage backs the AppStorage keys.
 */
export const SHELF_UNSENT_KEY: string = 't3ShelfUnsentExpanded';
export const SHELF_WORKING_KEY: string = 't3ShelfWorkingExpanded';
export const SHELF_SNOOZED_KEY: string = 't3ShelfSnoozedExpanded';
export const SHELF_SETTLED_KEY: string = 't3ShelfSettledExpanded';

/** Defaults match iOS first-launch shelf state (working/snoozed/settled collapsed). */
export function installShelfPreferencePersistence(): void {
  PersistentStorage.persistProp(SHELF_UNSENT_KEY, true);
  PersistentStorage.persistProp(SHELF_WORKING_KEY, false);
  PersistentStorage.persistProp(SHELF_SNOOZED_KEY, false);
  PersistentStorage.persistProp(SHELF_SETTLED_KEY, false);
}
