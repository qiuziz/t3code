/**
 * Thread list shelf expand/collapse prefs.
 * Mirrors apps/mobile use-thread-list-v2-shelf-preferences.ts (+ Unsent).
 *
 * Cold-start: seed AppStorage from durable prefs (flushSync) BEFORE persistProp.
 */
import { common } from '@kit.AbilityKit';
import {
  bindUiPrefsContext,
  durableSeedBoolBeforePersistProp,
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
  const unsent: boolean = durableSeedBoolBeforePersistProp(SHELF_UNSENT_KEY, true);
  const working: boolean = durableSeedBoolBeforePersistProp(SHELF_WORKING_KEY, false);
  const snoozed: boolean = durableSeedBoolBeforePersistProp(SHELF_SNOOZED_KEY, false);
  const settled: boolean = durableSeedBoolBeforePersistProp(SHELF_SETTLED_KEY, false);
  PersistentStorage.persistProp(SHELF_UNSENT_KEY, unsent);
  PersistentStorage.persistProp(SHELF_WORKING_KEY, working);
  PersistentStorage.persistProp(SHELF_SNOOZED_KEY, snoozed);
  PersistentStorage.persistProp(SHELF_SETTLED_KEY, settled);
}

/** Explicit flushSync after a shelf toggle so force-stop keeps expand/collapse memory. */
export function persistShelfExpanded(key: string, expanded: boolean): void {
  durableWriteBool(key, expanded);
}
