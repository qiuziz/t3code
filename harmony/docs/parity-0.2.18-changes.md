# T3 Code Harmony 0.2.18 (versionCode 1000120) Parity Changes

Branch: `feat/harmony-upstream-sync-1229`
Policy: Zero edits to `apps/mobile` or `packages`. Every Harmony change maps to official iOS/RN source files.

## 1. Review Diff Surface (`OriginalReviewDiffView.ets`)

- **Official iOS / RN sources**:
  - `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffView.swift` (`setRowsJson` emitting `rows-decoded` / `rows-decode-failed`, `setContentResetKey`, `syncRefreshControl` gating spinner on `!rows.isEmpty`, `applyPendingScrollIfNeeded` for `initialFileId`)
  - `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffModule.swift`
  - `apps/mobile/src/features/diffs/nativeReviewDiffSurface.ts` (`NativeReviewDiffContent` `readiness.ready` cleared on `onDebug` `message === "rows-decoded"`, otherwise `loadingFallback` / `AppActivityIndicator` stays permanently overlaid)
  - `apps/mobile/src/features/review/ReviewSheet.tsx`
- **Root causes fixed**:
  1. **Loading spinner overlapping hunk rows**: `OriginalReviewDiffView.ets` never emitted `topDebug` with `message: "rows-decoded"`, so `NativeReviewDiffContent` kept `readiness.ready = false` forever and left its centered `AppActivityIndicator` overlaid on top of the diff. Also gated `Refresh({ refreshing })` on `this.rows.length > 0` to match iOS `syncRefreshControl()`.
  2. **Only first diff line visible (viewport-tall blank area below line 1)**: `buildCodeLineRow()` used `Rect().width(3).height("100%")` inside an auto-sized `Row` inside an ArkUI `ListItem`, which stretched the first code-line `ListItem` to 100% of the `List` viewport height and pushed all subsequent diff lines off-screen. Replaced with `.border({ width: { left: 3 }, color: { left: this.rowBarColor(row) } })` on the `Row`.
  3. **`contentResetKey`, `initialFileId`, and `scrollEnabled`**: Wired `contentResetKey` reset handling, pending scroll to `initialFileId` after `setRowsJson`, and `enableScrollInteraction(this.scrollEnabled)`.

## 2. Workflows Entry Visibility Audit (No Gap — Matches Official iOS)

- **Official iOS / RN sources**:
  - `apps/mobile/src/features/layout/workspace/navigation-tab-order.ts` (`NAVIGATION_TAB_ORDER = ["threads", "pullRequests", "issues", "usage"]`; `type UnlistedTab = "workflows"` with comment _"Built, but left out of the tab bar while workflows are a soft launch on web."_; `SHARED_SLOT_TABS = ["pullRequests", "issues"]`)
  - `apps/mobile/src/features/workflows/WorkflowRunsAbout.tsx` (only renders workflow run links when `config.settings.workflowsEnabled === true` and runs exist)
  - `apps/mobile/src/Stack.tsx` (`WorkflowRun` `pageRoute` + `WorkflowStep` `sheetRoute`, pure JS screens with no extra native module)
- **Conclusion**: Showing only `Pull requests` / `Issues` in the shared-slot dropdown matches official iOS 1:1; Harmony is not missing any capability or native module for Workflows.

## 3. Terminal Native Surface & Module Bridge (`T3TerminalSurface`)

- **Official iOS / RN sources**:
  - `apps/mobile/modules/t3-terminal/ios/T3TerminalModule.swift` (`outputRevision: 1`, `hardwareKeyRevision: 4`, `writeOutput(data, reset)`, `resetInput()`, `fontFamily` prop, events `onInput`/`onResize`/`onCapture`/`onPaste`)
  - `apps/mobile/src/features/terminal/nativeTerminalModule.ts` (`supportsNativeTerminalOutput()`)
  - `apps/mobile/src/features/terminal/ThreadTerminalRouteScreen.tsx` (accessory toolbar is JS-side via `KeyboardStickyView` + `ComposerToolbarRow`)
- **Gaps fixed**:
  1. Added `OriginalT3TerminalSurfaceModule` in `OriginalT3BridgeModules088.cpp` exporting `outputRevision: 1`, `hardwareKeyRevision: 4`, and `ViewPrototypes.T3TerminalSurface` (`writeOutput`, `resetInput`).
  2. Fixed event names in `OriginalTerminalSurfaceView` (`OriginalPassthroughViews.ets`) from `input`/`resize` to `topInput`/`topResize` so Fabric delivers them to JS `onInput`/`onResize`.
  3. Added `writeOutput` / `resetInput` command handling, `captureRequest` -> `topCapture`, `focusRequest` / `autoFocus` focus control, `terminalKey` session reset, auto-scroll to bottom, and `fontFamily` prop registration in `PackageProvider.cpp` + `OriginalExpoCore058Owner.cpp`.

## 4. Route & Presentation Static Audit (`OriginalLegacyEnvelope.ets`)

- **Official iOS / RN sources**:
  - `apps/mobile/src/Stack.tsx` (all 124 routes: 82 `card`, 31 `formSheet`, 9 `fullScreenModal`, 2 `modal`)
  - `apps/mobile/src/features/layout/route-options.ts` (`pageRoute`, `sheetRoute`, `modalRoute`, `immersiveRoute`, `sheetAllowedDetents`)
- **Audit report**: `harmony/docs/route-presentation-audit-0.2.18.md`
- **Gaps fixed (3/3)**:
  1. Added `containedModal`, `transparentModal`, and `containedTransparentModal` handling to `OriginalLegacyEnvelope.ets` `publishDetachedSheets()` (matching `LegacyEnvelopePolicy.ts`).
  2. Honored `sheetAllowedDetents` on detached `RNSModalScreen` sheets (`detent: "full"` / `[1]` -> `100%`, numeric detents -> clamped `45%..95%`, fallback `80%`).
  3. Replaced hardcoded light `#FFF7F7F7` sheet container background with `Color.Transparent` so dark-mode sheets do not show a light rim/flash.

## 5. 12 Native Modules Method & Event Audit (`T3NativeControls`)

- **Official iOS / RN sources**: All 12 modules under `apps/mobile/modules/*`, specifically `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`.
- **Audit report**: `harmony/docs/native-modules-audit-0.2.18.md`
- **Gaps fixed in `OriginalT3BridgeModules088.cpp` + `OriginalT3NativeControlsModule.ets`**:
  1. Aligned `presentFile` signature to 5 arguments (`url, title, sourceIdentifier, identifier, webLink?`).
  2. Added `saveToMediaLibrary(url, mimeType, name)` matching iOS `T3NativeControlsModule.swift` (forwarding to existing `saveImageToLibrary`).
  3. Added `hasInstalledWidget(kind)` returning `Promise<boolean>` (`false`).
  4. Added `ViewPrototypes` entries for `SidebarTabBar`, `ScrollEdgeBleed`, `TitleMenuTapArea`, and `ContextSheetSize`.
