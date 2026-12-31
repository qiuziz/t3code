# T3 Code 鸿蒙 0.2.32→0.2.34 变更与真机复测记录

- **分支**：`feat/harmony-upstream-sync-1229`
- **当前交付/验收基线**：`0.2.34` / versionCode `1000136` / commit `e369a18056`
- **上游同步基线**：仍为 `0.2.29` / versionCode `1000131` / commit `0d035be23d`（`0.2.30`–`0.2.34` 为鸿蒙 fork 对齐修复迭代，未追新上游）
- **共享业务代码**：`apps/mobile/` 与 `packages/` 零修改（`git diff 0d035be23d..e369a18056 -- apps/mobile packages` 为空）
- **真机设备**：Huawei Mate 60 Pro（`FMR0223C13000110`，1260×2720，density 3.25，竖屏）；宽折屏 `127.0.0.1:5557`（2584×1828）
- **复测日期**：2026-12-31

## 1. 版本与提交

| 版本 | versionCode | 集成提交 | 主要主题 |
| --- | --- | --- | --- |
| `0.2.32` | `1000134` | `c06abfbd80`（补充清理 `782a49b7f4`） | 搜索返回键/深链/滚动条、底栏与顶栏图标、Provider 图标、弹层 transformer、行内 Markdown、D09 初版 inset 轮询 |
| `0.2.33` | `1000135` | `5facc188ad` | R01 动量吞点击修复、D06/D08/D13 第二轮、D09 LegendList 端跟随重写、图片预览会话生命周期 |
| `0.2.34` | `1000136` | `e369a18056` | D09 显式 `scrollToOffset`、远程图片/视频下载沙箱后 PreviewKit、D01 `[LegacyEnvelope][diag]` 诊断、D12 `--reset-cache` 复测 |

## 2. 主要修复清单（0.2.32→0.2.34）

### 2.1 0.2.32（`c06abfbd80` / `782a49b7f4`，1000134）

- **D02 搜索态系统返回键 / 搜索交互**：`OriginalV5NativeHeader.ets` 暴露 `registerBackDismiss`，`OriginalCompactStackHost.ets` 在 `NavDestination.onBackPressed` 优先关闭搜索；`ScrollView.harmony.js` 增加 `_isAnimating` 动量丢失自愈上界，防止永久吞点击。
- **D03 深链路由**：`EntryAbility.ets` 新增普通线程深链判定与冷启动/热启动投递路径；新增 `harmony/metro/shims/expoLinkingRNLinking.js`，并在 `apply-harmony-metro.cjs` / `metro.config.cjs` 注册 `expo-linking` 的 `./RNLinking` 映射。
- **D04 / D05 底部导航栏**：`OriginalSidebarDock.ets` 增加多段渐变遮罩与磨砂描边；非 Threads Tab 隐藏右侧 Compose 按钮。
- **D06 / D07 / D16 顶栏与图标**：`OriginalV5NativeHeader.ets` / `WorkspaceHeaderPolicy.ts` 反转右侧按钮顺序、合并胶囊、清理双省略号、标题左对齐粗体；新增 `t3_nav_filter.svg`、`t3_nav_ellipsis.svg`；`OriginalSymbolMap.ets` 对齐图钉/菜单/筛选/终端图标。
- **D08 输入栏占位符对齐**：`OriginalPassthroughViews.ets` 调整 `TextArea` 字号、行高与上下 padding，使 `Ask anything` 与 `+` 同中线。
- **D10 / D11 / D13 Provider 图标**：`providerIcon.js` 移除黑底 `>_` 回退图标、恢复 Antigravity 彩色资源与 ACP 丝带 SVG、收紧多图标角标布局并扩大双字母角标槽位。
- **D12 弹层留白探索**：`harmony-platform-transformer.cjs` 将 `nested-stacks.tsx` 的 `headerShown` 仅保留 iOS 原生 header（真机留白未消除）。`OriginalLegacyEnvelope.ets` detached sheet 路径（`OriginalDetachedSheetHost`）的 `headerHeightChange(0)` 与 0.2.31 新增 24vp 拖拽头的 28vp 顶部圆角来自 `b4072ecc4b`（弹层容器自身的 28vp 顶部圆角更早已有，源自 `f96285a8a2`）；合并后 HEAD 的 `OriginalLegacyPushDestination.projectHeader` 另有 `40447c079b` 新增的 `!supportedLegacyHeader → measuredHeaderHeight=0 → reportHeaderHeight()` 上报 `headerHeightChange(0)`。
- **D17 行内 Markdown**：`OriginalEnrichedMarkdown.ets` 支持粗体内递归行内代码、文件/线程引用行内标签，`782a49b7f4` 移除局部 builder 声明以通过 ArkTS 编译。
- **D18 滚动条**：`ScrollView.harmony.js` 强制 `showsVerticalScrollIndicator=false`、`showsHorizontalScrollIndicator=false`、`persistentScrollbar=false`。
- **D09 初版**：`legendList.js` 通过 120ms 轮询 Reanimated `SharedValue` 同步 `contentInsetEndAdjustment` 至 `paddingBottom`，并允许 inset 归零回落。

### 2.2 0.2.33（`5facc188ad`，1000135）

- **D01 顶栏 Folder 事件前置修复**：`OriginalV5NativeHeader.ets` 的 `ForEach` key 纳入 `disabled`/图标等状态（`slotRenderKey`），避免 `canOpenFiles` 迟到导致按钮永久禁用；同时补充 `press emit headerItemPress` 日志。
- **D06 / D08 / D13 第二轮残余**：`cleanHeaderText` 还原 UIKit 主动插入的 `…\n`；`TextArea` 上移 5vp 对齐 `+`；`providerIcon.js` 对 inline 角标统一 `minWidth`/移除裁剪，修复 `CB` 被压成单字。
- **R01 搜索返回后首页行点击失活**：`ScrollView.harmony.js` 的 `_isAnimating` 增加基于 `onScroll` 活动帧的动量判定（`IS_ANIMATING_TOUCH_START_THRESHOLD_MS`=16ms 的 `×6` 即 96ms 内无新帧即恢复点击），并保留 `MAX_MOMENTUM_ANIMATING_MS = 1500` 上界（该上界由 0.2.32 引入），避免丢失 `onMomentumScrollEnd` 长期吞点击。
- **D09 LegendList 重写**：`legendList.js` 引入端跟随状态机、延迟 `onReady` 到首次 contentSize、补齐 `useKeyboardScrollToEnd` 的 `freeze` 与 `scrollMessageToEnd`，并把 `isAtEnd`/`isFollowingEnd` 纳入 metrics 通知。
- **图片预览生命周期**：`OriginalT3NativeControlsModule.ets` 改为 `PreviewSession` 会话化 Promise；`openPreview` 成功不再等价于会话结束，以 `hasDisplayed` 探针 + `EntryAbility` 前后台生命周期判断真实关闭后才 resolve；`isFilePreviewFinished` 在预览期间为 false、关闭后 true；`dismissFile` 幂等。`EntryAbility.ets` 新增前后台通知回调。
- **D12 inset transform 尝试**：`harmony-platform-transformer.cjs` 将 `useBarInset.ts` 中 3 处 `Platform.OS === "android"` 扩展为 `android || harmony`（cache key v5），未改动 iOS 分支。

### 2.3 0.2.34（`e369a18056`，1000136）

- **D09 显式滚底偏移**：`legendList.js` 记录含 `paddingBottom` 的布局内容高度 `layoutContentLengthRef`，新增 `scrollToEndWithOffset`，以 `scrollToOffset({ offset: max(0, contentLength - scrollLength), animated })` 替代只滚到最后一个子节点底部的原生 `scrollToEnd()`；自动跟随、SharedValue 变更重试与 `v` 按钮回底统一走显式偏移。
- **远程图片/视频不再外跳浏览器**：`OriginalT3NativeControlsModule.ets` 对 `http://` / `https://` 媒体先用 `@kit.NetworkKit` HTTP GET 下载到 `cacheDir/t3-preview-remote/preview-<ts>-<seq>.<ext>`（解析 Content-Type 与 URL 扩展名、100MB 上限、15s/60s 超时），再走 PreviewKit 本地 `canPreview -> openPreview -> hasDisplayed` 关闭检测；下载前 prune 旧临时文件，会话结束/失败/dismiss 清理；远程 URL 禁止进入 `startAbility(viewData)` 外部查看分支，本地路径行为保持不变。
- **D01 临时诊断日志**：`OriginalLegacyEnvelope.ets` 的 `publishDetachedSheets` 新增 `[LegacyEnvelope][diag]` 日志（host rows 数量、逐 row tag/owner/activity/presentation/type/hasRealScene/contentExists/passesFilter、detachedSheets 结果），不改变过滤与呈现逻辑。
- **D12 复测**：0.2.34 构建带 `--reset-cache`，真机留白仍与 0.2.32/0.2.33 一致，说明当前 `useBarInset` transform 未改变该留白。
- **版本号**：`harmony/AppScope/app.json5` 由 `0.2.33 / 1000135` 升至 `0.2.34 / 1000136`（仅版本两值）。

### 2.4 0.2.34 之后（未真机验证/未发布）

- **R01 动量吞点击补充**：`ScrollView.harmony.js` 的 `_isAnimating` 移除 `MAX_MOMENTUM_ANIMATING_MS = 1500` 上限；未配对 `onMomentumScrollBegin` 仅在近 96ms 仍有 `onScroll` 活动帧或 begin 后 96ms 内视为动量中，长减速期间持续拦截点击、帧停止后恢复点击。`_handleScroll` 在未配对 momentum-begin 超过 96ms 且距上一帧间隔也超过 96ms（新帧突发起始）时先置 `_lastMomentumScrollEndTime = now`，关闭陈旧 begin，避免后续流式跟随的程序化 `onScroll` 帧把它复活。该改动晚于交付基线 `e369a18056`，尚未真机验证与发布。
- **D03 深链 query 归一化**：`EntryAbility.ets` 的 `isPlainThreadDeepLink` 按 React Navigation（vendored `@react-navigation/core` `queryString.parse`，鸿蒙 RN bundle 的 `getStateFromPath` 实际使用）的归一化（trim + 去掉一个前导 `?`/`#`/`&`）做 fail-closed 校验，形态如 `??prompt=`、`? prompt=`、`?&prompt=` 不再绕过原生 prompt 拦截。尚未编译、未真机验证。
- **D17 行内 Markdown 表格与粗体收敛**：`OriginalEnrichedMarkdown.ets` 为 link 徽标补前缀宽度、italic 分支按 `run.bold` 选字重、删除 `kind === 'bold'` 死分支，`MdInlineRun.kind` 移除未产出的 `'bold'`。尚未编译、未真机验证。
- **D09 端跟随/回底状态机重写**：`legendList.js` 移除 `PROGRAMMATIC_SCROLL_WINDOW_MS` 800ms 窗口，改为 `programmaticEndRef` + `chasingEndRef`（160ms 稳定窗口）状态机；拖动/交互期间 `wrappedOnScroll`、`wrappedOnContentSizeChange`、`scheduleFollowScroll`、`nudgeFollowFromPoll` 一律用户拖动优先并清 retry；`endThresholdFor` 显式 ratio 下限由 24px 收紧为 `Math.max(1, h * ratio)`；空态 `onReady` 使用独立 key（`currentKey + "#empty"`）；新增 `prependedRef` 标记消费；命令式 `scrollToEnd` 先清除流式跟随排队的 retry，且仅非动画调用补一次 160ms 重试；`ScrollView.harmony.js` 的 `_isAnimating` 不再设 1500ms 上界。尚未编译、未真机验证。
- **图片预览生命周期重写**：`OriginalT3NativeControlsModule.ets` 新增 `PreviewLifecycleHub` 前后台状态（`hostForeground`/`isHostForeground`）、`probing`/`probingSinceMs` 看门狗与 `hostInBackground && backgroundObserved` 门控；回前台重置 `openedAtMs` 并复位 `probing`；新增 `finishKitSession`（先 `closePreviewSafe` 再 `completeSession`），远程文件写入后 `fsyncSync`。尚未编译、未真机验证。
- **顶栏图标映射调整并移除 D01 press 日志**：`OriginalV5NativeHeader.ets` 的 `headerButtonSvg` 对显式 SF Symbol 名（未命中 SVG 规则）直接 `return undefined`，不再被 `title` 启发式截胡；`headerButtonSymbol` 将 `sidebar.right` 判为 `sys.symbol.close_sidebar`，label 回退新增 `close sidebar`/`hide sidebar` 分支；同时删除 `press()` 中 `[OriginalV5NativeHeader] press emit headerItemPress` 与 `press blocked` 诊断日志（0.2.33 为 D01 补的临时取证日志），后续 D01 复测需改用 `[LegacyEnvelope][diag]` 等其他取证手段。尚未编译、未真机验证。
- **Provider 图标 require 切换**：`providerIcon.js` 将 `require('expo-image').Image` 改为 `require('./expoImage.js').Image`（保留 0.2.35 合并后的 `idx`/`marginRight` 布局）。尚未编译、未真机验证。

> 以上 §2.4 改动（R01、D03、D17、D09、图片预览、顶栏图标/press 日志、Provider 图标）均晚于交付基线 `e369a18056`，尚未编译、真机验证与发布；与 0.2.34 真机验收记录对应的是基线版本。

## 3. 真机复测结果摘要

### 3.1 0.2.34 第 4 轮竖屏复测

- 被测版本：`0.2.34` / `1000136` / commit `e369a18056`，`build-harmony-bundle.mjs --reset-cache`
- **第 4 轮重点 4 项（按矩阵严格三态）**：0 通过 / **3 失败（D09、D12、D01）** / **1 未验证（图片预览）**（备注：D09、图片预览为部分通过）
- **已通过项回归抽检**：D03 / D04 / D05 / D06 / D07 / D08 / D13 **7/7 通过**
- **补测项**：Show full message **未验证**（实测会话无 >1500 字折叠用户消息样本）

| 编号 | 结论 | 关键实测数据 |
| --- | --- | --- |
| D09 | 部分通过（矩阵按严格三态记失败） | 常规会话 `鸿蒙 RN 迁移需求接手排查` 末条消息底边 y=2171px，在 `1/2` 浮标 `[448,2279][642,2404]` 上方 108px、零压字；`v` 按钮 `[688,2279][813,2404]` 为 `enabled=false`、中心深色像素 0px；输入栏下方 y=2612..2685 深色像素 0px。残余：长会话 `豆包每日自动签到` 上滑两屏后单次点 `v`（中心 630,2341）只下滚一段至“但它指出的文档失真是真的…”，未到达最底端，`v` 仍 `enabled=true`（140px 深色像素）并浮于正文上方。 |
| 图片预览 | 部分通过（矩阵按严格三态记未验证） | `豆包每日自动签到` 的远程图片 `[226,443][1209,1098]` 点击 (717,770)：`FilePreview: canPreview -> openPreview -> openPreviewPhone (mimetype image/png, extName .png) -> StartAbility com.huawei.hmos.hipreview/ApiAbility`，不再跳华为系统浏览器；首次拉起系统 PreviewKit 弹出一次性“文件预览服务”隐私同意框，按 Back 取消后直接回到 T3 Code 会话页（像素差 0.22%）。需首次点“同意”后补验预览器全屏图片渲染与第二张重开。 |
| D12 | 仍失败 | `03-model-sheet`：`sheet_top=544px`，`grabber y=[575..590]`，`Favorites` 顶边 y=782px；`sheet_top -> Favorites` 总 238px，`grabber` 底 590 到 `Favorites` 顶 782 之间 192px 纯白（y=604..784 深色像素 0px），与 0.2.32/0.2.33 完全一致；`--reset-cache` 未消除，`useBarInset` transform 无变化。 |
| D01（P0） | 仍失败 | `05a-folder` / `05b-after-folder-tap` / `01-folder-diag.log`：15:34:45.811 `OriginalV5NativeHeader press emit headerItemPress tag=1700 title=Open files reacts=true`；15:34:45.985-989 `AceNavigation sync with js stack preStackSize:0 newStackSize:1 name: inspector:files render current custom node: CompactStackDestination User defined Background color: #00000000 navdestinationId:8808 navigationId:8751`，完成 `onWillAppear -> onWillShow -> onShown -> onActive`；全量 hilog 750 行中 `[LegacyEnvelope][diag]` 出现 0 次（未走 `OriginalLegacyEnvelope` detached sheet）；伴随 234 条 `ArkUINode.h:758 Couldn't set a property on ArkTS node` 与 `AppFileService: [GetOpenPath:135] The security encryption level directory is missing`；无抽屉显示，点击底部模型按钮 (827,2533) 无响应（05a/05b 像素差 0.00%，`has_Favorites=False`），透明 `NavDestination` 吞触摸。 |

### 3.2 0.2.33 第二轮竖屏复测（关键前置结果）

- 第二轮重点 8 项：4 通过（D06 / D08 / D13 / R01）/ 2 部分（D09 / 图片预览）/ 2 失败（D01 / D12）。
- 已通过项回归抽检 D03 / D04 / D05 / D07 / D10 / D11 / D16 / D17 / D18 **9/9 通过**。
- 关键量化：D06 标题字形宽 577/625px（0.2.32 为 254px）；D08 delta +1.0px；D13 `CB` 40×42px；R01 搜索→结果→系统 Back→Cancel→首页行点击恢复。
- D01 在 0.2.33 已证明 `headerItemPress` 发射且 `inspector:files` 激活，但无抽屉呈现并拦截后续点击。
- D14 / D15 / D19：0.2.32 仍失败或部分通过；残余均位于 `apps/mobile` 共享代码，Harmony 侧未越权修改，0.2.33/0.2.34 未重新逐项复测。

### 3.3 宽折屏 0.2.33 复测

- 设备 `127.0.0.1:5557`，`0.2.33 / 1000135` debug，截图 2584×1828。
- 通过：双栏布局、4 个 Dock Tab 切换与蓝色选中态、Dock 容器 `#8CFFFFFF` 与按钮间距约 16–17px、Settings/Usage 可达。
- **4-Tab 非缺陷**（符合设计预期，不作为缺陷项）；**W04 文案截断本轮未复现**（Usage Wrapped/Limits 空态与 New Thread 无环境提示均完整，但未据此推断其他宽屏页面全部修复）。
- 未连接 environment：Provider 图标、Usage Limits 数据、Composer 输入与模型弹层为 BLOCKED（未验证）；未切换形态，折叠/展开状态未运行。

### 3.4 残余项与 P2

- **D01（P0）**：根因范围已缩小到 `inspector:files` 走透明 `CompactStackDestination` 而非 `OriginalLegacyEnvelope`；需查 `CompactStackDestination` 内容/自定义节点渲染、ArkUI 234 条属性告警原因及透明 `NavDestination` 吞触摸问题。
- **D12**：238px/192px 顶部留白在 `--reset-cache` 与 `useBarInset` transform 后仍无变化，待继续定位实际 inset/header 来源。
- **D09**：常规会话已通过；长会话单次点击 `v` 未到底部，需真机验证显式 `scrollToOffset` clamp 或长列表分段偏移行为。
- **图片预览**：PreviewKit 外跳已修复；首次系统隐私同意后的全屏渲染、关闭返回与第二张重开待补验。
- **D02**：搜索历史项未直测，整体保留未验证（系统 Back 与搜索结果点击、R01 已通过）。
- **D14 / D15 / D19**：共享代码 P2 残余（BETA/筛选胶囊/分割线、Settings 行高、Usage 卡片行距）。
- **Show full message**：缺 >1500 字折叠用户消息样本，未验证。
- **宽折屏**：未连接 environment 项与折叠/展开状态未验证；4-Tab 非缺陷、W04 未复现。

## 4. 证据文件指针

- 0.2.34 竖屏报告：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/verify/portrait-0.2.34.md`
- 0.2.34 截图/JSON/日志目录：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/verify/portrait-0.2.34/`（含 `01-folder-diag.log`、`02-thread-detail.*`、`03-model-sheet.*`、`05a-folder.*`、`05b-after-folder-tap.*`、`06b-scrolled-up.*`、`06c-after-v.*`、`07_pre_tap.*`）
- 0.2.33 竖屏报告：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/verify/portrait-0.2.33.md`（截图目录 `verify/portrait-0.2.33/`）
- 0.2.33 宽折屏报告：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/verify/widefold-0.2.33.md`（截图目录 `verify/widefold-0.2.33/`）
- 0.2.32 报告（历史对照）：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/verify/portrait-0.2.32.md`、`verify/widefold-0.2.32.md`
- 修复回执：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/fixes/doubao.md`、`fixes/gemini.md`、`fixes/luna.md`
- 基线差异清单：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/baseline/portrait-diff.md`
- 过程台账与工单：`/Users/qiuz/work/brain-evidence/t3code/2026-12-31-harmony-ios-parity/parity-ledger.md`、`preflight.md`、`work-orders.md`

## 5. 已知临时诊断日志 `[LegacyEnvelope][diag]`

- **位置**：`harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets` 的 `publishDetachedSheets`（约 L721 / L733 / L764）。
- **内容**：每次发布 detached sheet 时输出 hostTag 与 rows 数量，逐 row 输出 `tag/owner/activity/presentation/type/hasRealScene/contentExists/passesFilter`，再输出 `detachedSheetsNext` 数量与 tags。只读日志，不改变原过滤与呈现逻辑。
- **用途**：D01 排查 `inspector:files` 是否进入 `OriginalLegacyEnvelope` detached sheet 链路。
- **0.2.34 结果**：`verify/portrait-0.2.34/01-folder-diag.log` 中 `[LegacyEnvelope][diag]` 出现 **0 次**，证明 `inspector:files` 未走到该链路，而是进入透明 `CompactStackDestination`。
- **状态**：临时诊断日志，待 D01 根因修复后清理；保留期间会成为 hilog 噪声，不应作为产品功能日志依赖。
- **顶栏 press 日志已移除**：0.2.33 新增的 `[OriginalV5NativeHeader] press emit headerItemPress` 与 `press blocked` 日志已随基线后改动删除（见 §2.4）；§2.2 与 §3.1 的 D01 0.2.34 取证记录仍引用该日志，后续 D01 复测需改用 `[LegacyEnvelope][diag]` 等其他取证手段。
