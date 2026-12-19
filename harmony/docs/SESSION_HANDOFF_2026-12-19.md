# T3 Code HarmonyOS NEXT（原版 RN 迁移）交接文档 — 2026-12-19

> 本交接文档面向接手的 AI / 开发者，覆盖当前最新状态、代码分支与未合入改动、硬性规则、构建与真机验收路径，以及老板实测确认的最高优待修清单。

---

## 1. 目标与铁律（接手前必读）

1. **架构铁律**：
   - **严禁修改 `apps/mobile/` 与 `packages/`**。必须 100% 复用官方 iOS 2.5.0 原版 RN 业务源码，绝不 fork 或另写一套鸿蒙业务层。
   - 仅在 `harmony/` 下补齐鸿蒙 RNOH 0.88 + Hermes 宿主、Metro shim、TurboModule、Fabric 原生组件与 ArkUI 容器桥接。
   - **平台基线坚持走 `ios`，不要切去 `android`**（实测源码 `.ios.*` 仅 22 个文件，`.android.*` 高达 73 个文件且深度绑定 `@expo/ui/jetpack-compose` 与 Material You）。
   - 已彻底移除旧版纯 ArkTS 客户端和 ArkTS↔RN 切换开关，当前是**纯原版 RN 壳**（`com.qiuz.t3code.mobile`）。
2. **机器与编译铁律**：
   - **所有编译、构建、模拟器、真机 `hdc` 与 Git worktree 只能在开发机 `qiuz1` 上执行**，严禁在主力机 Mac（`qiuzmbpm116.local`）或 `qiuz2` 编译。
   - T3 Code 桌面端不在任何机器本地构建或跑测试（只走 GitHub Actions）。
   - 验完即清 `qiuz1` 上的构建产物、HAP、临时截屏与无用 worktree，只保留文档和文本记录。
   - 密钥、`.p12`、`.cer`、`.p7b`、`agconnect-services.json` 严禁入库。
3. **只读红线**：
   - 老板的真实 T3 Code 会话仅允许**只读**验证（进列表、进详情、滚动、看菜单）；禁止在老板真实会话里发送消息、停止任务或点破坏性操作。
4. **验收与发版**：
   - 测试包发布地址：`https://hap.qiuz.site/`（服务器 `txy:/root/www/hap/`，旧包 `0.2.8` 备份在 `txy:/root/www/hap/backup-0.2.8-before-0.2.14/`）。
   - 真机接在 `qiuz1` 上：Mate 60 Pro（`ALN-AL00`，序列号 `FMR0223C13000110`，HarmonyOS `7.0.0.111`）；`hdc` 路径：`/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc`。
   - 对比基准（都在 `qiuz1`）：竖屏单屏对 `iPhone 18 Pro Max` 模拟器，宽屏/折叠屏展开对 `iPhone Duo` 模拟器（鸿蒙宽屏模拟器 `t3code_widefold` / `127.0.0.1:5555`）。

---

## 2. 当前代码仓库与分支状态（`github.com/qiuziz/t3code`）

所有改动已提交并推送到远端 `origin`：

| 分支 | 最新提交 | 对应 qiuz1 worktree | 说明 |
|---|---|---|---|
| `origin/prep/v34-0.2.14` | `0978ce2284` (+ 本文档提交) | `/Volumes/ajk-disk/work/t3-worktrees/v34-026-prep` | **当前 `hap.qiuz.site` 在线版本 `0.2.14 (1000116)`** 的完整构建基线（真 Release + 预编译 Hermes `.hbc`，58.4 MB，HAP SHA-256 `a35b057d97ae9a7e9f1d9be91ac39cb30287cb060bb306bba81ab655ec42aa1b`）。 |
| `origin/feat/harmony-rn-ui-parity` | `8c41f26c0d` (`8c41f26c0d`) | `/Volumes/ajk-disk/work/t3-worktrees/rn-ui-parity` | 基于 `0978ce2284`，已删掉 `OriginalWorkspaceRoot.ets` 中「正在启动原版 T3…」过渡提示，保留纯底色直到 RN 首帧渲染（**尚未合入发包**）。 |
| `origin/feat/harmony-rn-native-bridge` | `d8dd57b84c` | `/Volumes/ajk-disk/work/t3-worktrees/rn-native-bridge` | 基于 `0978ce2284` 的 **WIP 检查点**（未验收、未合入），包含针对 Settings 行点击、模型切换弹层、LegendList 与壳层触控的在研改动：`OriginalLegacyEnvelope.ets`、`RendererRawShellTap.ets`、`RendererWorkspaceHost.ets`、`apply-harmony-metro.cjs`、`legendList.js`、`originalWorkspaceProjection.js`、新增 `rowPressable.js` 和 `threadSettingsSheetPresentation.js`，以及重编的 `workspace.runtime.bundle`。接手前请先 `git show d8dd57b84c` 复核后再继续。 |

> 历史参考文档同目录：`harmony/docs/RN_M2_NATIVE_CAPABILITY_MATRIX.md`、`harmony/docs/SESSION_HANDOFF_2026-12-04.md`。

---

## 3. `0.2.14 (1000116)` 已验证通过的能力（Mate 60 Pro 真机）

- **包体积与冷启**：旧 ArkTS 业务页与切换器已删净；Hermes `.hbc`（`31,600,148 B`）已预编译进包；`rnoh.profdata` 已清零；HAP 从 82 MB 降至 **58.4 MB**；冷启首页就绪降至 **3.80s**（对比 `0.2.12` 为 `5.31s`）。
- **首页与基础触控**：全局触控死锁已解除；头部无状态栏重叠；左上 T3 Logo 与 Usage 页图标恢复清晰渲染；底部 4 Tab（Threads / PRs / Usage / Settings）切换、右上搜索弹层、`All environments` / `All projects` 原生筛选菜单、Git 菜单（`Review changes` 正常两行横向排版）均可用。

---

## 4. 最高优待修清单（老板手机实测主线 P0 — 先修完这些再管宽屏！）

老板明确指示：**先把竖屏手机主线修通，不要先花时间磨宽屏/折叠屏样式细节。**

### P0-1：会话页加载不出、消息展示不出来（老板真机实测）
- **现象**：在手机上点进会话页后，消息内容加载/展示不出来。
- **排查方向**：
  - 检查真机会话详情路由容器（`OriginalCompactStackHost` / `OriginalLegacyEnvelope` / `RendererWorkspaceHost`）高度、可见性或 zIndex 是否遮挡消息列表；
  - 检查 `harmony/metro/shims/legendList.js`（`ThreadFeed` 依赖 LegendList）在真实会话数据下的首屏渲染、`initialScrollAtEnd` 与可见区计算；
  - 检查真机 WebSocket / 真实环境连接后会话详情数据的拉取与状态同步（对比 `5555` 模拟器与真机日志差异）。

### P0-2：会话点开后，底部输入框的模型切换点不了（老板真机实测）
- **现象**：进入会话详情后，点击底部输入框里的模型切换按钮无响应。
- **排查方向**：
  - 检查模型切换触发的原生 Menu / Picker / Sheet 桥接（参见 `feat/harmony-rn-native-bridge` WIP 中已开始写的 `threadSettingsSheetPresentation.js`）以及 `T3ComposerEditor` 周边区域的触控命中/事件拦截。

### P0-3：去掉启动第一页「正在启动原版 RN」过渡页（老板真机实测）
- **现状**：`origin/feat/harmony-rn-ui-parity` @ `8c41f26c0d` 已删除 `OriginalWorkspaceRoot.ets` 里的占位文案，需确认冷启全过程（含 Ability 启动页 / Window 背景色）不再出现任何「正在启动原版 RN / 正在启动原版 T3」字样，直接平滑进首屏。

### P0-4：冷启没有直接用上次缓存，先显示「加载环境」过一会儿才出列表（老板真机实测）
- **现象**：重启 App 进去后不先展示上次缓存的会话列表，顶部先卡「加载环境」等待网络刷新。
- **排查方向**：
  - 核查 RN 侧本地缓存/持久化读写链路（MMKV / AsyncStorage / Expo FileSystem / SecureStore 对应的鸿蒙桥接）；
  - 注意 `0.2.14` 功能质检日志里曾出现 `ComposerDraftPersistenceError: write failed for composer-drafts/drafts.json`，强烈提示文件/存储持久化层存在路径或写入失败问题，需一并排查并确保冷启先读缓存秒出列表、后台静默刷新环境。

### P0-5：Settings 列表行点击全部无响应（Mate 60 Pro 真机 QA 实测）
- **现象**：Settings 页可滚动、右上搜索可点，但点击 `General` / `Appearance` / `About` 均无跳转；`hilog` 显示触控已送达 RNOH（`[RNOH_SCROLL_TOUCH] decision=SEND_UP`），事件在 ScrollView 内的 `RowPressable` 被吞。
- **线索**：`feat/harmony-rn-native-bridge` WIP 已新增 `harmony/metro/shims/rowPressable.js`，可基于此继续在 Mate 60 Pro 真机验证。

---

## 5. 次优先级遗留问题（主线 5 项全通后再做）

1. **`Review changes` 页面被遮挡 + `T3ReviewDiffSurface` 未注册**：
   - 真机点 Git 菜单 `Review changes` 后，布局树已挂载 `NavDestination → Changes`（`opacity: 1.0`），但视觉上被会话详情页盖住；
   - `5555` 日志报 `Turbo Module T3ReviewDiffSurface not found`，导致停在 `Loading diff…`。
2. **`RNOH_JS` 稳态持续高负载**：
   - 真机 `hiview/XPower` 每 5 秒报 `HighLoadTask: com.qiuz.t3code.mobile, RNOH_JS`，需查清 JS 线程稳态空转源（定时轮询 / 动画循环 / 重复重渲染）。
3. **`Settings → About → Legal` WebView 不可见 & 系统 `Back` 键退栈失效**。
4. **宽屏/折叠屏（`t3code_widefold` / `5555`）对齐 `iPhone Duo`**：
   - 宽屏右栏触控穿透底层隐藏 Tab；
   - 路由切换 60% 宽塌陷振荡、浮窗最大化右半屏白屏、全屏切浮窗未即时自适应单栏；
   - 宽屏顶栏 T3 Logo（`OriginalSvgView`）及列表行 Provider SVG 空白；
   - `t3code_widefold` 走了 `"pad"` 分支而非 `"duo-unfolded"` 分支导致首页/侧栏样式偏差。

---

## 6. 建议接手的第一步（给下一个 AI）

1. 在 `qiuz1` 上基于 `origin/prep/v34-0.2.14` 建干净工作树，先 `git show 8c41f26c0d` 和 `git show d8dd57b84c` 检视已有改动，按需 cherry-pick。
2. **只盯第 4 节的 P0-1 ~ P0-5**，每修完一项直接在 `qiuz1` 编 Release HAP 并 `hdc install -r` 到 Mate 60 Pro（`FMR0223C13000110`）抓 `hilog` + `uitest dumpLayout` + 实机截屏验证，全部跑通后直接发 `0.2.15 (1000117)` 到 `https://hap.qiuz.site/`。
