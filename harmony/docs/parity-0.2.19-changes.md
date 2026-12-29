# T3 Code Harmony 0.2.19 (versionCode 1000121) Parity Changes

Branch: `feat/harmony-upstream-sync-1229`
Policy: Zero edits to `apps/mobile` or `packages`. Every Harmony change cites official iOS/RN source files.

## 0. 0.2.18 Real-Device Regression Fixes & Honest Audit Revision

- **Official iOS / RN sources**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`, `apps/mobile/src/components/ui/ThemedSwitch.tsx`
- **Changes**:
  1. Removed 4 unbacked `ViewPrototypes` (`SidebarTabBar`, `ScrollEdgeBleed`, `TitleMenuTapArea`, `ContextSheetSize`) from `OriginalT3BridgeModules088.cpp` that caused Expo `requireNativeView` view-config errors and blanked the Settings screen / broke the Issues/PRs title dropdown in 0.2.18.
  2. Registered `Switch.harmony.js` (`width: 51, height: 31`) in `harmony/metro/apply-harmony-metro.cjs` (the active resolver used by `build-harmony-bundle.mjs`).
  3. Revised `harmony/docs/native-modules-audit-0.2.18.md` to accurately reflect partial/missing status matching `harmony-source-diff-4da1383586.md`.

## 1. NATIVE-01 / NATIVE-05: Composer `readState` & `focus`

- **Official iOS / RN sources**: `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorModule.swift` (`focus`, `blur`, `setSelection`, `readState`), `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorView.swift`
- **Changes**:
  - Added tag-keyed live state registry and `readState(tag)` TurboModule method in `OriginalT3ComposerEditorModule.ets` + `OriginalT3BridgeModules088.cpp`, replacing the hardcoded empty `readState` stub.
  - Wired `focus` command (via `FocusController.requestFocus`), `autoFocus`, `blur` (`clearFocus`), and `.onTextSelectionChange` live selection tracking in `OriginalComposerEditorView` (`OriginalPassthroughViews.ets`).

## 2. NATIVE-28: LayoutMetrics Real `safeArea` Insets

- **Official iOS / RN sources**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift` (`T3LayoutMetricsView`), `apps/mobile/src/native/NativeLayoutObserver.ios.tsx`
- **Changes**:
  - Replaced hardcoded `safeArea: { top: 0, bottom: 0, left: 0, right: 0 }` in `OriginalLayoutMetricsView` (`OriginalPassthroughViews.ets`) with real HarmonyOS `window.getLastWindow()` `TYPE_SYSTEM` / `TYPE_NAVIGATION_INDICATOR` avoid areas converted to vp via `px2vp()`.
