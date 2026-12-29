# T3 Code Harmony 0.2.21 (versionCode 1000123) Parity Changes

## 1. P1: Multi-Detent FormSheet Dragging (`sheetAllowedDetents` & `sheetInitialDetentIndex`)

- **Official iOS / RN sources**: `react-native-screens` `RNSScreen.mm` (`sheetAllowedDetents`, `sheetInitialDetentIndex`), `harmony/entry/src/main/ets/originalLegacyEnvelope/generated/components/RNSScreen.ts`
- **Changes**:
  - Replaced single-detent `resolveSheetDetentPercent` (45%–95% clamp) in `OriginalLegacyEnvelope.ets` with `resolveSheetSpec()` parsing all numeric detents (`0.25..1.0`) and `sheetInitialDetentIndex`.
  - Added `OriginalDetachedSheetHost` with vertical `PanGesture` to drag up/down between detents and dismiss when dragged past the lowest detent.

## 2. P1: Fullscreen Modal Theme / `contentStyle` Background

- **Official iOS / RN sources**: `react-native-screens` `RNSScreen.mm` (`contentStyle.backgroundColor`, UIKit system background adaptation)
- **Changes**:
  - Replaced hardcoded `#FF0F0F10` in `OriginalLegacyEnvelope.ets` with `resolveModalBg()`, respecting `isTransparent`, `contentStyle.backgroundColor`, and HarmonyOS `ConfigurationConstant.ColorMode` (light `#FFFFFFFF` / dark `#FF0F0F10`).

## 3. P2: Sheet Grabber (`sheetGrabberVisible`) & Backdrop Tap-to-Dismiss

- **Official iOS / RN sources**: `react-native-screens` `RNSScreen.mm` (`sheetGrabberVisible`, `UIModalPresentationFormSheet` dimming view tap dismissal)
- **Changes**:
  - Added native grabber pill (`36x5vp`) at top of `OriginalDetachedSheetHost` controlled by `sheetGrabberVisible` and wired backdrop scrim `.onClick()` to dismiss the sheet.
