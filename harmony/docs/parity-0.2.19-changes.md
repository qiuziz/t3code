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

## 3. NATIVE-06 / NATIVE-10: Diff Code Line Horizontal Scrolling

- **Official iOS / RN sources**: `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffView.swift`
- **Changes**:
  - Wrapped diff code line `Text` (both syntax-tokenized and plain) in `OriginalReviewDiffView.ets` inside a horizontal `Scroll` (`ScrollDirection.Horizontal`, `maxLines(1)`) so long code lines scroll horizontally without wrapping or clipping.

## 4. NATIVE-12: Terminal ANSI SGR Color & Style Rendering

- **Official iOS / RN sources**: `apps/mobile/modules/t3-terminal/ios/T3TerminalSurfaceView.swift`
- **Changes**:
  - Replaced plain ANSI stripping in `OriginalTerminalSurfaceView` (`OriginalPassthroughViews.ets`) with `parseAnsiTerminalSpans()` supporting SGR 0/1/2/3/22/23/30–37/39/90–97, 256-color `38;5;N`, and truecolor `38;2;R;G;B`, rendered via styled ArkUI `Span`s while keeping stripped plain text for `topCapture`.

## 5. NATIVE-45: Voice Transcription Locale Follows Setting / System Locale

- **Official iOS / RN sources**: `apps/mobile/modules/t3-voice-transcription/ios/T3VoiceTranscriptionModule.swift`
- **Changes**:
  - Updated `OriginalT3VoiceTranscriptionModule` (`OriginalExpoGlassAndVoiceModule.ets`) to resolve the requested `locale` parameter or `i18n.System.getSystemLocale()` instead of hardcoding `"zh-CN"`, falling back to `"zh-CN"` only if CoreSpeechKit lacks a model for the requested locale.

## 6. THREAD-CARD-10/11 & NATIVE-17: `T3Highlights` Syntax Highlighting Bridge

- **Official iOS / RN sources**: `apps/mobile/modules/t3-highlights/ios/`, `apps/mobile/src/lib/highlights.ts`, `apps/mobile/src/lib/highlights.generated.ts`
- **Changes**:
  - Implemented `T3Highlights` HybridObject (`tokenize(code, languageId) -> ArrayBuffer`) in `harmony/metro/shims/nitroModules.js` emitting exact `Uint32Array` `[tokenEnd, styleIndex]` + `LINE_END (0xffffffff)` records matching `HIGHLIGHTS_THEME_STYLES` (light & dark), and updated `NitroModules.hasHybridObject("T3Highlights")` to return `true`.
  - Unlocks syntax highlighting across all thread code blocks, shell commands, and Review/PR diff code lines with zero edits to `apps/mobile`.

## 7. NATIVE-70: HUKS AES-256-GCM Encrypted SecureStore with Legacy Plaintext Migration

- **Official iOS / RN sources**: `expo-secure-store` iOS Keychain implementation, `apps/mobile/src/lib/secureStore.ts`
- **Changes**:
  - Upgraded `OriginalExpoSecureStoreModule.ets` to encrypt stored secrets using HarmonyOS Universal Keystore (`@kit.UniversalKeystoreKit` `huks` AES-256-GCM, key alias `com.qiuz.t3code.securestore.aes256`, prefix `__t3_huks_v1__:`).
  - Added transparent legacy plaintext read + in-place migration on `getValueWithKeyAsync` so existing pairing credentials from <=0.2.18 are preserved seamlessly without re-pairing.
