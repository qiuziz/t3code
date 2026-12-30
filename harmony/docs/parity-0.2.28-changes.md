# 0.2.28 / 1000130 对照记录

构建、签名、verify-app 在 box。真机 Mate 60 Pro（FMR0223C13000110），密度 3.25。0.2.27 未交质检官。

签名包：`/workspace/t3-release-out/t3code-harmony-0.2.28-release-signed.hap`
大小：74300733 字节
sha256：`42fa35f328de2e3b26e49e5342511a45aebf77d9a7b3edaf060c188c7ba49a76`
verify-app：success
设备版本：0.2.28 / 1000130

## 边缘返回

根因有两层。0.2.27 的手势只挂在 `OriginalLegacyEnvelope.ets` 的 legacy 栈上，设置二级页走 `OriginalCompactStackHost.ets` 的 V5 compact stack，所以从 55、70 起滑没有反应。0.2.28 已把同样的右滑手势挂到 `CompactStackDestination`，并用 `forwardOriginalBack()` 走 V5 的 dismiss。

第二层：`PanGesture` 的 `onActionStart` 发生在识别距离 12vp 之后，`fingerList[0].globalX` 已经比按下点偏右约 12vp。日志里 uitest 起点 70px 记成 34.05，起点 170px 记成 64.40，差值约 12vp。`globalX` 和 `windowX` 的单位都是 vp。按下点在 55vp 内时，识别后的坐标可能超过 55，于是 170px（按下 52.3vp）被丢掉。修复是在同一节点的 `onTouch` Down 记录 `windowX`，用按下点判断 55vp。系统侧边栏占用的最边缘不抢。

iOS 依据：`nested-stacks.tsx:23` `gestureEnabled: true`；`createV5StackNavigator.ios.tsx:188` 只在 `gestureEnabled === false` 或 preventRemove 时关掉原生返回。

| 项                                        | 状态     | 证据                                        |
| ----------------------------------------- | -------- | ------------------------------------------- |
| Environments 从 x=55px 右滑返回           | 真机通过 | `52-env-edge-55.jpeg` 回到 Settings         |
| Environments 从 x=170px（52.3vp）右滑返回 | 真机通过 | `54-env-edge-170.jpeg` 回到 Settings        |
| Appearance 从 x=55px 右滑返回             | 真机通过 | `56-appearance-edge-55.jpeg` 回到 Settings  |
| Appearance 从 x=170px（52.3vp）右滑返回   | 真机通过 | `58-appearance-edge-170.jpeg` 回到 Settings |

## DPoP

`generateDpopKey`、`dpopKeyMatches`、`signDpop` 已注册到 `OriginalT3BridgeModules088.cpp` 的 T3NativeControls。签名包 `librnoh_app.so` 含这三个名字。

JS 调用：`apps/mobile/src/features/cloud/dpop.ts:84-87`，参数是 Uint8Array。启动时 `startup.ts:29` 调 `prewarmDpopProofKeyPair()`，只有本地已有 `t3code.cloud.dpop-proof-key` 才会调 `dpopKeyMatches`。`generateDpopKey` 在没有已存密钥、首次需要证明密钥时调用。`signDpop` 由 `loadOrCreateProofKey` 给 managed relay 的 DPoP proof 使用。局域网 Connected 本身不签名。

| 项                         | 状态     | 证据                                                                                   |
| -------------------------- | -------- | -------------------------------------------------------------------------------------- |
| 冷启动后配对仍为 Connected | 真机通过 | `69-cold.jpeg`、`71-env.jpeg`，qiuz.mbp.m1.16 Connected                                |
| 真机实际签名               | 未验证   | 冷启动日志没有 `T3Dpop`。当前是局域网连接，没有走到 relay 签名，也没有为了触发去发消息 |

## 5 步主线

| 项                             | 状态     | 证据                          |
| ------------------------------ | -------- | ----------------------------- |
| 打开会话                       | 真机通过 | `46-thread.jpeg`              |
| 收发显示（只读）               | 真机通过 | `46-thread.jpeg` 消息正文可见 |
| 切模型（只打开面板，未改模型） | 真机通过 | `47-model.jpeg`               |
| 进设置                         | 真机通过 | `50-settings.jpeg`            |
| 返回列表                       | 真机通过 | `49-list.jpeg`                |

## 同版追加

### 下拉刷新

legendList shim 通过 `...rest` 把 `refreshControl` 传给 FlatList。真正丢掉刷新的是 RN `ScrollView`：刷新控件只在 `Platform.OS === 'ios'` 时作为子节点插入，或在 `android` 时包一层 `AndroidSwipeRefreshLayout`。鸿蒙 `Platform.OS` 是 `harmony`，两条都不走。

`RefreshControl` 在非 iOS 上渲染 `AndroidSwipeRefreshLayout`。ScrollView 在以 iOS 为导出平台的包里把 refreshControl 当作子节点，子节点类型对不上。因此让鸿蒙的 `RefreshControl` 走 iOS 的 `PullToRefreshView`。

`stripExt` 没有改。它从 0.2.6 起就是 `/\.(harmony|ios|android|native|web)?\.(js|jsx|ts|tsx|mjs|cjs)$/`，要求扩展名前还有一段平台后缀，所以 `Switch.js` 匹配不上。0.2.20 的 Switch 根因写在 `parity-0.2.20-changes.md`：`stripExt` 要求扩展名前还有一段平台后缀，所以 plain `Switch.js` 匹配不上 override。修复提交是 `183c09512d`，在 `apply-harmony-metro.cjs` 里单独拦截 `Libraries/Components/Switch/Switch.js`。`774b78be44` 只改了 `Switch.harmony.js` 和 bundle，没有改 `stripExt`。`git log -L` 显示 `stripExt` 从 `4d06925e55`（0.2.6）到现在没有变过。本次同样按文件名拦截 `ScrollView.js` 和 `RefreshControl.js`，Switch 拦截仍在。

中间有一次误改 `stripExt`，随后已恢复原文。那次打出的包首屏报 `undefined is not a function`，界面停在「原版 RN 未能启动」。恢复后重打包安装，冷启动日志 `cold69.log` 没有 `undefined is not a function`。11:26 再拉 hilog，仍没有 `undefined is not a function`，也没有 RNOH_JS 的 E 级错误。仍有启动时 RNOH_ARK 警告 `Cannot read property getWindowName of undefined`，日志自己写明 usually not a problem，界面正常。bundle 里仍有 `T3HarmonySwitch51x31`。

| 项                                 | 状态     | 证据                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| ---------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Pull requests 列表下拉刷新         | 真机通过 | 下拉前 `67-pr-pull.jpeg` 行时间是 32m；下拉后 `68-pr-after.jpeg` 列表换成更新的 PR，时间是 now                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 首页下拉刷新                       | 未验证   | `HomeScreen.tsx` 的首页列表没有传 `refreshControl`。`35-home-pull.jpeg` 下拉后没有刷新指示                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| 设置开关开/关                      | 真机通过 | 未拨动开关。开：GitHub、Remove agent credits when merging、Automatically pull（`76-scm-top.jpeg`、`75-scm.jpeg`），General 的 Working section、Use last project（`78-general.jpeg`），Chat 的 Resize image attachments（`80-chat.jpeg`），Environments 连接开关（`72-now.jpeg`）。关：Cursor Origin、GitLab、GitCafe、TanStack Source、Forgejo / Gitea、Bitbucket、Bitbucket Data Center、Azure DevOps（`76-scm-top.jpeg`），Clone into host folders（`75-scm.jpeg`），Chat 的 Open threads at your last message、Streaming haptics（`80-chat.jpeg`）。开启为蓝，关闭为灰 |
| Clone into host folders 关闭态灰色 | 真机通过 | `75-scm.jpeg` 关闭轨道右侧取样 rgb(184,183,191)，与 iOS SET-09 一致                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |

### 表格双反引号

`OriginalEnrichedMarkdown.ets` 原先每遇到一个反引号就翻转 code 状态，`a|b` 会翻转两次，竖线把单元格切开。改为按 GFM：连续 N 个反引号开启，下一段恰好 N 个才关闭。本地按同一逻辑核对：双反引号和单反引号包住的竖线都保持在一个单元格内。

| 项                         | 状态   | 证据                             |
| -------------------------- | ------ | -------------------------------- |
| 表格单元格双反引号内的竖线 | 未验证 | 真机上没有打开含这种单元格的会话 |

### 粘贴图片写临时文件失败

iOS `T3ComposerEditorView.swift:563` 在复制失败时仍返回目标 URL，让 JS 按文件名报告缺失。鸿蒙原先写失败返回 null，外层空 catch 吞掉异常，也不发 `composerPasteImages`。现在写失败仍返回目标 `file://` URI，并在失败时仍派发该事件，同时打 `T3Paste` 日志。非 iOS 的 `T3ComposerEditor.native.tsx` 不接 `onComposerPasteImagesPending`，所以没有改走 pending 事件。

| 项                     | 状态   | 证据                                           |
| ---------------------- | ------ | ---------------------------------------------- |
| 粘贴图片失败时仍发事件 | 未验证 | 没有在真机剪贴板放入图片，也没有制造写文件失败 |

### 飞行模式

`isAirplaneModeEnabledAsync` 改为 `settings.getValueSync` 读取 `settings.general.AIRPLANE_MODE_STATUS`，`1` 为开启。读失败才回落 false，并打日志。

| 项                     | 状态   | 证据                                     |
| ---------------------- | ------ | ---------------------------------------- |
| 飞行模式查询读真实状态 | 未验证 | 没有切换飞行模式，也没有从 JS 读到返回值 |

## 只写结论，不改

Toast：`apps/mobile/src/components/ui/Toast.tsx` 用 `Platform.OS === "ios"` 区分外观。iOS 是圆角 28、compact 操作按钮、透明玻璃底和阴影。鸿蒙 `Platform.harmony.js` 的 `OS` 是 `harmony`，所以走非 iOS 分支（`MOBILE_SHAPE.toast`、default 按钮、`p-3`）。要对齐 iOS，鸿蒙应走 iOS 分支。本次不改。

宽屏分栏：iOS `createWorkspaceStackNavigator.ios.tsx:409-413` 在 `layout.variant === "medium"` 时，`minimumPrimaryColumnWidth`、`maximumPrimaryColumnWidth`、`preferredPrimaryColumnWidthOrFraction` 都等于 `nativeSidebarColumnWidth(layout)`，三个宽度相同是 medium 的固定侧栏，不是故障。expanded 时最小 280，最大为 `max(380, primaryColumnWidth)`，偏好为 `primaryColumnWidth`，三者可以不同。鸿蒙 `OriginalSplitPolicy.ts` 按这三个值夹取主栏宽度。若宽屏 expanded 上三个值仍相同，才是走了 medium 的取值。本次没有在宽屏上量这三个值，不改。

| 项                     | 状态   |
| ---------------------- | ------ |
| Toast 外观是否对齐 iOS | 未验证 |
| 宽屏分栏三个宽度       | 未验证 |
