# T3 Code Harmony 0.2.23 (versionCode 1000125) — parity changes

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，基线 0.2.22 `8b8a492db4`
- 触发：质检官 0.2.20 门禁 FAIL（`qa-0.2.20-2026-12-30/report.md`）
- `apps/mobile`、`packages` 零改动。

## 改动

| 项                                                           | 状态             | iOS 源 / 对照                                                                                                                                                                                                                                                                                                                                                                                                                                            | 鸿蒙改动                                                                                                                                                                                                                                                                                                                                                                              |
| ------------------------------------------------------------ | ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| P1 Source control「Clone into host folders」关闭态几乎不可见 | 代码已改，待真机 | `apps/mobile/src/features/settings/SettingsServerControlsRouteScreen.tsx:577-584` → `SettingsSwitchRow` → `ListToggleRow.tsx:51` → `ThemedSwitch.tsx`（`IosSwitch` 传 `ios_backgroundColorClassName="accent-switch-inactive-track"`、`trackColorOffClassName="accent-switch-inactive-track"`）；浅色主题 `--color-switch-inactive-track: #fafafa`（`apps/mobile/generated-uniwind-themes.css:45`）。iOS `SET-09.jpg` 关闭态轨道实测约 rgb(184,183,191)。 | `harmony/metro/rnoh-088/Switch.harmony.js`：仅在 `value !== true` 时，若关闭态 tint / ios_backgroundColor 是近白（min 通道 ≥235 且不透明），替换为 iOS 关闭轨道灰 `#B8B7BF`。开启态、深色主题（#111111）与其它彩色主题不变。RNOH `ToggleNode::setUnselectedColor` 在颜色为 0 时才 reset 为系统默认，传入 #fafafa 会被原样绘制（attribute 5003），所以关闭轨道≈250 对背景≈244。        |
| P2 Legal 右上图标                                            | 代码已改，待真机 | `apps/mobile/src/features/settings/components/SettingsLegalDocumentRouteScreen.tsx:41` `icon: "safari"`（SF Symbol safari = 指南针）。                                                                                                                                                                                                                                                                                                                   | 0.2.21 映射 `safari` → `sys.symbol.discover`，而 Harmony `discover` 字形是行星轨道（SDK HMSymbolVF U+F0018 实测），不是指南针。改为 `sys.symbol.compass_circle`（U+F02B9，圆圈内指南针）。真机首装后 Legal 仍是行星：Legal 弹层头部走 `harmony/entry/src/main/ets/originalWorkspaceHeader/OriginalV5NativeHeader.ets:72` 的独立映射（safari → discover），已同样改为 compass_circle。 |
| NATIVE-70 HUKS                                               | 代码已改，待真机 | 鸿蒙桥接内部实现，无 iOS 对应。                                                                                                                                                                                                                                                                                                                                                                                                                          | `OriginalExpoSecureStoreModule.ets` `ensureHuksKey`：`huks.isKeyItemExist` 在密钥不存在时以 12000011 拒绝（服务日志 `HksKeyExist result = -13`），旧代码把拒绝当成 HUKS 不可用，从不生成密钥，加密/迁移一直回落明文。现将 12000011 视为「不存在」并继续 `generateKeyItem`；其它错误仍按不可用处理。                                                                                   |

## P2 源码结论（不改）

- Rate T3 Code：`apps/mobile/src/features/settings/SettingsAboutRouteScreen.tsx:144-148`，无 Platform / feature flag 条件，iOS 同样渲染。由 `7052e3a423`（2026-12-23，#63111）加入。
- Sharing & access：`apps/mobile/src/features/settings/SettingsRouteScreen.tsx:137`（已配置云）与 `:156`（本地），无平台条件；`accessRow` `:172-179` 仅在没有环境时 disabled。由 `d45092b2d3`（2026-12-23，#62881）加入。
- Navigation tabs：`SettingsRouteScreen.tsx:275`，无平台条件。
- 质检对照的 iOS `SET-01.jpg` / `SET-26.jpg` 显示版本 `2.5.0 (1)`，布局早于上述提交；合并后的上游源码里 iOS 也会显示这三项，判定不是鸿蒙缺陷。
- PR 内联评论 HTML/markdown：0.2.21 已改，待本轮真机确认。

## 真机验收

见最终汇报与 `~/work/brain-evidence/t3code/0.2.23-20261230/`。

## 真机验收（0.2.23 / 1000125，Mate 60 Pro FMR0223C13000110）

证据目录：主力机 `~/work/brain-evidence/t3code/0.2.23-20261230/`

| 项                                        | 状态                                   | 证据                                                                                                                    |
| ----------------------------------------- | -------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| 5 步主线：打开会话                        | 真机通过                               | `01-open-thread.jpeg`                                                                                                   |
| 5 步主线：只读查看收发显示                | 真机通过                               | `01-open-thread.jpeg`、`122-gemini-acp.jpeg`                                                                            |
| 5 步主线：切模型                          | 真机通过                               | `02-model-sheet.jpeg`、`05-model-reopen.jpeg`（模型面板打开、可选；未发送任何消息）                                     |
| 5 步主线：进设置                          | 真机通过                               | `07-settings-root.jpeg`、`94-settings-root.jpeg`                                                                        |
| 5 步主线：返回列表                        | 真机通过                               | `06-back-list.jpeg`、`88-list.jpeg`                                                                                     |
| P1 Clone into host folders 及各开关关闭态 | 真机通过                               | `10-source-control.jpeg`、`11-source-control-clone.jpeg`、`t3-0223-97-scm.jpeg`、`t3-0223-98-scm-top.jpeg`              |
| Legal 右上指南针                          | 真机通过                               | `15-legal.jpeg`、`102-legal.jpeg`                                                                                       |
| About / 设置根页多出的项                  | 真机通过（iOS 同样显示，非缺陷）       | `101-about.jpeg`、`94-settings-root.jpeg`                                                                               |
| 多档弹层与第二档                          | 真机通过                               | `02-model-sheet.jpeg`、`03-model-sheet-detent2.jpeg`                                                                    |
| PR 内联评论 HTML/markdown                 | 真机通过（评论渲染为正文，无原始标签） | `24-pr-diff.jpeg`、`25-now.jpeg`                                                                                        |
| Markdown 表格                             | 真机通过                               | `49-md-table.jpeg`、`50-md-table-hscroll.jpeg`                                                                          |
| Markdown 图片                             | 真机通过                               | `56-video-thread.jpeg`、`t3-0223-84h.jpeg`、`t3-0223-85h.jpeg`                                                          |
| T3Highlights 代码块                       | 真机通过                               | `113-codeblock-http.jpeg`、`115-codeblock-up2.jpeg`                                                                     |
| HUKS 重启后配对保留                       | 真机通过                               | `14-relaunch-home.jpeg`、`t3-0223-103-relaunch.jpeg`                                                                    |
| 预览隧道                                  | 未验证                                 | 真实会话里的 localhost/127.0.0.1 只出现在正文或行内代码中，没有可点的本地预览链接；未新建会话                           |
| 粘贴                                      | 未验证                                 | 验证需要往真实会话输入框粘贴内容                                                                                        |
| enterBehavior                             | 未验证                                 | 验证需要在真实会话提交输入                                                                                              |
| safeArea                                  | 未验证                                 | 只看过列表/会话截图的顶部与底部，没有逐项量过刘海和导航条避让                                                           |
| 字体                                      | 未验证                                 | 截图文字正常，但 hilog 仍有 `fontSize empty`、`select_pattern not contains text_font_family_regular` 警告，未逐字体核对 |
| SF 图标（Legal 以外）                     | 未验证                                 | 本轮只核对了 Legal 指南针                                                                                               |

另：「Harmony 测试版 CC 编排」会话打开时报 JS `TypeError: undefined is not a function`（`33-thread-render-error.jpeg`），未定位，留待后续。

## NATIVE-70 同步读取（质检对照 92e481c3fc 提出的疑似 P1）— 确认是缺陷，0.2.24 修复

- iOS 语义：`expo-secure-store` iOS `SecureStoreModule.swift:19-25`，`getValueWithKeyAsync` 与 `getValueWithKeySync` 调用同一个 `get(with:options:)`，同步读直接从 Keychain 取明文。JS `getItem`（`src/SecureStore.ts:240`）走 `getValueWithKeySync`。
- 鸿蒙 0.2.23：`OriginalExpoSecureStoreModule.ets` `getValueWithKeySync` 在缓存未命中且值带 `__t3_huks_v1__:` 前缀时返回 null。进程冷启动后缓存为空，所以第一次同步读已加密的值必然得到 null。共享代码里的同步调用方：`apps/mobile/src/features/threads/useStartSideChat.ts:40`。配对目录走 `getItemAsync`（`mobile-secure-storage.ts:34`），不受影响。
- HUKS 的 `initSession`/`finishSession` 只有 Promise 版本（SDK `@ohos.security.huks.d.ts`），同步路径没法当场解密，所以改成启动时预热。
- 修复：解密缓存改为进程级共享；新增 `prewarmOriginalSecureStore`，在 `EntryAbility.loadSelectedRoot` 加载 RN 根页之前，遍历 `t3_original_secure_store` 与 `t3_ss_*` 偏好文件，把 HUKS 密文解密后放进缓存，遗留明文直接缓存并异步迁移加密。最多等 3 秒，避免 HUKS 卡住时阻塞启动。同步读仍然不会把密文交给 JS。

## 质检列出的其余项（本轮只核实，不改）

| 项                      | iOS 源码依据                                                                                                                                                                                                               | 鸿蒙现状                                                                                                                                                                  |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 边缘返回手势            | `apps/mobile/src/features/layout/nested-stacks.tsx:23` `gestureEnabled: true`；`apps/mobile/src/native/createV5StackNavigator.ios.tsx:188` 用 `gestureEnabled === false` 决定 `preventNativeDismiss`，iOS 默认允许侧滑返回 | `OriginalLegacyEnvelope.ets:611-612` 注释写明 No UIKit gesture emulation；系统返回键经 `onBackPressed`（`:474`）转给 RN BackHandler。没有跟手的交互式返回动画。真机未验证 |
| 顶栏玻璃 BlurStyle.Thin | `apps/mobile/src/native/native-glass.ts:6` `NATIVE_LIQUID_GLASS_SUPPORTED`，`nested-stacks.tsx:24` 支持液态玻璃时顶栏透明                                                                                                  | `OriginalV5NativeHeader.ets:816` 等多处、`OriginalPassthroughViews.ets:171` 仍用 `BlurStyle.Thin`，是模糊近似，不是液态玻璃。仍有差异                                     |
| 图片粘贴                | `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorView.swift:124-129` `onPasteImages`，`:235-239` 在 paste 时检查剪贴板图片                                                                                      | 鸿蒙 composer `OriginalPassthroughViews.ets:504-511` 的 `onPaste` 只传文本 `value: string`。图片粘贴未实现                                                                |
| T3SourceText            | `apps/mobile/modules/t3-source-text/ios/` 原生组件；`src/SourceText.tsx` 在 `Platform.OS !== "ios"` 时退回 RN `Text`；调用方 `apps/mobile/src/features/files/SourceFileSurface.tsx:41`                                     | RNOH `Platform.harmony.js:24` `OS: 'harmony'`，所以共享 JS 自己退回 RN `Text`；鸿蒙没有 T3SourceText 原生组件。属于非 iOS 平台的既有退化，差异在原生选择能力              |
| SF Symbol 回落到 circle | iOS 由系统直接渲染 SF Symbol 名称                                                                                                                                                                                          | `OriginalSymbolMap.ets:227` `default: sys.symbol.circle`，未知名显示圆圈。仍有差异                                                                                        |
| 语音 locale 回落 zh-CN  | `apps/mobile/modules/t3-voice-transcription/ios/AppleSpeechEngine.swift:46-51` 找不到等价 locale 时抛 `unsupportedLocale`                                                                                                  | `OriginalExpoGlassAndVoiceModule.ets:140-152` 请求的语言创建引擎失败时改用 zh-CN。与 iOS 的报错语义不同，仍有差异                                                         |
