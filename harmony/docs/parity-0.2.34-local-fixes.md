# T3 Code Harmony 0.2.34 (versionCode 1000136) 变更与验收记录

- **基线提交**：`5facc188ad8755461331340b5f9811cbf9e96581`（分支 `feat/harmony-upstream-sync-1229`）
- **版本**：`versionName: "0.2.34"` / `versionCode: 1000136`（`harmony/AppScope/app.json5`）
- **共享代码校验**：`apps/mobile/` 与 `packages/` **0 改动**；全部修复位于鸿蒙原生层（`ets`）与平台适配层（`harmony/metro/`）。

## 一、修复项与 iOS 出处

### 1. P0 — R01：返回首页后列表会话点击无响应

- **根因**：
  - 双重叠加导致：
    1. `OriginalCompactStackHost.ets:195,273-277` 中，点击返回时 `forwardOriginalBack()` 先发出 `dismiss(true)`，而 ArkUI `NavDestination` 随后才异步触发 `onWillDisappear`/`onHidden`。按 iOS V5 栈状态机（`apps/mobile/src/native/createV5StackNavigator.ios.tsx:204-256` & `apps/mobile/src/features/layout/createWorkspaceStackNavigator.ios.tsx:517-520`），迟到的 `willDisappear` 会重新把 `nativePopSource` 置为已弹出的路由并调用 `threadSelectionDeferral.hold(true)`，而 `Home` 的 `onDidAppear` 查不到已弹出的路由（`nativeStackPopAction` 返回 `null`），导致 `threadSelectionDeferral` 永久锁死，首页所有列表项点击在 `AdaptiveWorkspaceLayout.tsx:601-602` 被无限挂起。
    2. 未实现 `RNSSheetHost` 时，点 Folder 会留下未关闭的 `WorkspaceInspectorSheet` 挂载态（`workspace-inspector-sheet.tsx:28-50`）。
- **改动**：
  - `harmony/entry/src/main/ets/originalCompactStack/OriginalCompactStackHost.ets`：在 `CompactStackDestination` 增加 `dismissEmitted` 保护；`forwardOriginalBack()` 按 UIKit 顺序依次 emit `willDisappear` → `didDisappear` → `dismiss(true)`，并在 `.onWillDisappear()`/`.onHidden()` 拦截已 dismiss 路由的迟到回调，杜绝 `nativePopSource` / `threadSelectionDeferral.hold(true)` 泄漏。
- **iOS 出处**：
  - `apps/mobile/src/native/createV5StackNavigator.ios.tsx:127-160, 204-256`
  - `apps/mobile/src/features/layout/createWorkspaceStackNavigator.ios.tsx:517-520`
  - `apps/mobile/src/features/layout/AdaptiveWorkspaceLayout.tsx:601-612`

### 2. P0 — D01：已有会话顶栏 Folder 按钮无响应

- **根因**：
  - `ThreadHeader.tsx:134-138` → `ThreadRouteScreen.tsx:1004-1010` → `AdaptiveWorkspaceLayout.tsx:532-541, 1001-1005` 通过 `WorkspaceInspectorSheet` → `PaneSheet.tsx:10-19` → `react-native-screens` `<FormSheet>`（`SheetBase.tsx` → `RNSSheetHost`）弹出文件树。鸿蒙侧缺少 `RNSSheetHost` 原生实现，且 Metro 按 `react-native-screens/package.json` 的 `"react-native": "src/index"` 解析到 `src/components/modals/sheet/SheetBase.tsx`。
- **改动**：
  - 新增 `harmony/metro/shims/formSheet.js`：基于 RN `Modal` 实现 `SheetBase`（支持 `detents`、`initialDetentIndex` 含 `"last"`、`preferredCornerRadius`、`prefersGrabberVisible`、`nativeContainerStyle` 及完整 `onWillAppear`/`onDidAppear`/`onWillDisappear`/`onDidDisappear`/`onNativeDismiss`/`onDismiss` 回调闭环）。
  - `harmony/metro/apply-harmony-metro.cjs`：正则拦截 `/react-native-screens/(src|lib/commonjs|lib/module)/components/modals/sheet/SheetBase.(tsx|ts|js)` 到 `formSheet.js`。
- **iOS 出处**：
  - `apps/mobile/src/features/threads/ThreadHeader.tsx:134-138`
  - `apps/mobile/src/features/threads/ThreadRouteScreen.tsx:1004-1010`
  - `apps/mobile/src/features/layout/AdaptiveWorkspaceLayout.tsx:532-541, 1001-1005`
  - `apps/mobile/src/features/layout/workspace-inspector-sheet.tsx:18-71`
  - `apps/mobile/src/components/ui/PaneSheet.tsx:10-19`

### 3. P0 — 远程图片/文件预览跳外部华为浏览器且 Back 退出 App

- **根因**：
  - `harmony/entry/src/main/ets/originalRuntime/OriginalT3NativeControlsModule.ets:401` 对 `isRemoteHttpUri(targetUri)` 直接跳过 `filePreview`，落入 `context.startAbility(ohos.want.action.viewData)` 唤起外部华为浏览器。
- **改动**：
  - `harmony/entry/src/main/ets/originalRuntime/OriginalT3NativeControlsModule.ets`：引入 `@kit.NetworkKit`（`http`），新增 `downloadRemoteToCache()`，在 `openSessionFlow()` 对远程 HTTP/HTTPS 资源先下载到 `context.cacheDir` 临时文件并转 sandbox URI，走鸿蒙应用内 `filePreview.canPreview` / `filePreview.openPreview` 预览（关闭时自动清理临时文件），对齐 iOS 先下载再应用内预览的闭环。
- **iOS 出处**：
  - `apps/mobile/modules/t3-native-controls/ios/T3NativeFilePresentation.swift:31, 62-75`
  - `apps/mobile/modules/t3-native-controls/ios/T3NativeImageViewer.swift`

### 4. D12：模型切换弹层顶部空白（~192px）

- **根因**：
  - `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets:383-388` 在 `!supportedLegacyHeader(props)` 时直接 `return`，未调用 `reportHeaderHeight()`，导致 `headerHeightChange(0)` 缺失，`useBarInset()` 回退到 `insets.top + IOS_NAV_BAR_HEIGHT`。
- **改动**：
  - `OriginalLegacyEnvelope.ets` 在 `!supportedLegacyHeader(props)` 分支显式将 `measuredHeaderHeight = 0` 并调用 `this.reportHeaderHeight()`。
- **iOS 出处**：
  - `apps/mobile/src/features/threads/ThreadSettingsSheet.tsx:1244-1255`
  - `apps/mobile/src/components/ui/AppBar.tsx:131-134, 202`

### 5. D14：首页筛选胶囊冷启直角（与 BETA 角标说明）

- **根因**：
  - `harmony/entry/src/main/ets/originalRuntime/OriginalPassthroughViews.ets:791-835` 中 `OriginalBlurGlassView` 未读取 `desc.rawProps.borderRadius`，导致 `<Chip glass>`（`All environments` / `All projects` / `Select`）冷启绘制直角。
  - BETA 角标核查：上游共享源码 `apps/mobile/src/lib/mobileBranding.ts:3-8` 仅对 `development`/`preview` 返回 `"Dev"`/`"Nightly"`，`production` 返回 `null`；iOS 基线图来自旧版 beta 包，遵循硬规则不在共享代码中伪造 `BETA`。
- **改动**：
  - `OriginalPassthroughViews.ets` 的 `OriginalBlurGlassView` 读取 `borderRadius` / `borderTopLeftRadius` 并应用 `.borderRadius(this.cornerRadius).clip(this.cornerRadius > 0)`。
- **iOS 出处**：
  - `apps/mobile/src/components/ui/Chip.tsx:26-66`
  - `apps/mobile/src/features/home/ThreadListFilters.tsx:33-114`
  - `apps/mobile/src/lib/mobileBranding.ts:3-8`

### 6. D13（P2 部分修复）：`providerIcon.js` 渐变图标 `idx` 未定义与角标右距

- **改动**：`harmony/metro/shims/providerIcon.js` 修复 `packageIcon.paths.map(function (p, idx)` 漏参并增加 `corner` 角标 `marginRight` 防贴字。
- **说明**：Favorites 第 5–7 行（`antigravity`）图标与 D09 底部裁切需后续排查/如涉共享代码另行请示。

### 7. D15 / D19 核查结论（未改共享代码）

- **D15（Settings 行高）**：共享源码 `apps/mobile/src/components/ui/ListRowLayout.tsx:38-44`（`min-h-14 py-3`），实测鸿蒙行高占屏比 `5.8%` 与 iOS `5.4%` 一致（差异来自上游新增 `Sharing & access`、`Navigation tabs` 两行），质检官已确认通过。
- **D19（Usage 卡片密度）**：共享源码 `UsageLimitsSection.tsx` 与 iOS 一致；鸿蒙页面展示动态 `Wrapped 2026` 卡片与底部浮栏，与 iOS 子页基线结构不同，不改共享代码。

## 二、构建、签名与真机验收

- **构建产物**：`/workspace/t3-release-out/t3code-harmony-0.2.34-release-signed.hap`
- **大小**：`74,411,417` bytes
- **SHA-256**：`746a262783008cd306740ec6190b1e6faeec5de64eea4ebbdbe3adc3b48a3cc1`
- **HBC 校验**：`workspace.runtime.bundle` 魔数 `c6 1f bc 03`（38,301,963 bytes）
- **verify-app**：`Digest verify result: true (SHA-256)` / `verify: Verify success` / `verify-app success`
- **真机验收（Mate 60 Pro `FMR0223C13000110`）**：
  - 5 步主线通过（冷启 → 进会话 → 只读消息 → 模型弹层 → Settings → 返回列表）
  - QA R01 最小复现路径（冷启 → 进会话 → Back → 进会话 → 点 Folder → 关 Folder → Back → 再点列表）通过
  - 连续 5 轮「进会话 → Folder → 关闭 → Back → 进另一会话」（覆盖顶部/置顶与 `Working` 分组会话）及第 6 轮回归全部可打开
  - D01 / D12 / D14 / D15 / D19 均已留真机截图证据（`/workspace/t3-evidence/0.2.34-20261231/`）
  - `hilog` 无新增 JS 报错
