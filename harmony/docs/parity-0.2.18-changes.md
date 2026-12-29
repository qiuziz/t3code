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

## 6. QA 0.2.17 P1/P2 Fixes & Platform Branch Audit

- **P1 Missing switches on General & Source control & issues (`Switch.harmony.js` + `metro.config.cjs`)**:
  - **Official iOS / RN sources**: `apps/mobile/src/components/ui/ThemedSwitch.tsx` (`IosSwitch` -> `react-native` `Switch`), `apps/mobile/src/components/ui/ListToggleRow.tsx`, `apps/mobile/src/components/ui/ScopedSwitchRow.tsx`.
  - **Root cause**: On iOS, `RCTSwitchShadowNode` reports intrinsic `UISwitch` size `51x31pt`. In RNOH, `SwitchShadowNode` (`ShadowNodes.h:27`) is a plain `ConcreteViewShadowNode` with no `measureContent()`, so Yoga laid out every `<Switch>` at `0x0` (invisible on General and Source control & issues).
  - **Fix**: Added `harmony/metro/rnoh-088/Switch.harmony.js` to `RNOH_FILE_OVERRIDES` in `harmony/metro/metro.config.cjs` applying default `{ width: 51, height: 31 }` style before caller `props.style`, and rebuilt Hermes `workspace.runtime.bundle`.
- **P2 Settings header right icon showing gear instead of filter/plus (`OriginalV5NativeHeader.ets`)**:
  - **Official iOS / RN sources**: `apps/mobile/src/features/settings/components/SettingsEnvironmentFilterButton.tsx`, `apps/mobile/src/features/settings/SettingsScheduledTasksRouteScreen.tsx`, `apps/mobile/src/components/ui/AppBar.tsx`.
  - **Root cause**: `headerButtonSymbol()` checked `label.includes('setting')` and `label.includes('new task')` before checking explicit SF Symbol `iconName`, hijacking `line.3.horizontal.decrease` ("Filter settings") to `gearshape` and `plus` ("New task") to `square_and_pencil`.
  - **Fix**: Always resolve explicit `iconName` first (`line.3.horizontal.decrease` -> `sys.symbol.funnel`, `plus` -> `sys.symbol.plus`), falling back to `label` heuristics only when `iconName` is empty.
- **P2 Legal WebView top-right icon showing pen nib instead of Safari compass (`OriginalSymbolMap.ets`, `OriginalV5NativeHeader.ets`)**:
  - **Official iOS / RN source**: `apps/mobile/src/features/settings/components/SettingsLegalDocumentRouteScreen.tsx` (`icon: "safari"`).
  - **Root cause**: HarmonyOS `sys.symbol.compass` is a drawing compass (圆规/pen nib), not a navigation compass.
  - **Fix**: Mapped `safari` -> `sys.symbol.discover` and `safari.fill` -> `sys.symbol.discover_circle_fill`.
- **P2 `parity-0.2.16-changes.md` iOS path typo**:
  - Corrected `apps/mobile/modules/t3-review-diff-surface/ios/` to `apps/mobile/modules/t3-review-diff/ios/`.
- **P2 About `Rate T3 Code` & Settings root `Sharing & access` / `Navigation tabs` (Confirmed Upstream Behavior — Not a Harmony Bug)**:
  - `apps/mobile/src/features/settings/SettingsAboutRouteScreen.tsx:144-147`: `Rate T3 Code` is rendered unconditionally.
  - `apps/mobile/src/features/settings/SettingsRouteScreen.tsx:137, 156, 275`: `Sharing & access` and `Navigation tabs` are rendered unconditionally in current upstream `apps/mobile` (newer than the iOS 2.5.0 baseline screenshots `SET-01.jpg` / `SET-26.jpg`).
- **Platform Branch Audit (`Platform.OS` / `.ios.*` / `Platform.select`)**:
  - `harmony/metro/metro.config.cjs:48` already sets `platforms: ["harmony", "ios", "native"]`, so all 23 `*.ios.*` files in `apps/mobile/src` resolve automatically on Harmony.
  - `Platform.select` count in `apps/mobile/src`: **0**.
  - `Platform.OS` stays `'harmony'` (no spoofing per `PORTING.md`); missing switches were caused by RNOH `SwitchShadowNode` lacking `51x31` intrinsic size, not a `Platform.OS` branch.
