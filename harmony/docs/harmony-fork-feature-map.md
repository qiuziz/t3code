# T3 Code 鸿蒙 Fork 功能地图（HarmonyOS）

> 本文档是 `harmony/` 适配层的单一事实源，与 `harmony/scripts/check-harmony-fork-feature-map.mjs` 配套校验。

## 1. 上游同步基线与合入策略

- **当前同步基线**：`0.2.29` / versionCode `1000131` / commit `0d035be23d`（分支 `feat/harmony-upstream-sync-1229`，上一基线 `98ee4fbc5c` / `0.2.28`）。
- **包身份**：`bundleName = com.qiuz.t3code.mobile`，`vendor = qiuziz`，定义于 `harmony/AppScope/app.json5` 与 `harmony/entry/src/main/module.json5`。
- **共享业务零修改边界**：严禁直接修改 `apps/mobile/` 与 `packages/`；所有平台差异与原生桥接统一收口在 `harmony/` 内消化。
- **同步合入策略**（复用桌面版 `.github/workflows/sync-upstream.yml` 范式）：
  1. 仅追踪上游稳定版 tag（忽略 nightly/prerelease），在独立同步分支 `sync/upstream-<tag>` 执行 merge。
  2. 无冲突时走 PR 合入并触发构建校验；若出现冲突，**终止自动合并并创建 `upstream-conflict` issue**，按 `冲突位置 / 上游意图 / fork 意图 / 影响 / 建议` 模板人工决策。
  3. 冲突优先在 `harmony/`（Metro transformer、shims、ArkTS、C++ NAPI）内消化，不向 `apps/mobile/` 与 `packages/` 渗透分支补丁。
  4. 每次上游同步后必须运行 `node harmony/scripts/check-harmony-fork-feature-map.mjs` 并复核 `harmony/docs/parity-0.2.29-changes.md`、`harmony/docs/platform-branch-audit-0.2.29.md`、`harmony/docs/native-modules-audit-0.2.18.md`、`harmony/docs/sf-symbol-mapping-0.2.21.md`。
- **已知参考差异**：`origin/main:docs/fork-feature-map.md` 与 `origin/main:scripts/check-fork-feature-map.mjs` 在当前仓库尚未落地，本文档与校验脚本为鸿蒙侧独立基线实现。

## 2. 鸿蒙适配层全景清单

### 2.1 Metro 方案 B 白名单（41 个文件）

- **配置入口**：`harmony/metro/apply-harmony-metro.cjs`、`harmony/metro/harmony-platform-transformer.cjs`、`harmony/metro/metro.config.cjs`
- **白名单注册文件**：`harmony/metro/ios-parity-platform-files.cjs`
- **登记数量**：`41` 个文件（注：`harmony/docs/platform-branch-audit-0.2.29.md` 文中旧写 40 个，以代码实际 `IOS_PARITY_PLATFORM_FILES.size === 41` 为准）。
- **设计约束**：保留 `Platform.OS === "harmony"`（满足 `harmony/scripts/build-harmony-bundle.mjs` 第 120 行 `hasHarmonyOs` 强校验），仅对白名单内文件将 `Platform.OS` / `Platform.select` 重定向至 `harmony/metro/shims/platformIosCompat.js`（`select` 优先级：`harmony -> ios -> native -> default`）。
- **分类覆盖**：
  - P1 通知与 Agent Awareness（2 个）：`SettingsNotificationsRouteScreen.tsx`、`notificationPermissions.ts`。
  - P2 首页 / PR / Issue / Thread 布局、安全区、下拉刷新、分享与弹窗（20 个）：`HomeScreen.tsx`、`PullRequestsScreen.tsx`、`IssuesScreen.tsx`、`ThreadRouteScreen.tsx` 等。
  - P2 设置 / 选择器 / 归档 / 浏览器外壳 / UI 原语（19 个）：`SettingsRouteScreen.tsx`、`ThreadSettingsSections.tsx`、`ArchivedThreadsScreen.tsx`、`BrowserBar.tsx`、`TunnelWebView.tsx`、`Toast.tsx` 等。

### 2.2 `rnoh-088` 覆写与 `shims` 目录

- **`harmony/metro/rnoh-088/`（19 个文件）**：覆写 RNOH 0.88.1 内置 JS 模块，核心包括 `harmony/metro/rnoh-088/Alert.harmony.js`、`harmony/metro/rnoh-088/Platform.harmony.js`、`harmony/metro/rnoh-088/SafeAreaView.harmony.js`、`harmony/metro/rnoh-088/ScrollView.harmony.js`、`harmony/metro/rnoh-088/Image.harmony.js`、`harmony/metro/rnoh-088/BackHandler.harmony.js`、`harmony/metro/rnoh-088/RefreshControl.harmony.js`、`harmony/metro/rnoh-088/Switch.harmony.js`。
- **`harmony/metro/shims/`（34 个文件）**：屏蔽或适配 Expo / Nitro / iOS 专用模块，核心包括 `harmony/metro/shims/platformIosCompat.js`、`harmony/metro/shims/appSymbol.js`、`harmony/metro/shims/nitroModules.js`、`harmony/metro/shims/expoSecureStore.js`、`harmony/metro/shims/expoSqlite.js`、`harmony/metro/shims/expoFileSystem.js`、`harmony/metro/shims/expoWidgets.js`、`harmony/metro/shims/webView.js`、`harmony/metro/shims/nativeShellPort.js`。
- **底层 HAR 依赖**：`harmony/libs/react_native_openharmony-0.88.1.verified.har`、`harmony/libs/ppd-ffrt-1.1.10.verified.har`。

### 2.3 C++ NAPI 原生桥（`harmony/entry/src/main/cpp/`）

- **构建入口**：`harmony/entry/src/main/cpp/CMakeLists.txt`
- **T3 业务桥接与核心 Runtime**：
  - `harmony/entry/src/main/cpp/originalRuntime/OriginalT3BridgeModules088.cpp`（T3 业务模块桥）
  - `harmony/entry/src/main/cpp/originalRuntime/OriginalExpoCamera088.cpp`（相机与扫码权限桥）
  - `harmony/entry/src/main/cpp/originalRuntime/OriginalExpoNotifications088.cpp`（通知桥）
  - `harmony/entry/src/main/cpp/originalRuntime/OriginalExpoAudio088.cpp`、`OriginalExpoClipboard088.cpp`、`OriginalExpoCrypto088.cpp`、`OriginalExpoDevice088.cpp`、`OriginalExpoDocumentPicker088.cpp`、`OriginalExpoFileSystem088.cpp`、`OriginalExpoGlassAndVoice088.cpp`、`OriginalExpoHaptics088.cpp`、`OriginalExpoImagePicker088.cpp`、`OriginalExpoNetwork088.cpp`、`OriginalExpoSecureStore088.cpp`、`OriginalExpoSharing088.cpp`、`OriginalShare088.cpp`、`OriginalSvg088.cpp`、`OriginalFileCollation088.cpp`
  - 手势与动画：`OriginalReanimated048Package.h`、`OriginalWorklets014Package.h`、`OriginalRNGH35ModulePackage.h`
- **布局与导航包**：`harmony/entry/src/main/cpp/originalCompactStack/OriginalCompactStackPackage.cpp`、`harmony/entry/src/main/cpp/originalSafeArea/OriginalSafeAreaFabricPackage.cpp`、`harmony/entry/src/main/cpp/originalSidebarDock/OriginalSidebarDockPackage.cpp`、`harmony/entry/src/main/cpp/originalWorkspaceHeader/OriginalWorkspaceHeaderPackage.cpp`、`harmony/entry/src/main/cpp/originalWorkspaceSplit/OriginalWorkspaceSplitPackage.cpp`、`harmony/entry/src/main/cpp/originalWorkspaceTabs/OriginalWorkspaceTabsPackage.cpp`、`harmony/entry/src/main/cpp/originalLegacyEnvelope/OriginalLegacyEnvelopePackage.cpp`
- **Expo Core 与键盘**：`harmony/entry/src/main/cpp/originalExpoCore/OriginalExpoCore058Package.cpp`、`harmony/entry/src/main/cpp/originalExpoCore/OriginalExpoLinkingPackage.cpp`、`harmony/entry/src/main/cpp/keyboard/OriginalKeyboardPackage.cpp`

### 2.4 ArkTS 原生桥与 SF Symbol 符号映射

- **核心 ArkTS 原生模块（`harmony/entry/src/main/ets/originalRuntime/`）**：
  - T3 专属：`OriginalT3NativeControlsModule.ets`、`OriginalT3ComposerEditorModule.ets`、`OriginalT3WebSocketModule.ets`、`OriginalTunnelWebView.ets`、`OriginalReviewDiffView.ets`、`OriginalEnrichedMarkdown.ets`、`OriginalDpopSignatureCodec.ts`
  - 系统与 Expo 桥：`OriginalAlertManagerModule.ets`、`OriginalExpoCameraModule.ets`、`OriginalExpoNotificationsModule.ets`、`OriginalExpoAudioModule.ets`、`OriginalExpoClipboardModule.ets`、`OriginalExpoDocumentPickerModule.ets`、`OriginalExpoFileSystemModule.ets`、`OriginalExpoGlassAndVoiceModule.ets`、`OriginalExpoHapticsModule.ets`、`OriginalExpoImagePickerModule.ets`、`OriginalExpoNetworkModule.ets`、`OriginalExpoSecureStoreModule.ets`、`OriginalExpoSharingModule.ets`、`OriginalShareModule.ets`、`OriginalSvgView.ets`、`OriginalWebView.ets`、`OriginalPassthroughViews.ets`
- **导航与分栏宿主**：`harmony/entry/src/main/ets/originalCompactStack/OriginalCompactStackHost.ets`（含跟手边缘侧滑返回 `edgeBackOffsetX`）、`harmony/entry/src/main/ets/originalWorkspaceSplit/OriginalWorkspaceSplit.ets`、`harmony/entry/src/main/ets/originalWorkspaceTabs/OriginalWorkspaceTabs.ets`、`harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets`、`harmony/entry/src/main/ets/originalSidebarDock/OriginalSidebarDock.ets`、`harmony/entry/src/main/ets/originalSafeArea/OriginalRootSafeArea.ets`
- **SF Symbol 映射**：`harmony/entry/src/main/ets/originalRuntime/OriginalSymbolMap.ets` 与清单文档 `harmony/docs/sf-symbol-mapping-0.2.21.md`（共映射 **222** 个 SF Symbol 至 **184** 个 DevEco SDK 已校验的 `sys.symbol.*`）。

## 3. 鸿蒙专属定制与发布规则

### 3.1 OTA 发布规则（`https://hap.qiuz.site/`，防 `10024` / `10008`）

- 托管路径：`txy:/root/www/hap/`，新版本 manifest 必须基于上一版可用 manifest 派生，禁止手写字段。
- 关键字段强约束：
  - `bundleName`: `"com.qiuz.t3code.mobile"`
  - `label`: `"T3 Code Harmony"`
  - `deployDomain`: `"hap.qiuz.site"`（**仅裸域名，严禁带 `https://`**，否则触发 AppGallery 错误 **`10008`**）
  - `icons`: `{ "normal": "https://hap.qiuz.site/t3code-icon.png", "large": "https://hap.qiuz.site/t3code-icon.png" }`（**严禁**使用不存在的 `icon-normal.png` / `icon-large.png`，404 会触发 **`10024`**）
  - `minAPIVersion` / `targetAPIVersion`: 固定 `"5.0.1(13)"`（**严禁**改为 `"6.0.2(22)"`，否则触发 **`10024`**）
- Manifest 签名：使用 `manifest-sign-tool-1.0.0.jar -operation sign -mode localjks -keystore ... -keystorepasswd ... -privatekey t3code -keyaliaspasswd ...` 签名。
- 发布核验闭环：上传签名 `.hap` 与 `manifest-<ver>-<code_hash>.json5` 并同步至 `manifest.json5`；更新 `index.html` 全部版本号、文件名、SHA-256 与变更说明；确认 manifest、`.hap`、`t3code-icon.png` 三个 URL 均为 HTTP 200；真机执行 `aa start -A ohos.want.action.viewData -U "store://enterprise/manifest?url=..."` 验证 `HAS_10024=False`、`HAS_10008=False`、`HAS_LABEL=True`。

### 3.2 签名与双形态验收边界

- **HAP 签名校验**：Release 包须通过 `hap-sign-tool verify-app`（`0.2.29` 基线产物大小 `74,299,990` bytes，SHA-256 `7b9a85f1190ec6b39592993878e081acf07dfd501b2e24bc86390ef214285f29`）。
- **双形态验收边界**：
  - 竖屏主验收设备：Mate 60 Pro（`FMR0223C13000110`）。
  - 折叠屏展开态：模拟/真机 `t3code_widefold` / `t3code_fold`，单独记账，不得用竖屏通过代替展开态通过。
- **隔离测试环境**：配对与回归使用独立 `qa-test` 服务端（`http://10.249.180.228:3779/`），严禁污染生产会话或系统设置。
- **原生模块已知缺口**（见 `harmony/docs/native-modules-audit-0.2.18.md`）：`t3-composer-editor` 缺 context chip 点击与图片粘贴；`t3-terminal` 缺完整 VT100/libghostty-vt 仿真；`t3-native-controls` 缺 `NATIVE-31` DPoP P-256 raw 密钥签名桥接；`t3-preview-tunnel` 待真机复测；3 个 Android 专属模块不适用。

## 4. 逐项功能认证矩阵

> 状态严格三态：`通过` / `失败` / `未验证`。基线版本：`0.2.31`（`1000133`，Mate 60 Pro 竖屏真机逐项点击验收 + 宽折屏 `t3code_widefold` 回归通过）。

| 功能模块                                                     | 关键适配路径                                                                                                                                           | 竖屏（Mate 60 Pro） | 折叠屏展开态（`t3code_widefold`/`t3code_fold`） | 备注 / 基线依据                                                                                                                                  |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------- | ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| 5 步主线（冷启/会话/写路径 CC 收发/模型选择/设置/返回）      | `harmony/entry/src/main/ets/pages/OriginalWorkspaceRoot.ets`                                                                                           | 通过                | 通过                                            | `0.2.30` 宽折屏 `t3code_widefold` 实测通过（含 P0 FS 空写修复、Composer `resetGeneration` 同步与 Claude 端到端收发 `18a/18b/18c`）               |
| P1 扫码配对（权限弹窗、拒绝 Alert、跳设置、实时取景）        | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoCameraModule.ets`、`harmony/metro/rnoh-088/Alert.harmony.js`                                   | 通过                | 未验证                                          | `7e219defee` 修复；证据 `03`/`04`/`08`/`09`/`10`                                                                                                 |
| P1 扫码配对（`qa-test` 配对至 Connected 并删除）             | `harmony/entry/src/main/ets/originalRuntime/OriginalT3WebSocketModule.ets`                                                                             | 通过                | 通过                                            | `0.2.30` 宽折屏配对 `qa-test` 并验证连接状态（证据 `04-widefold-paired-qa`）                                                                     |
| P1 扫码配对（镜头实扫无效二维码弹窗）                        | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoCameraModule.ets`                                                                              | 未验证              | 未验证                                          | 远程真机平放无法对准物理码；Alert 通道已单独验证                                                                                                 |
| P1 平台分支方案 B 白名单（Labs/Home/PRs/Settings）           | `harmony/metro/ios-parity-platform-files.cjs`、`harmony/metro/harmony-platform-transformer.cjs`                                                        | 通过                | 通过                                            | `0.2.30` 宽折屏 600vp 双栏、6 枚 Tab SVG 图标、#007AFF 选中态、Provider 图标无叠字与底部实底遮罩均已实测通过（`05/06/07/08`）                    |
| P1 设置开关（开态蓝 / 关态灰）                               | `harmony/metro/rnoh-088/Switch.harmony.js`                                                                                                             | 通过                | 未验证                                          | 证据 `31`/`29`                                                                                                                                   |
| P1 通知子页（`SettingsNotificationsRouteScreen`）            | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoNotificationsModule.ets`                                                                       | 未验证              | 未验证                                          | 已入白名单并接 `@kit.NotificationKit`，未单独截屏验收                                                                                            |
| P2 跟手边缘侧滑返回（`Labs -> Settings`）                    | `harmony/entry/src/main/ets/originalCompactStack/OriginalCompactStackHost.ets`                                                                         | 通过                | 未验证                                          | `edgeBackOffsetX` 实时跟随与回弹；证据 `30`                                                                                                      |
| P2 Usage Limits 与 SVG `<Pattern>` 渲染                      | `harmony/entry/src/main/ets/originalRuntime/OriginalSvgView.ets`                                                                                       | 通过                | 通过                                            | `0.2.30` 补齐根 `fill="none"` 透传，宽折屏 Usage 与侧栏 Provider 图标实测通过（`06-widefold-usage`）                                             |
| P2 代码/Diff 语法高亮（`t3-highlights`）                     | `harmony/entry/src/main/ets/originalRuntime/OriginalReviewDiffView.ets`                                                                                | 通过                | 未验证                                          | `0.2.20` 真机已验（见 `native-modules-audit-0.2.18.md`）                                                                                         |
| P2 语音转写 locale 跟随（`t3-voice-transcription`）          | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoGlassAndVoiceModule.ets`                                                                       | 通过                | 未验证                                          | `0.2.20` hilog 已验（`NATIVE-45`）                                                                                                               |
| P2 预览隧道（`t3-preview-tunnel` / `OriginalTunnelWebView`） | `harmony/entry/src/main/ets/originalRuntime/OriginalTunnelWebView.ets`                                                                                 | 未验证              | 未验证                                          | 四层桥接完成（`0.2.22`），待上机验收                                                                                                             |
| P2 编辑器 `enterBehavior` 与文本粘贴（`t3-composer-editor`） | `harmony/entry/src/main/ets/originalRuntime/OriginalT3ComposerEditorModule.ets`                                                                        | 未验证              | 通过                                            | `0.2.30` 修复 `OriginalComposerEditorView` `resetGeneration`/`mostRecentEventCount` 同步，宽折屏输入/草稿入队/发送/清空闭环通过（`18a/18b/18c`） |
| P2 方向锁与展示模式（`NATIVE-33`）                           | `harmony/entry/src/main/ets/originalRuntime/OriginalT3NativeControlsModule.ets`                                                                        | 未验证              | 未验证                                          | `applyShowcaseOrientation` 已实现，待双形态验收                                                                                                  |
| P2 OTA 安装链路（`hap.qiuz.site` 防 `10024`/`10008`）        | `harmony/AppScope/app.json5`、`harmony/entry/src/main/module.json5`                                                                                    | 通过                | 未验证                                          | `0.2.31`（`1000133`）已发布至 `hap.qiuz.site`，Mate 60 Pro 真机 `aa start` OTA 冒烟验证 `HAS_10024=False`/`HAS_10008=False`/`HAS_LABEL=True`     |
| P0 会话思考/命令折叠块与长消息展开（`LegendList`）           | `harmony/metro/shims/legendList.js`                                                                                                                    | 通过                | 未验证                                          | `0.2.31` 补齐 `cancelScroll`/`anchorVisibleContent`/`state.*`，Mate 60 Pro 真机实测 `Worked for 8m 31s` 与 `Show full message` 展开无报错        |
| P0 模型切换弹窗留白/圆角与 Gemini/Provider 图标              | `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets`、`harmony/metro/shims/providerIcon.js`                                  | 通过                | 未验证                                          | `0.2.31` `OriginalDetachedSheetHost` 上报 `headerHeightChange(0)` + 28vp 顶部圆角，补齐 Antigravity/Gemini SVG 与 `CB`/`DO`/`GW` 角标防截断      |
| P1 竖屏底栏、顶部导航与全量线框图标对齐 iOS                  | `harmony/entry/src/main/ets/originalSidebarDock/OriginalSidebarDock.ets`、`OriginalV5NativeHeader.ets`、`OriginalSymbolMap.ets`、`OriginalSvgView.ets` | 通过                | 通过                                            | `0.2.31` 竖屏/折叠屏全量切换对齐 iOS 矢量 SVG + 底部渐变遮罩，恢复上游 `AppSymbol.tsx` 渲染，顶部 Folder/Git/Terminal 与设置页图标实测对齐       |
