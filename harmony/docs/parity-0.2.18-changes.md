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
