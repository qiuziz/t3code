# T3 Code Harmony 0.2.24 (versionCode 1000126)

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，构建提交 `e0f0ea7acc`
- 改动：NATIVE-70，RN 启动前预热 HUKS SecureStore 缓存。iOS 依据：expo-secure-store `ios/SecureStoreModule.swift:19-25`，同步与异步读取调用同一个 `get(with:options:)`。
- HAP：主力机 `~/work/brain-evidence/t3code/0.2.24-20261230/t3code-harmony-0.2.24-release-signed.hap`，74,217,699 字节，sha256 `181baac851733ee19c7ccf04050067e138f2bb75ff29d75f4abd225e701ec44e`。已签名，07:06（UTC+8）再次 `verify-app` 成功。未发布。
- 真机：Mate 60 Pro。证据相对路径以主力机 `~/work/brain-evidence/t3code/` 为根。`A/` = `0.2.24-20261230/`，`B/` = `0.2.23-20261230/`。

## 0.2.24 真机验收

| 项                                      | 状态     | 证据与说明                                                                                                                                                                                                                  |
| --------------------------------------- | -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 冷启动后配对保留、凭据可读（NATIVE-70） | 真机通过 | `A/t3-0223-v1-cold.jpeg`、`A/t3-0223-v5-env.jpeg`（Connected）、`A/t3-0223-secure.txt`：07:06 force-stop 后启动，`entries=4 encrypted=3 decrypted=3 failed=0`（41 ms）。此前两次启动同样全部解密，见 `A/c1-cold-start.jpeg` |
| 5 步 1：打开会话                        | 真机通过 | `A/t3-0223-v2-thread.jpeg`                                                                                                                                                                                                  |
| 5 步 2：只读查看消息显示                | 真机通过 | `A/t3-0223-v2-thread.jpeg`，可见会话内容；本轮未发送消息                                                                                                                                                                    |
| 5 步 3：切模型                          | 未验证   | `A/t3-0223-v3-model.jpeg` 显示模型选择面板可打开；为遵守真实会话只读红线，没有实际更换模型。0.2.23 曾选择过模型                                                                                                             |
| 5 步 4：进设置                          | 真机通过 | `A/t3-0223-v4-settings.jpeg`、`A/t3-0223-v11-about.jpeg`（About 显示 0.2.24 (1000126)）                                                                                                                                     |
| 5 步 5：返回列表                        | 真机通过 | `A/t3-0223-v13-backlist.jpeg`                                                                                                                                                                                               |

## 补充验证

| 项                             | 状态     | 证据与说明                                                                                                                                                                                                                                                                                                                                |
| ------------------------------ | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Clone into host folders 关闭态 | 真机通过 | `A/t3-0223-v7-scm.jpeg`、`A/t3-0223-v9-scm.jpeg`。关闭轨道取样 rgb(184,183,191)，与 iOS `acceptance-checklist/ios/SET-09.jpg` 一致，清晰可见                                                                                                                                                                                              |
| 其余开关关闭态                 | 真机通过 | `A/t3-0223-v10-scm.jpeg`、`A/t3-0223-v8-scm.jpeg`：Cursor Origin、GitLab、GitCafe、TanStack Source、Forgejo / Gitea、Bitbucket、Bitbucket Data Center、Azure DevOps 关闭态均为清楚的灰色。未切换任何开关                                                                                                                                  |
| Legal 右上指南针               | 真机通过 | `A/t3-0223-v12-legal.jpeg`，`apps/mobile/src/features/settings/components/SettingsLegalDocumentRouteScreen.tsx:41` `icon: "safari"`                                                                                                                                                                                                       |
| Markdown 表格列对齐            | 真机失败 | `A/0.2.23-p6-md-table.jpeg`（0.2.23 截图 p6）、`B/50-md-table-hscroll.jpeg`。各行单元格宽度只取决于本格内容，列分隔线上下错位。`harmony/entry/src/main/ets/originalRuntime/OriginalEnrichedMarkdown.ets:547-584` 每个 Text 仅限制 minWidth 88 / maxWidth 220，没有按列统一宽度。0.2.24 未改此代码，因此仍失败。是真实缺陷，不只是居中对齐 |
| 预览隧道                       | 未验证   | 此前查找时没有在真机上定位到可点击的 localhost 链接，本轮不再长时间翻会话                                                                                                                                                                                                                                                                 |
| safeArea（竖屏静止画面）       | 真机通过 | `A/t3-0223-v1-cold.jpeg`、`A/t3-0223-v2-thread.jpeg`、`A/t3-0223-v4-settings.jpeg`、`A/t3-0223-v5-env.jpeg`：顶部标题和按钮在状态栏下方，底部输入框和标签栏在手势指示条上方。键盘弹出、横屏、折叠屏未在本轮检查                                                                                                                           |
| 字体                           | 未验证   | `A/t3-0223-v2-thread.jpeg`、`B/115-codeblock-up2.jpeg` 正文和代码显示正常；本轮 hilog 有两次 `fontSize empty`，但日志不能证明每个内置字体（DM Sans、Meslo）实际生效                                                                                                                                                                       |
| 粘贴                           | 未验证   | 验证需要向真实会话输入框粘贴内容，触碰只读红线                                                                                                                                                                                                                                                                                            |
| enterBehavior                  | 未验证   | 需要在真实会话输入并操作回车                                                                                                                                                                                                                                                                                                              |

## P2 源码结论

- Legal：`apps/mobile/src/features/settings/components/SettingsLegalDocumentRouteScreen.tsx:41` 使用 `safari`。`OriginalSymbolMap.ets` 与 `OriginalV5NativeHeader.ets` 均映射到 `sys.symbol.compass_circle`。
- Rate T3 Code：`apps/mobile/src/features/settings/SettingsAboutRouteScreen.tsx:144-148`，无平台或 feature flag 条件。
- Sharing & access：`apps/mobile/src/features/settings/SettingsRouteScreen.tsx:137`、`:156`，无平台条件。
- Navigation tabs：`SettingsRouteScreen.tsx:275`，无平台条件。以上三项 iOS 合并后源码同样显示，不算鸿蒙缺陷。
- PR 内联评论：`B/24-pr-diff.jpeg`、`B/25-now.jpeg`，评论以格式化文本显示，未见原始 HTML/markdown。

其余质检项（边缘返回手势、顶栏玻璃、图片粘贴、T3SourceText、SF Symbol 回落、语音 locale）的 iOS 依据见 `parity-0.2.23-changes.md`。
