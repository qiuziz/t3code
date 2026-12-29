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
