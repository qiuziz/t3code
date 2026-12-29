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

## 4. P1: LayoutMetrics `safeArea` Full Consistency with `OriginalRootSafeArea`

- **Official iOS / RN sources**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`, `harmony/entry/src/main/ets/originalSafeArea/OriginalRootSafeArea.ets`
- **Changes**:
  - Updated `OriginalLayoutMetricsView` (`OriginalPassthroughViews.ets`) to query all three AvoidArea types (`TYPE_SYSTEM`, `TYPE_CUTOUT`, `TYPE_NAVIGATION_INDICATOR`) matching `OriginalRootSafeArea.ets` and subscribe to `avoidAreaChange` events (with proper `off()` cleanup in `aboutToDisappear`).

## 5. P2: Support All `apps/mobile` Fonts in `OriginalExpoFontPackage.ets`

- **Official iOS / RN sources**: `apps/mobile/app.config.ts` (`DMSans_400Regular`, `DMSans_500Medium`, `DMSans_700Bold`, `MesloLGS-NF-Regular`, `MesloLGS-NF-Bold`), `expo-font` `EXFontLoader.swift`
- **Changes**:
  - Bundled all 5 `DMSans` / `MesloLGS-NF` font files into `harmony/entry/src/main/resources/rawfile/t3-original/fonts/`.
  - Upgraded `OriginalExpoFontPackage.ets` to register all 6 bundled font families (including `MaterialSymbols_400Regular`) and support dynamic `loadAsync(name, localUri)` / `loadFontFamilyAsync(name, faces)` instead of throwing `E_ORIGINAL_FONT_UNSUPPORTED`.

## 6. PR Diff Inline Comment HTML/Markdown Rendering

- **Official iOS / RN sources**: `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffView.swift` (L2305–2342)
- **Changes**:
  - Added `parseCommentInlineSpans()` in `OriginalReviewDiffView.ets` to strip HTML comments (`<!-- ... -->`) and raw HTML tags (`<picture>`, `<img>`, etc.), decode HTML entities, render `**bold**` and `\`code\``as styled ArkUI`Span`s, and show iOS-style `▸`/`▾`disclosure chevron with`maxLines(8)`.

## 7. P2: Complete SF Symbol Audit, Missing Icon Additions & Disambiguation

- **Official iOS / RN sources**: `apps/mobile/src/components/ui/AppSymbol.tsx` and all `apps/mobile/src/**/*.{ts,tsx}` icon usages
- **Changes**:
  - Added 41 previously unmapped SF Symbol / Lucide icon names used in `apps/mobile/src` to `OriginalSymbolMap.ets` (all verified against DevEco SDK `sysResource.js`) so they no longer fall back to `sys.symbol.circle`.
  - Disambiguated 15 colliding symbols onto distinct SDK glyphs.
  - Documented the complete mapping inventory in `harmony/docs/sf-symbol-mapping-0.2.21.md`.
