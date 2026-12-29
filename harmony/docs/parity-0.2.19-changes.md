# T3 Code Harmony 0.2.19 (versionCode 1000121) Parity Changes

Branch: `feat/harmony-upstream-sync-1229`
Policy: Zero edits to `apps/mobile` or `packages`. Every Harmony change cites official iOS/RN source files.

## 0. 0.2.18 Real-Device Regression Fixes & Honest Audit Revision

- **Official iOS / RN sources**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`, `apps/mobile/src/components/ui/ThemedSwitch.tsx`
- **Changes**:
  1. Removed 4 unbacked `ViewPrototypes` (`SidebarTabBar`, `ScrollEdgeBleed`, `TitleMenuTapArea`, `ContextSheetSize`) from `OriginalT3BridgeModules088.cpp` that caused Expo `requireNativeView` view-config errors and blanked the Settings screen / broke the Issues/PRs title dropdown in 0.2.18.
  2. Registered `Switch.harmony.js` (`width: 51, height: 31`) in `harmony/metro/apply-harmony-metro.cjs` (the active resolver used by `build-harmony-bundle.mjs`).
  3. Revised `harmony/docs/native-modules-audit-0.2.18.md` to accurately reflect partial/missing status matching `harmony-source-diff-4da1383586.md`.
