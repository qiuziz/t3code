# T3 Code Harmony 0.2.29 平台分支审计与架构方案

- 审计范围：`apps/mobile/src/**` 与 `packages/**` 全部运行时源码（不含 `__tests__` / `*.test.*` / `*.spec.*`）
- 扫描统计：共 **168 个文件**含 `Platform.OS` / `Platform.select` / `process.env.EXPO_OS`：
  - **54 个文件**为纯 `=== "android"` / `!== "android"` 判断，在 `Platform.OS === "harmony"` 下天然走 iOS 分支；
  - **114 个文件**含 `=== "ios"`、`!== "ios"`、`Platform.select`、`EXPO_OS` 或直接传递 `Platform.OS`。

## 架构方案选择：方案 B（Metro 层作用域重写，`harmony/metro/harmony-platform-transformer.cjs`）

### 为什么不选方案 A（全局改 `Platform.harmony.js` 的 `OS: 'ios'`）

1. `harmony/scripts/build-harmony-bundle.mjs:120` 强校验产物包含 `OS: 'harmony'`（`hasHarmonyOs=true`）；
2. RNOH 与 `node_modules`（`react-native/Libraries/*`、`react-native-reanimated`、`react-native-screens`、`expo-*` 等）内部依赖 `Platform.OS === 'harmony'` 分发到 ArkTS TurboModule/Fabric；全局改为 `'ios'` 会把 UIKit 专用调用打向不存在的原生模块；
3. `apps/mobile/src` 内仍有明确必须保留 `"harmony"` 或非 iOS 分支的文件（如客户端元数据上报、WebView 平台标识、ArkWeb 不支持的 HTML5 PiP、UIKit 专用 `FullWindowOverlay` / `UIGlassEffect` / `SF Pro` / `Open in Safari` 文案等）。

### 方案 B 实现细节（零修改 `apps/mobile/`，保持单一共享 RN 代码库）

- 仅在 `T3_HARMONY_METRO=1` 时由 `harmony/metro/apply-harmony-metro.cjs` 注册 `harmony/metro/harmony-platform-transformer.cjs`；
- 仅对 `harmony/metro/ios-parity-platform-files.cjs` 中**逐文件审计通过的白名单（40 个文件）**，将 `Platform.OS` / `Platform.select` 导向 `harmony/metro/shims/platformIosCompat.js`（`OS: "ios"`，`select` 优先 `harmony -> ios -> native -> default`，其余属性透传原生 `Platform`）；
- 不影响 iOS / Android / Web 构建，不污染 `node_modules`，`hasHarmonyOs=true` 保持不变。

## 分类明细

### 一、纳入 iOS 对齐白名单（40 个文件，`harmony/metro/ios-parity-platform-files.cjs`）

- **P1 通知权限与 Agent Awareness**（原生桥 `OriginalExpoNotificationsModule.ets` 已接入 `@kit.NotificationKit`）：
  - `SettingsNotificationsRouteScreen.tsx`（:145 权限检查、:215 `resolveAgentAwarenessPlatformPresentation(Platform.OS, m)`）
  - `features/agent-awareness/notificationPermissions.ts`（:49 平台门禁）
- **P2 列表/安全区/下拉刷新/键盘避让/分享/弹窗/文案**：
  - `HomeScreen.tsx`（:249,661,989,1011）、`RecentSearchList.tsx`、`ThreadUndoNotice.tsx`
  - `PullRequestsScreen.tsx`（:120,324,332,334,385）、`PullRequestRouteScreen.tsx`（:470,591,1074-1079）、`PullRequestFilterSearchScreen.tsx`、`PullRequestLabelsScreen.tsx`、`pullRequestLink.ts`
  - `IssuesScreen.tsx`（:135,417,423-425）、`IssueRouteScreen.tsx`（:658 `{ url }`，`OriginalShareModule.ets` 已支持 `HYPERLINK`）、`IssueCandidatesSheet.tsx`
  - `ThreadRouteScreen.tsx`（:273）、`ThreadGuestShareSheet.tsx`、`ThreadWorkspaceSheet.tsx`、`ThreadHandoffSheet.tsx`、`ThreadListSelectionBar.tsx`、`ThreadNavigationSidebar.tsx`、`NewTaskDraftScreen.tsx`、`NewTaskContextPickerScreens.tsx`、`useFileChipShare.ts`
  - `SettingsRouteScreen.tsx`（:213-217 底部间距）、`ThreadSettingsSections.tsx`（:106 Labs 文案）、`ScheduledTaskPickerScreens.tsx`、`SettingsTextGeneratorModelsRouteScreen.tsx`、`SettingsVoiceModelsRouteScreen.tsx`、`PairingLinkDetails.tsx`
  - `ArchivedThreadsScreen.tsx`、`BrowserBar.tsx`、`TunnelWebView.tsx`
  - `Toast.tsx`（:67-91）、`ScreenScrollView.tsx`、`SheetScrollView.tsx`、`SheetFormScrollView.tsx`、`CameraPanel.tsx`、`Notice.tsx`、`RowPressable.tsx`、`CompactBrandTitle.tsx`、`AssistantCitationSheet.tsx`、`saveToMediaLibrary.ts`

### 二、通过鸿蒙 ArkTS 原生补齐（不改共享 JS）

- **相机权限 + ScanKit 实时扫码 + AlertManager 桥**：`OriginalExpoCameraModule.ets`、`OriginalPassthroughViews.ets`、`module.json5`、`harmony/metro/rnoh-088/Alert.harmony.js`（提交 `7e219defee`）
- **跟手边缘侧滑返回**：`OriginalCompactStackHost.ets` 新增 `edgeBackOffsetX`、`.translate({ x: this.edgeBackOffsetX })`、`onActionUpdate` / `onActionCancel` 与 `animateTo` 回弹
- **SVG `<Pattern>` 填充**：`OriginalSvgView.ets` 新增 `RNSVGPattern` 收集与 `OffscreenCanvas` 离屏平铺 `createPattern`，支撑 `UsageLimitsPooled.tsx` 条纹配额条

### 三、明确排除（保留 `"harmony"` / 非 iOS 分支）

- **真实平台标识**：`authClientMetadata.ts`（不向服务端伪报 `iOS`）、`HtmlRenderWebView.tsx`、`McpAppWebView.tsx`、`DeviceStreamWebView.tsx`
- **文案与字体事实**：`ThreadFilesRouteScreen.tsx`（保留 `Open in browser`，不写 `Open in Safari`）、`TextAppearanceSection.tsx` / `fontFamilies.ts`（鸿蒙无 SF Pro / SF Mono）
- **鸿蒙平台限制 / iOS 专属原生框架**：
  - `BrowserPreviewRouteScreen.tsx:122-126`：ArkWeb 不支持 HTML5 Video PiP（与 Android WebView 同类限制）
  - `SettingsScheduledTasksRouteScreen.tsx:1264,1357`：`@expo/ui/community/datetime-picker` 的 `spinner` 为 UIKit 专用，保留 `default`
  - `features/agent-awareness/capabilities.ts`：iOS ActivityKit Live Activities 专属
  - `IncomingShareProvider.tsx`（iOS App Group）、`GlobalVoiceInputControl.tsx`（iOS `FullWindowOverlay`）、`GlassBackdrop.tsx` / `GlassSurface.tsx`（iOS 26 `UIGlassEffect`）、`NativeWorkspaceColumns*.tsx`（iPad UIKit SplitView）
  - 核心启动/导航/编辑器/语音/媒体底层（`App.tsx`、`startup.ts`、`Stack.tsx`、`AdaptiveWorkspaceLayout.tsx`、`ThreadDetailScreen.tsx`、`ThreadFeed.tsx`、`ComposerSurface.tsx`、`EnrichedMarkdownText.tsx`、`VoiceInputProvider.tsx` 等）沿用既有鸿蒙原生桥接，避免触发 UIKit 缺失符号
