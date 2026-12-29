# T3 Code Harmony 0.2.18 — 12 Native Modules Method & Event Audit

Audited all 12 modules under `apps/mobile/modules/*` against Harmony C++ (`harmony/entry/src/main/cpp/`) and ArkTS (`harmony/entry/src/main/ets/`).

## Summary

- **Total modules**: 12
- **Aligned / Implemented on Harmony**: 6 core runtime modules (`t3-composer-editor`, `t3-native-controls` + `T3KeyboardCommands`, `t3-review-diff`, `t3-terminal`, `t3-voice-transcription`, `t3-web-socket`)
- **Platform-specific Android-only (not used on iOS)**: 3 (`t3-agent-notifications`, `t3-subscription-widget`, `t3-widget-expiry`) — JS gracefully skips on non-Android.
- **Remaining optional / degraded native modules (JS fallback exists, future phase)**: 3
  1. `t3-preview-tunnel` (`T3PreviewTunnel` / `T3TunnelWebView`): Used by `apps/mobile/src/features/browser/TunnelWebView.tsx` for Local Preview tunnel WebView; currently no Harmony ArkWeb tunnel view bridge.
  2. `t3-highlights` (Nitro HybridObject `T3Highlights`): Used by `apps/mobile/src/lib/highlights.ts` for native syntax highlighting; JS checks `NitroModules.hasHybridObject("T3Highlights")` and falls back cleanly when absent.
  3. `t3-source-text` (`SourceText` / `T3SourceText`): Used by `apps/mobile/src/features/files/SourceFileSurface.tsx` (falls back to `T3ReviewDiffSurface` or standard RN `Text` when unavailable).

## Detailed Method & Event Matrix

### 1. `t3-composer-editor` (`T3ComposerEditor`)

- **iOS source**: `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorModule.swift`
- **Harmony**: `OriginalT3BridgeModules088.cpp` + `OriginalComposerEditor.ets` + `PackageProvider.cpp` + `OriginalExpoCore058Owner.cpp`
- **Methods**: `writeContextClipboard`, `focus`, `blur`, `setSelection`, `readState` — **Implemented** (note: `readState` returns default stub object; interactive typing/submit/selection works via events).
- **Events**: `onComposerChange`, `onComposerSelectionChange`, `onComposerFocus`, `onComposerBlur`, `onComposerSubmit`, `onComposerPasteImages`, `onComposerPasteImagesPending`, `onComposerContextPress`, `onComposerPasteContext`, `onComposerPasteText`, `onComposerContentSizeChange` — **All 11 registered**.

### 2. `t3-review-diff` (`T3ReviewDiffSurface`)

- **iOS source**: `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffModule.swift`, `T3ReviewDiffView.swift`
- **Harmony**: `OriginalT3BridgeModules088.cpp` + `OriginalReviewDiffView.ets` + `PackageProvider.cpp` + `OriginalExpoCore058Owner.cpp`
- **Methods**: `setRowsJson(rowsJson, contentResetKey)`, `setTokensJson`, `setTokensPatchJson`, `scrollToFile`, `scrollToTop` — **All 5 implemented (0.2.18 fixed `contentResetKey`, `initialFileId`, `rows-decoded`, `rows-decode-failed`, `ListItem` stretch)**.
- **Events**: `onDebug`, `onVisibleFileChange`, `onToggleFile`, `onToggleViewedFile`, `onPressLine`, `onToggleComment`, `onPressNotice`, `onPullToRefresh` — **All 8 registered & emitted**.

### 3. `t3-terminal` (`T3TerminalSurface`)

- **iOS source**: `apps/mobile/modules/t3-terminal/ios/T3TerminalModule.swift`, `T3TerminalView.swift`
- **Harmony**: `OriginalT3BridgeModules088.cpp` + `OriginalPassthroughViews.ets` (`OriginalTerminalSurfaceView`) + `PackageProvider.cpp` + `OriginalExpoCore058Owner.cpp`
- **Constants**: `outputRevision: 1`, `hardwareKeyRevision: 4` — **Added in 0.2.18**.
- **Methods**: `writeOutput(data, reset)`, `resetInput()` — **Added in 0.2.18**.
- **Props**: All 14 props including `fontFamily` (**added in 0.2.18**).
- **Events**: `onInput` (`topInput`), `onResize` (`topResize`), `onCapture` (`topCapture`), `onPaste` (`topPaste`) — **Fixed in 0.2.18** (previously emitted unprefixed `input`/`resize` which Fabric dropped).

### 4. `t3-native-controls` (`T3NativeControls` + `T3KeyboardCommands`)

- **iOS source**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`, `T3KeyboardCommandsModule.swift`
- **Harmony**: `OriginalT3BridgeModules088.cpp` + `OriginalT3NativeControlsModule.ets` + `OriginalPassthroughViews.ets` + `PackageProvider.cpp`
- **Methods**:
  - `presentVideo`, `presentFile` (**5-arg signature fixed in 0.2.18**), `presentFiles`, `isFilePreviewFinished`, `updateFile`, `shareFileFromSource`, `saveToMediaLibrary` (**added in 0.2.18** alongside `saveImageToLibrary`), `hasInstalledWidget` (**added in 0.2.18**), `compressText`, `decompressText`, `is24HourFormat`, `isProtectedDataAvailable` — **Implemented**.
  - `generateDpopKey` / `dpopKeyMatches` / `signDpop` — Not exposed on `T3NativeControls` TurboModule yet (JS has pure-JS/WebCrypto fallback; Harmony native auth already has `DpopSigner.ets`, can bridge if needed).
- **Views**: `LayoutMetrics`, `PresentationSource`, `SegmentedControl`, `FrostedCutout`, `T3KeyboardCommands` implemented; `SidebarTabBar`, `ScrollEdgeBleed`, `TitleMenuTapArea`, `ContextSheetSize` ViewPrototypes registered in 0.2.18 (non-iOS/Duo layout helpers).
- **Events**: `onSelectionChange`, `onMetricsChange`, `onCommand`, `videoPlaybackChange`.

### 5. `t3-web-socket` (`T3WebSocket`)

- **iOS source**: `apps/mobile/modules/t3-web-socket/ios/T3WebSocketModule.swift`
- **Harmony**: `OriginalT3BridgeModules088.cpp` + `OriginalT3WebSocketModule.ets`
- **Methods**: `connect`, `sendText`, `sendBinary`, `close` — **All 4 implemented**.
- **Events**: `open`, `message`, `close`, `error` — **All 4 implemented**.

### 6. `t3-voice-transcription` (`T3VoiceTranscription`)

- **iOS source**: `apps/mobile/modules/t3-voice-transcription/ios/T3VoiceTranscriptionModule.swift`
- **Harmony**: `OriginalExpoGlassAndVoice088.cpp` + `OriginalExpoGlassAndVoiceModule.ets`
- **Methods**: `isAppleSpeechAvailable`, `prepareAppleSpeech`, `transcribeWithAppleSpeech`, `decodeRecording` — **Registered & bridged** (returns Apple Speech unavailable on Harmony so JS uses server/whisper fallback cleanly).

### 7. `t3-preview-tunnel` (`T3PreviewTunnel`)

- **iOS source**: `apps/mobile/modules/t3-preview-tunnel/ios/T3PreviewTunnelModule.swift`
- **Harmony**: **Not yet bridged** (gap: `resolveAccess`, `T3TunnelWebView` with `loadUrl`/`goBack`/`goForward`/`reload` and `onAccessRequest`/`onNavigationChange`/`onLoadError`/`onPageScroll`). Only affects `ThreadLocalPreview` tunnel WebView.

### 8. `t3-highlights` (Nitro `T3Highlights`)

- **iOS source**: `apps/mobile/modules/t3-highlights/cpp/HybridT3Highlights.hpp`
- **Harmony**: **Not yet bridged** (Nitro HybridObject; JS checks `NitroModules.hasHybridObject("T3Highlights")` and degrades gracefully without crash).

### 9. `t3-source-text` (`T3SourceText`)

- **iOS source**: `apps/mobile/modules/t3-source-text/ios/T3SourceText.mm`
- **Harmony**: **Not yet bridged** (custom Fabric text component; `SourceFileSurface.tsx` uses `T3ReviewDiffSurface` as primary native view).

### 10–12. Android-only modules (`t3-agent-notifications`, `t3-subscription-widget`, `t3-widget-expiry`)

- **iOS source**: None (Android-only modules).
- **Harmony**: Not required for iOS 1:1 parity; JS guards calls with `Platform.OS === "android"` or `requireOptionalNativeModule`.
