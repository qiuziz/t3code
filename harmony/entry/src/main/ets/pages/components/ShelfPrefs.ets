/**
 * Thread list shelf expand/collapse prefs.
 * Mirrors apps/mobile use-thread-list-v2-shelf-preferences.ts (+ Unsent, which
 * Harmony surfaces as its own collapsible section).
 *
 * Call installShelfPreferencePersistence(context) once early (EntryAbility)
 * before ThreadList mounts. Durable preferences.flush() survives force-stop;
 * PersistentStorage keeps @StorageLink reactive in-process.
 */
import { common } from '@kit.AbilityKit';
import {
  bindUiPrefsContext,
  durableReconcileBool,
  durableWriteBool,
} from './UiDurablePrefs';

export const SHELF_UNSENT_KEY: string = 't3ShelfUnsentExpanded';
export const SHELF_WORKING_KEY: string = 't3ShelfWorkingExpanded';
export const SHELF_SNOOZED_KEY: string = 't3ShelfSnoozedExpanded';
export const SHELF_SETTLED_KEY: string = 't3ShelfSettledExpanded';

/** Defaults match iOS first-launch shelf state (working/snoozed/settled collapsed). */
export function installShelfPreferencePersistence(context?: common.Context): void {
  if (context !== undefined) {
    bindUiPrefsContext(context);
  }
  PersistentStorage.persistProp(SHELF_UNSENT_KEY, true);
  PersistentStorage.persistProp(SHELF_WORKING_KEY, false);
  PersistentStorage.persistProp(SHELF_SNOOZED_KEY, false);
  PersistentStorage.persistProp(SHELF_SETTLED_KEY, false);
  const unsent: boolean = durableReconcileBool(SHELF_UNSENT_KEY, true);
  const working: boolean = durableReconcileBool(SHELF_WORKING_KEY, false);
  const snoozed: boolean = durableReconcileBool(SHELF_SNOOZED_KEY, false);
  const settled: boolean = durableReconcileBool(SHELF_SETTLED_KEY, false);
  AppStorage.setOrCreate<boolean>(SHELF_UNSENT_KEY, unsent);
  AppStorage.setOrCreate<boolean>(SHELF_WORKING_KEY, working);
  AppStorage.setOrCreate<boolean>(SHELF_SNOOZED_KEY, snoozed);
  AppStorage.setOrCreate<boolean>(SHELF_SETTLED_KEY, settled);
}

/** Explicit flush after a shelf toggle so force-stop keeps expand/collapse memory. */
export function persistShelfExpanded(key: string, expanded: boolean): void {
  durableWriteBool(key, expanded);
}
