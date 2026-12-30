# T3 Code Harmony 0.2.29 (1000131) 变更与真机验收记录

- 基线：`98ee4fbc5c`（0.2.28）
- 分支：`feat/harmony-upstream-sync-1229`
- 共享业务代码：`git diff 98ee4fbc5c -- apps/mobile/` 为空（零修改，严格单一共享 RN 代码库）
- 发布包：`/workspace/t3-release-out/t3code-harmony-0.2.29-release-signed.hap`
  - 大小：`74,299,990` bytes
  - SHA-256：`7b9a85f1190ec6b39592993878e081acf07dfd501b2e24bc86390ef214285f29`
  - `hap-sign-tool verify-app`：`verify: Verify success`
- 真机：Mate 60 Pro（`FMR0223C13000110`）
- 证据目录：`/workspace/t3-evidence/0.2.29-20261230/`

## 变更清单

1. **P1 扫码配对相机 + 权限 + Alert 桥（提交 `7e219defee`）**
   - 根因：`module.json5` 缺 `ohos.permission.CAMERA`；`OriginalExpoCameraModule.ets:69-76` 权限恒返 granted；`OriginalExpoCameraView` 仅画占位按钮且被 `FrostedCutout` 遮挡；`react-native/Libraries/Alert/Alert.js` 忽略 `harmony` 且 `OriginalAppNativeGraph.ets:69` 覆盖了 RNOH 内置 `AlertManager`。
   - iOS 依据：`ConnectionsNewRouteScreen.tsx:115,129-130,154-196,356-399`、`app.config.ts:419-421`。
   - 修复：补权限声明、接 `abilityAccessCtrl` 真实权限申请/查询、`XComponent + @kit.ScanKit customScan` 实时取景扫码、`harmony/metro/rnoh-088/Alert.harmony.js` 走 RNOH `AlertManager` 并移除错误覆盖。
2. **平台分支方案 B（`harmony/metro/harmony-platform-transformer.cjs` + `ios-parity-platform-files.cjs`）**
   - 见 `harmony/docs/platform-branch-audit-0.2.29.md`，白名单 40 个文件走 iOS 对齐分支（含 `SettingsNotificationsRouteScreen.tsx`、`notificationPermissions.ts`、`HomeScreen.tsx`、`PullRequestsScreen.tsx`、`IssuesScreen.tsx`、`ThreadSettingsSections.tsx`、`Toast.tsx` 等），保留 `OS: 'harmony'`。
3. **跟手边缘侧滑返回（`OriginalCompactStackHost.ets`）**
   - `CompactStackDestination` 新增 `edgeBackOffsetX` 与 `.translate({ x: this.edgeBackOffsetX })`，`PanGesture.onActionUpdate` 实时跟随，未达阈值 `animateTo` 回弹，达阈值弹出。
4. **SVG `<Pattern>` 渲染（`OriginalSvgView.ets`）**
   - 支持 `RNSVGPattern` 收集与 `OffscreenCanvas` 平铺 `createPattern`，支撑 `UsageLimitsPooled.tsx` 条纹配额条。

## 独立测试服务端（`qa-test`，运行于 `qiuz1`）

- 地址：`http://10.249.180.228:3779/`（与老板主机 `qiuz.mbp.m1.16` `10.249.126.127:3773` 完全隔离）
- 数据目录：`~/.t3-qa-test`（`userdata/settings.json` 已设 `{"environmentName":"qa-test"}`）
- 当前 PID：`91388`
- 配对信息：`/workspace/t3-evidence/0.2.29-20261230/qa-test-pair.txt`、`qa-test-pair.png`
- 启停与清理命令（在 `qiuz1` 执行）：
  - 启动：`nohup t3 serve --base-dir "$HOME/.t3-qa-test" --port 3779 --host 0.0.0.0 --lan --no-browser </dev/null >"$HOME/.t3-qa-test/server.log" 2>&1 &`
  - 生成配对码：`t3 pair --base-dir "$HOME/.t3-qa-test" --ttl 2h --label qa-test`
  - 停止：`kill $(lsof -ti :3779)`
  - 清理：`trash ~/.t3-qa-test`

## 逐项验收状态（仅三态：真机通过 / 真机失败 / 未验证）

| 项目                                                                                                  | 状态     | 证据                                                                                                                             |
| ----------------------------------------------------------------------------------------------------- | -------- | -------------------------------------------------------------------------------------------------------------------------------- |
| 5 步主线（冷启/打开会话/收发显示只读/模型选择器只读/进设置/返回列表）                                 | 真机通过 | `22-release-launch.jpeg`, `23-thread-open.jpeg`, `33-model-picker-pass.jpeg`, `27-settings-main.jpeg`, `24-back-to-list.jpeg`    |
| P1 扫码配对：权限弹窗、拒绝弹窗+跳系统设置、授权后实时相机取景                                        | 真机通过 | `03-qr-before-perm.jpeg`, `04-qr-perm-dialog.jpeg`, `08-qr-denied-alert.jpeg`, `09-open-settings.jpeg`, `10-qr-camera-live.jpeg` |
| P1 扫码配对：配对 `qa-test` 至 Connected 并删除，老板环境保持 Connected                               | 真机通过 | `14-qa-test-connected.jpeg`, `19-qa-test-rm-dialog.jpeg`, `20-qa-test-removed.jpeg`, `21-env-clean.jpeg`                         |
| P1 扫码配对：真机镜头实扫无效二维码弹窗                                                               | 未验证   | 远程真机平放桌面无法对准物理码；`Dialog.alert` 通道已由 `08-qr-denied-alert.jpeg` 与 `19-qa-test-rm-dialog.jpeg` 证明可用        |
| P1 平台分支白名单（`ThreadSettingsSections` Labs iOS 文案、Home/PRs/Settings 间距与布局、零 JS 报错） | 真机通过 | `29-settings-labs.jpeg`, `26-prs-tab.jpeg`, `28-settings-scrolled.jpeg`                                                          |
| P1 设置开关（开态蓝 / 关态灰）                                                                        | 真机通过 | `31-settings-general-pass.jpeg`, `29-settings-labs.jpeg`                                                                         |
| P2 跟手边缘侧滑返回（`Labs -> Settings`）                                                             | 真机通过 | `30-edge-back-pass.jpeg`                                                                                                         |
| P2 Usage Limits 页渲染与 SVG `<Pattern>` 桥接（无崩溃）                                               | 真机通过 | `25-usage-tab.jpeg`                                                                                                              |
| P1 Notifications 子页真机点击（`SettingsNotificationsRouteScreen`）                                   | 未验证   | 代码已纳入白名单并走 `OriginalExpoNotificationsModule`，本轮未单独点入通知子页截屏，留待质检官实测                               |
| P2 折叠屏展开态（`t3code_widefold` / `t3code_fold`）                                                  | 未验证   | 本轮仅在 Mate 60 Pro 竖屏真机验收                                                                                                |
