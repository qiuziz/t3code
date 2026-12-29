# T3 Code Harmony 0.2.18 — 12 Native Modules Method & Event Audit (Revised Honest Status)

Audited all 12 modules under `apps/mobile/modules/*` against Harmony C++ (`harmony/entry/src/main/cpp/`) and ArkTS (`harmony/entry/src/main/ets/`).

> **Revision note (0.2.19)**: Corrected inflated "已对齐" labels from the initial 0.2.18 draft after cross-checking against QA's source-diff checklist (`harmony-source-diff-4da1383586.md`). Every partial implementation and stub is explicitly marked below.

## Summary (0.2.18 Baseline Status)

- **Total modules**: 12
- **Fully aligned on Harmony**: 1 (`t3-web-socket`)
- **Partially implemented (real runtime gaps listed per module)**: 5 (`t3-composer-editor`, `t3-review-diff`, `t3-terminal`, `t3-native-controls`, `t3-voice-transcription`)
- **Not bridged / missing on Harmony (JS fallback or noop)**: 3 (`t3-preview-tunnel`, `t3-highlights`, `t3-source-text`)
- **Android-only (not used on iOS)**: 3 (`t3-agent-notifications`, `t3-subscription-widget`, `t3-widget-expiry`)

## Detailed Method & Event Matrix (Honest 0.2.18 Baseline)

### 1. `t3-composer-editor` (`T3ComposerEditor`) — **部分实现 (Partial)**

- **iOS source**: `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorModule.swift`
- **Implemented**: `writeContextClipboard`, basic `TextArea` input & `onComposerChange` / `onComposerSubmit`.
- **Real gaps in 0.2.18**:
  - `NATIVE-01`: `readState()` was a hardcoded empty stub (`{ value: "", selection: {0,0}, eventCount: 0, pasteEventCount: 0 }`).
  - `NATIVE-01 / NATIVE-05`: `focus` / `blur` / `setSelection` commands were not handled in the ArkTS view.
  - `NATIVE-02 / 03 / 04`: context chip tap, `enterBehavior`, and image/large-text paste events not implemented.

### 2. `t3-review-diff` (`T3ReviewDiffSurface`) — **部分实现 (Partial)**

- **iOS source**: `apps/mobile/modules/t3-review-diff/ios/T3ReviewDiffModule.swift`, `T3ReviewDiffView.swift`
- **Implemented**: `setRowsJson`, `setTokensJson`, `setTokensPatchJson`, `scrollToFile`, `scrollToTop`, `rows-decoded`, `contentResetKey`, `initialFileId`, all 8 events registered.
- **Real gaps in 0.2.18**:
  - `NATIVE-06 / NATIVE-10`: Code line rows have **no horizontal scrolling** (long lines wrap or clip instead of horizontally panning like iOS `T3ReviewDiffView.swift`).

### 3. `t3-terminal` (`T3TerminalSurface`) — **部分实现 (Partial)**

- **iOS source**: `apps/mobile/modules/t3-terminal/ios/T3TerminalModule.swift`, `T3TerminalView.swift`
- **Implemented**: `outputRevision: 1`, `hardwareKeyRevision: 4`, `writeOutput`, `resetInput`, `topInput`, `topResize`, `topCapture`.
- **Real gaps in 0.2.18**:
  - `NATIVE-12`: `stripAnsiEscapeCodes()` stripped all ANSI escape sequences instead of rendering SGR colors/styles.
  - `NATIVE-15`: `topPaste` event not wired; no VT100/libghostty-vt emulator.

### 4. `t3-native-controls` (`T3NativeControls` + `T3KeyboardCommands`) — **部分实现 (Partial)**

- **iOS source**: `apps/mobile/modules/t3-native-controls/ios/T3NativeControlsModule.swift`, `T3KeyboardCommandsModule.swift`
- **Implemented**: `is24HourFormat`, `isFilePreviewFinished`, `presentVideo`, `presentFile` (5 args), `presentFiles`, `updateFile`, `shareFileFromSource`, `saveToMediaLibrary`, `hasInstalledWidget` (returns `false`), `compressText`, `decompressText`, `LayoutMetrics`, `PresentationSource`, `SegmentedControl`, `FrostedCutout`.
- **Real gaps in 0.2.18**:
  - `NATIVE-28`: `OriginalLayoutMetricsView` hardcoded `safeArea` to `{ top: 0, bottom: 0, left: 0, right: 0 }`.
  - `NATIVE-31`: `generateDpopKey`, `dpopKeyMatches`, `signDpop` not exposed on `T3NativeControls` TurboModule.
  - `NATIVE-19/21/23`: file/image preview delegates to system preview; `saveToMediaLibrary` uses document picker fallback rather than PhotoViewPicker/MediaLibrary.
  - `NATIVE-26/29/33`: `TitleMenuTapArea`, `ScrollEdgeBleed`, `SidebarTabBar`, `ContextSheetSize`, `T3KeyboardCommands`, `applyShowcaseOrientation` not implemented (unbacked `ViewPrototypes` removed in 0.2.19 to prevent Expo view-config errors).

### 5. `t3-web-socket` (`T3WebSocket`) — **已对齐 (Aligned)**

- **iOS source**: `apps/mobile/modules/t3-web-socket/ios/T3WebSocketModule.swift`
- **Implemented**: `connect`, `sendText`, `sendBinary`, `close` and events `open`, `message`, `close`, `error`.

### 6. `t3-voice-transcription` (`T3VoiceTranscription`) — **部分实现 (Partial)**

- **iOS source**: `apps/mobile/modules/t3-voice-transcription/ios/T3VoiceTranscriptionModule.swift`
- **Implemented**: `isAppleSpeechAvailable`, `prepareAppleSpeech`, `transcribeWithAppleSpeech`, `decodeRecording`.
- **Real gaps in 0.2.18**:
  - `NATIVE-45`: Speech recognizer locale was hardcoded to `zh-CN` instead of honoring requested locale / system locale.

### 7. `t3-preview-tunnel` (`T3PreviewTunnel`) — **缺失 (Missing)**

- **iOS source**: `apps/mobile/modules/t3-preview-tunnel/ios/T3PreviewTunnelModule.swift`
- **Gap (`NATIVE-34~36`)**: `resolveAccess` and `T3TunnelWebView` not bridged.

### 8. `t3-highlights` (Nitro `T3Highlights`) — **缺失 (Missing)**

- **iOS source**: `apps/mobile/modules/t3-highlights/cpp/HybridT3Highlights.hpp`
- **Gap (`NATIVE-17 / THREAD-CARD-10/11`)**: `harmony/metro/shims/nitroModules.js` returned `hasHybridObject: false`, leaving code blocks and diffs unhighlighted.

### 9. `t3-source-text` (`T3SourceText`) — **缺失 (Missing)**

- **iOS source**: `apps/mobile/modules/t3-source-text/ios/T3SourceText.mm`
- **Gap (`NATIVE-18`)**: Falls back to RN `Text` / `T3ReviewDiffSurface`.

### 10–12. Android-only modules (`t3-agent-notifications`, `t3-subscription-widget`, `t3-widget-expiry`) — **N/A for iOS parity**

---

## 0.2.22 Honest Status Update (2026-12-30)

Compared with the 0.2.18 baseline above, the following native module statuses have changed through 0.2.19–0.2.22 (all code compiled cleanly in 0.2.22 Release HAP; items marked `待上机` await Mate 60 Pro verification after QA finishes 0.2.20):

| Module                   | 0.2.18 Status | 0.2.22 Real Status          | Changes Since 0.2.18                                                                                                                                                                                                 |
| ------------------------ | ------------- | --------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `t3-composer-editor`     | 部分          | **部分（主链路已通）**      | `NATIVE-01` (`readState`/`focus`/`blur`, 0.2.20 已验) + `NATIVE-03` (`enterBehavior`, 0.2.22 待上机) + `NATIVE-04` (文本 `onPaste` -> `composerPaste`, 0.2.22 待上机)。未做：`NATIVE-02` chip 点击、剪贴板图片粘贴。 |
| `t3-review-diff`         | 部分          | **已对齐核心功能**          | `NATIVE-06/10` 横向滚动（0.2.20 已验）+ PR 行内评论 HTML/Markdown 渲染（0.2.21 待上机）。                                                                                                                            |
| `t3-terminal`            | 部分          | **部分（主链路已通）**      | `NATIVE-12` ANSI SGR 解析（0.2.19）+ `NATIVE-15` `onPaste` -> `topPaste`（0.2.22 待上机）。未做：完整 VT100/libghostty-vt 终端仿真器。                                                                               |
| `t3-native-controls`     | 部分          | **部分（主链路已通）**      | `NATIVE-28` 真 `safeArea` + `TYPE_CUTOUT` + `avoidAreaChange`（0.2.20/0.2.21）+ `NATIVE-33` `applyShowcaseOrientation`/`getInterfaceOrientation`（0.2.22 待上机）。未做：`NATIVE-31` DPoP P-256 raw 密钥签名。       |
| `t3-web-socket`          | 已对齐        | **已对齐**                  | 无变更。                                                                                                                                                                                                             |
| `t3-voice-transcription` | 部分          | **已对齐核心功能**          | `NATIVE-45` 系统/指定 locale 支持（0.2.20 hilog 已验）。                                                                                                                                                             |
| `t3-preview-tunnel`      | 缺失          | **已桥接（0.2.22 待上机）** | `NATIVE-34~36` 四层 1:1 桥接 `OriginalTunnelWebView`（ArkWeb）+ `OriginalT3PreviewTunnelModule`（`resolveAccess`）。                                                                                                 |
| `t3-highlights`          | 缺失          | **已桥接（0.2.20 已验）**   | `NATIVE-17` `T3Highlights` HybridObject 语法高亮（0.2.20 真机已验）。                                                                                                                                                |
| `t3-source-text`         | 缺失          | **判定无需改动**            | 由 `OriginalReviewDiffView` 与 `OriginalEnrichedMarkdown` 承载。                                                                                                                                                     |
| Android-only 3 modules   | N/A           | **N/A**                     | iOS 无对应实现。                                                                                                                                                                                                     |
