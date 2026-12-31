# T3 Code 鸿蒙 Fork 功能地图（HarmonyOS）

> 本文档是 `harmony/` 适配层的单一事实源，与 `harmony/scripts/check-harmony-fork-feature-map.mjs` 配套校验。

## 1. 上游同步基线与合入策略

- **当前交付/验收基线**：`0.2.34` / versionCode `1000136` / commit `e369a18056`（分支 `feat/harmony-upstream-sync-1229`；0.2.32→0.2.34 变更与真机复测见 `harmony/docs/parity-0.2.34-changes.md`）。
- **上游同步基线**：仍为 `0.2.29` / versionCode `1000131` / commit `0d035be23d`（上一同步基线 `98ee4fbc5c` / `0.2.28`）；`0.2.30`–`0.2.34` 为鸿蒙 fork 对齐修复迭代，**上游同步基线未追新**。
- **包身份**：`bundleName = com.qiuz.t3code.mobile`，`vendor = qiuziz`，定义于 `harmony/AppScope/app.json5` 与 `harmony/entry/src/main/module.json5`。
- **共享业务零修改边界**：严禁直接修改 `apps/mobile/` 与 `packages/`；所有平台差异与原生桥接统一收口在 `harmony/` 内消化。
- **同步合入策略**（复用桌面版 `.github/workflows/sync-upstream.yml` 范式）：
  1. 仅追踪上游稳定版 tag（忽略 nightly/prerelease），在独立同步分支 `sync/upstream-<tag>` 执行 merge。
  2. 无冲突时走 PR 合入并触发构建校验；若出现冲突，**终止自动合并并创建 `upstream-conflict` issue**，按 `冲突位置 / 上游意图 / fork 意图 / 影响 / 建议` 模板人工决策。
  3. 冲突优先在 `harmony/`（Metro transformer、shims、ArkTS、C++ NAPI）内消化，不向 `apps/mobile/` 与 `packages/` 渗透分支补丁。
  4. 每次上游同步后必须运行 `node harmony/scripts/check-harmony-fork-feature-map.mjs` 并复核 `harmony/docs/parity-0.2.34-changes.md`、`harmony/docs/parity-0.2.29-changes.md`、`harmony/docs/platform-branch-audit-0.2.29.md`、`harmony/docs/native-modules-audit-0.2.18.md`、`harmony/docs/sf-symbol-mapping-0.2.21.md`。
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
- **`harmony/metro/shims/`（37 个文件；0.2.29 原 34 → 0.2.30/0.2.31 增 `expoImage.js`、`providerIcon.js` 至 36 → 0.2.32 增 `expoLinkingRNLinking.js` 至 37）**：屏蔽或适配 Expo / Nitro / iOS 专用模块，核心包括 `harmony/metro/shims/platformIosCompat.js`、`harmony/metro/shims/appSymbol.js`、`harmony/metro/shims/nitroModules.js`、`harmony/metro/shims/expoSecureStore.js`、`harmony/metro/shims/expoSqlite.js`、`harmony/metro/shims/expoFileSystem.js`、`harmony/metro/shims/expoWidgets.js`、`harmony/metro/shims/expoLinkingRNLinking.js`、`harmony/metro/shims/webView.js`、`harmony/metro/shims/nativeShellPort.js`。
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
  - 折叠屏展开态：模拟/真机 `t3code_widefold` / `t3code_fold`，单独记账，不得用竖屏通过代替展开态通过。0.2.33 宽折屏复测：双栏、4-Tab 切换、蓝色选中态、Dock 间距与 Settings/Usage 可达通过；**4-Tab 非缺陷**（符合预期设计），**W04 文案截断本轮未复现**；因未连接 environment，Provider 图标/Usage Limits 数据/Composer/模型弹层为 BLOCKED（未验证），折叠/展开状态未运行。
- **隔离测试环境**：配对与回归使用独立 `qa-test` 服务端（`http://10.249.180.228:3779/`），严禁污染生产会话或系统设置。
- **原生模块已知缺口**（见 `harmony/docs/native-modules-audit-0.2.18.md`）：`t3-composer-editor` 缺 context chip 点击与图片粘贴；`t3-terminal` 缺完整 VT100/libghostty-vt 仿真；`t3-native-controls` 缺 `NATIVE-31` DPoP P-256 raw 密钥签名桥接；`t3-preview-tunnel` 待真机复测；3 个 Android 专属模块不适用。

## 4. 逐项功能认证矩阵

> 状态严格三态：`通过` / `失败` / `未验证`；“部分通过”“BLOCKED”只写入备注，不新增第四种状态。当前基线版本：`0.2.34`（`1000136`，commit `e369a18056`）；上游同步基线仍为 `0.2.29`，未追新。真机证据指针见 `harmony/docs/parity-0.2.34-changes.md`。
>
> 0.2.34 第 4 轮竖屏真机重点 4 项（D12 / D09 / 图片预览 / D01，按矩阵严格三态）：0 通过 / 3 失败（D09 / D12 / D01）/ 1 未验证（图片预览），备注中 D09、图片预览为部分通过；已通过项回归抽检 D03/D04/D05/D06/D07/D08/D13 为 7/7 通过；Show full message 未验证。0.2.33 第二轮重点 8 项：4 通过（D06/D08/D13/R01）/ 2 部分（D09/图片预览）/ 2 失败（D01/D12）；回归抽检 D03/D04/D05/D07/D10/D11/D16/D17/D18 为 9/9 通过；D02 的搜索历史项未直测。宽折屏仅 0.2.33 复测（部分验证）；D14/D15/D19 为共享代码 P2 残余。

### 4.1 基线差异项（D01–D19 / R01 / 图片预览 / Show full message）

| 功能模块 | 关键适配路径 | 竖屏（Mate 60 Pro） | 折叠屏展开态（`t3code_widefold`/`t3code_fold`） | 备注 / 依据 |
| --- | --- | --- | --- | --- |
| D01（P0）会话顶栏 Folder 打开 Files 抽屉 | `harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets`、`harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets` | 失败 | 未验证 | 0.2.34 仍失败：`headerItemPress` 已发（15:34:45.811 tag=1700 title=Open files reacts=true），但 `inspector:files` 被压入透明背景（`#00000000`）的 `CompactStackDestination` 并走完 `onWillAppear -> onWillShow -> onShown -> onActive`，未进入 `OriginalLegacyEnvelope`（`01-folder-diag.log` 中 `[LegacyEnvelope][diag]` 0 次）；伴随 234 条 `ArkUINode.h:758` 告警；无抽屉显示，透明 `NavDestination` 吞掉后续模型按钮点击（05a/05b 像素差 0.00%）。0.2.34 之后已删除 `[OriginalV5NativeHeader] press emit headerItemPress`/`press blocked` 临时日志（见 `parity-0.2.34-changes.md` §2.4），后续 D01 复测需改用 `[LegacyEnvelope][diag]` 等其他取证手段。 |
| D02 搜索历史/结果点击与系统 Back 退出搜索 | `harmony/entry/src/main/ets/originalCompactStack/OriginalCompactStackHost.ets`、`harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets`、`harmony/metro/rnoh-088/ScrollView.harmony.js` | 未验证 | 未验证 | 部分通过：0.2.32 系统 Back 关闭搜索、点击搜索结果进入会话已通过（当时因 R01 记部分通过）；0.2.33 R01 复测通过（搜索→结果→系统 Back→Cancel→首页行点击正常）；搜索历史项未直测，整体保留未验证。 |
| D03 `t3code://threads/<env>/<tid>` 冷/热深链 | `harmony/entry/src/main/ets/entryability/EntryAbility.ets`、`harmony/metro/shims/expoLinkingRNLinking.js` | 通过 | 未验证 | 0.2.32 修复（`isPlainThreadDeepLink`、cold URL 一次性消费与 RNLinking shim）；0.2.33 回归抽检通过，0.2.34 热深链 `06a-deeplink` 通过（无回归）。 |
| D04 底部磨砂导航栏与遮罩 | `harmony/entry/src/main/ets/originalSidebarDock/OriginalSidebarDock.ets` | 通过 | 未验证 | 0.2.32 通过（磨砂遮罩、描边与缝隙透字修复）；0.2.33/0.2.34 回归抽检通过。 |
| D05 Settings/Usage/PR 隐藏 Compose | `harmony/entry/src/main/ets/originalSidebarDock/OriginalSidebarDock.ets` | 通过 | 未验证 | 0.2.32 通过；0.2.33/0.2.34 回归抽检通过（Settings 无 Compose，底栏正常）。 |
| D06 会话顶栏标题不提前截断 | `harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets` | 通过 | 未验证 | 0.2.33 通过（标题字形宽 577/625px，0.2.32 为 254px）；0.2.34 回归 `02-thread-detail` 完整显示 `鸿蒙 RN 迁移需求接手排查` 与副标题。 |
| D07 Settings/Usage/PR 左对齐粗体标题与筛选胶囊 | `harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets`、`harmony/entry/src/main/resources/base/media/t3_nav_filter.svg` | 通过 | 未验证 | 0.2.32 修复三横线筛选图标与合并胶囊；0.2.33 回归通过；0.2.34 `Settings` 标题 `[51,163][943,239]` 左对齐粗体。 |
| D08 输入栏 `Ask anything` 垂直居中对齐 `+` | `harmony/entry/src/main/ets/originalRuntime/OriginalPassthroughViews.ets` | 通过 | 未验证 | 0.2.33 通过（`Ask anything` 中心 2534.5px vs `+` 中心 2533.5px，delta +1.0px）；0.2.34 回归 delta +1.0px。 |
| D09 会话底部正文/浮标压字与回底隐藏 | `harmony/metro/shims/legendList.js` | 失败 | 未验证 | 部分通过：0.2.34 常规会话末条底边 y=2171px，位于 `1/2` 浮标上方 108px、无压字；`v` 按钮 `enabled=false` 且中心深色像素 0px；输入栏下方 y=2612..2685 深色像素 0px。残余：长会话 `豆包每日自动签到` 上滑两屏后单次点 `v`（中心 630,2341）仅下滚一段未到底，`v` 仍 `enabled=true`（140px 深色像素）且浮于正文之上。0.2.34 之后已改动（端跟随/回底状态机重写，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| D10 首页 Provider 图标去黑底 `>_` 与叠字 | `harmony/metro/shims/providerIcon.js` | 通过 | 未验证 | 0.2.32 通过（恢复 Antigravity 彩色图标与官方 ACP 丝带 SVG）；0.2.33 回归首页与弹层无黑底 `>_`。0.2.34 之后已改动（`require('./expoImage.js')`，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| D11 输入栏模型按钮与上下文芯片 | `harmony/metro/shims/providerIcon.js` | 通过 | 未验证 | 0.2.32 通过（彩色模型图标 + `646K` 上下文芯片）；0.2.33 回归 `06c-up.json` 显示上下文芯片。0.2.34 之后已改动（`require('./expoImage.js')`，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| D12 模型切换弹层顶部留白 | `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets`、`harmony/metro/harmony-platform-transformer.cjs` | 失败 | 未验证 | 0.2.34 仍失败：`sheet_top=544px`，`grabber y=[575..590]`，`Favorites` 顶边 y=782px；总留白 238px，grabber 下方纯白 192px（y=604..784 深色像素 0px）。`--reset-cache` 未消除，`useBarInset` transform 在 0.2.34 仍无变化，待查。 |
| D13 CodeBuddy `CB` 角标完整无裁切 | `harmony/metro/shims/providerIcon.js` | 通过 | 未验证 | 0.2.33 通过（`CB` 节点 40×42px、蓝底胶囊 73×44px）；0.2.34 回归 `03-model-sheet` 同样完整。0.2.34 之后已改动（`require('./expoImage.js')`，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| D14 首页顶栏留白/BETA/筛选胶囊描边与分割线 | `harmony/entry/src/main/ets/originalWorkspaceHeader/WorkspaceHeaderPolicy.ts`、`harmony/entry/src/main/ets/originalRuntime/OriginalPassthroughViews.ets` | 失败 | 未验证 | P2 残余（共享代码）：顶栏几何仅做部分收紧；`BETA` 轻角标、筛选胶囊描边与 `Working` 分割线定义在 `apps/mobile` 共享组件，未越权修改；0.2.32 复核仍失败，0.2.33/0.2.34 未重新逐项复测。 |
| D15 Settings 行图标与行高密度 | `harmony/entry/src/main/ets/originalRuntime/OriginalSymbolMap.ets` | 失败 | 未验证 | P2 残余（共享代码）：4 组 Settings 图标映射已修正，但 159px 单行高度与字号密度由共享 `ListRowLayout`/`SettingsRow` 控制；0.2.32 复核仍失败，0.2.33/0.2.34 未重新逐项复测。 |
| D16 局部操作图标语义对齐 | `harmony/entry/src/main/ets/originalRuntime/OriginalSymbolMap.ets`、`harmony/entry/src/main/resources/base/media/t3_nav_ellipsis.svg` | 通过 | 未验证 | 0.2.32 通过（图钉 `pin`、菜单与命令图标对齐）；0.2.33 回归 `02-thread-detail.json`、`06b-up.json` 正常。0.2.34 之后已改动（`headerButtonSvg` 显式符号早退、`sidebar.right`→`close_sidebar`，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| D17 会话正文行内文件/线程标签与粗体内行内代码 | `harmony/entry/src/main/ets/originalRuntime/OriginalEnrichedMarkdown.ets` | 通过 | 未验证 | 0.2.32 通过（文件/线程 inline badge 与粗体递归解析）；0.2.33 回归通过。 |
| D18 PR/会话页右侧粗滚动条 | `harmony/metro/rnoh-088/ScrollView.harmony.js` | 通过 | 未验证 | 0.2.32 修复（强制 `showsVerticalScrollIndicator=false`、`showsHorizontalScrollIndicator=false`、`persistentScrollbar=false`）；0.2.33 回归通过（PR/会话无粗滚动条）。 |
| D19 Usage 标题字重与行距密度 | `harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets` | 失败 | 未验证 | P2 残余（共享代码）：`Usage` 标题已左对齐粗体；`TXY Local Quotas` 卡片行距密度在共享 `UsageLimitsSection` 等，0.2.32 记部分通过，0.2.33/0.2.34 未重新逐项复测。 |
| R01 搜索→结果→Back→Cancel 后首页行点击恢复 | `harmony/metro/rnoh-088/ScrollView.harmony.js` | 通过 | 未验证 | 0.2.33 修复并实测通过（`_isAnimating` 增加 96ms 活动帧判定，并保留 0.2.32 引入的 `MAX_MOMENTUM_ANIMATING_MS = 1500` 上限，避免丢失 momentumEnd 后长期吞点击）；证据 `08a-search-results`、`08b-r01-after-home-tap`。0.2.34 之后已移除 1500ms 上限，尚未真机验证/未发布，见 `parity-0.2.34-changes.md` §2.4。 |
| 图片预览（历史会话远程 HTTP 图片全屏预览） | `harmony/entry/src/main/ets/originalRuntime/OriginalT3NativeControlsModule.ets`、`harmony/entry/src/main/ets/entryability/EntryAbility.ets` | 未验证 | 未验证 | 部分通过：0.2.34 点击远程 HTTP 图片已走 PreviewKit（`canPreview -> openPreview -> openPreviewPhone`，`com.huawei.hmos.hipreview/ApiAbility`），不再跳华为系统浏览器；首次系统“文件预览服务”隐私同意框弹出后按 Back 返回 T3 Code（像素差 0.22%）。点“同意”后的预览器全屏图片渲染与第二张重开待补验。0.2.34 之后已改动（前后台门控、`finishKitSession`、探测看门狗，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布。 |
| Show full message 长用户消息折叠展开 | `harmony/metro/shims/legendList.js` | 未验证 | 未验证 | 0.2.33/0.2.34 实测会话中均无 >1500 字折叠用户消息样本，保留未验证；不再沿用 0.2.31 历史通过口径。 |

### 4.2 功能模块与双形态认证

| 功能模块 | 关键适配路径 | 竖屏（Mate 60 Pro） | 折叠屏展开态（`t3code_widefold`/`t3code_fold`） | 备注 / 依据 |
| --- | --- | --- | --- | --- |
| 5 步主线（冷启/会话/写路径 CC 收发/模型选择/设置/返回）      | `harmony/entry/src/main/ets/pages/OriginalWorkspaceRoot.ets`                                                                                           | 通过                | 通过                                            | `0.2.30` 宽折屏 `t3code_widefold` 实测通过（含 P0 FS 空写修复、Composer `resetGeneration` 同步与 Claude 端到端收发 `18a/18b/18c`）；0.2.33 竖屏回归抽检 D03/D04/D05/D07/D10/D11/D16/D17/D18 通过；0.2.34 竖屏回归抽检 D03/D04/D05/D06/D07/D08/D13 通过 |
| P1 扫码配对（权限弹窗、拒绝 Alert、跳设置、实时取景）        | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoCameraModule.ets`、`harmony/metro/rnoh-088/Alert.harmony.js`                                   | 通过                | 未验证                                          | `7e219defee` 修复；证据 `03`/`04`/`08`/`09`/`10`                                                                                                 |
| P1 扫码配对（`qa-test` 配对至 Connected 并删除）             | `harmony/entry/src/main/ets/originalRuntime/OriginalT3WebSocketModule.ets`                                                                             | 通过                | 通过                                            | `0.2.30` 宽折屏配对 `qa-test` 并验证连接状态（证据 `04-widefold-paired-qa`）                                                                     |
| P1 扫码配对（镜头实扫无效二维码弹窗）                        | `harmony/entry/src/main/ets/originalRuntime/OriginalExpoCameraModule.ets`                                                                              | 未验证              | 未验证                                          | 远程真机平放无法对准物理码；Alert 通道已单独验证                                                                                                 |
| P1 平台分支方案 B 白名单（Labs/Home/PRs/Settings）           | `harmony/metro/ios-parity-platform-files.cjs`、`harmony/metro/harmony-platform-transformer.cjs`                                                        | 通过                | 通过                                            | `0.2.30` 宽折屏 600vp 双栏、选中态、Provider 图标无叠字与底部遮罩实测通过（`05/06/07/08`）；0.2.33 宽折屏复测为 4 个 Dock Tab（会话/分支/Usage/Settings），**4-Tab 非缺陷**；W04 未复现 |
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
| P0 会话思考/命令折叠块（`LegendList`）                       | `harmony/metro/shims/legendList.js`                                                                                                                    | 通过                | 未验证                                          | `0.2.31` 补齐 `cancelScroll`/`anchorVisibleContent`/`state.*`，真机实测 `Worked for` 展开无报错；0.2.33 回归 `Worked for` 节点正常（D16）；`Show full message` 见 4.1（未验证）；`legendList.js` 0.2.34 之后已改动（端跟随/回底状态机重写，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布 |
| P1 模型切换弹层圆角与 Provider 图标（D10/D11/D13）           | `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets`、`harmony/metro/shims/providerIcon.js`                                  | 通过                | 未验证                                          | `0.2.31` `OriginalDetachedSheetHost` 上报 `headerHeightChange(0)` + 0.2.31 新增 24vp 拖拽头的 28vp 顶部圆角（弹层容器 28vp 圆角更早已有，`f96285a8a2`）；0.2.32 去黑底 `>_`/修角标；0.2.33 回归 D10/D11/D13 通过；0.2.34 回归 D13 通过；D12 顶部留白见 4.1（失败）；`providerIcon.js` 0.2.34 之后已改动（`require('./expoImage.js')`，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布 |
| P1 竖屏底栏、顶部导航与全量线框图标对齐 iOS                  | `harmony/entry/src/main/ets/originalSidebarDock/OriginalSidebarDock.ets`、`OriginalV5NativeHeader.ets`、`OriginalSymbolMap.ets`、`OriginalSvgView.ets` | 通过                | 通过                                            | `0.2.31` 全量切换对齐 iOS 矢量 SVG + 底部渐变遮罩；0.2.32–0.2.33 回归 D04/D05/D06/D07/D16/D18 通过；0.2.34 回归 D04/D05/D06/D07 通过；0.2.33 宽折屏 4-Tab 切换/选中态/Settings/Usage 可达通过（4-Tab 非缺陷、W04 未复现；未连 environment 项与折叠/展开未验证）；`OriginalV5NativeHeader.ets` 0.2.34 之后已改动（顶栏图标映射调整、press 日志删除，见 `parity-0.2.34-changes.md` §2.4），尚未真机验证/未发布 |
