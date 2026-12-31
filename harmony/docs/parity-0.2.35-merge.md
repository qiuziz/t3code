# T3 Code Harmony 0.2.35 本地合并记录

- 本地合并，**未推送**。
- 我方提交：`40447c079bd97aeea119b0a80cba389b9e3599e5`（0.2.34 / 1000136）
- 对方提交：`e369a18056fad9dc01924d40b35baf6ea70a6a16`（`origin/feat/harmony-upstream-sync-1229`，0.2.34 inspector diagnostics、scroll end、remote preview）
- 共同祖先：`5facc188ad8755461331340b5f9811cbf9e96581`
- 方式：在 `40447c079b` 上 `git merge --no-ff e369a18056`。不改写 `e369a18056` 及以前的历史。
- 合并后版本：`0.2.35` / `versionCode: 1000137`

## 冲突与重叠取舍

### 1. `harmony/entry/src/main/ets/originalRuntime/OriginalT3NativeControlsModule.ets`（内容冲突）

两边都修了「远程 http(s) 图片/文件跳外部华为浏览器」：先下载到应用缓存，再走 `filePreview.openPreview` 应用内预览。

- 我方（`40447c079b`）：`downloadRemoteToCache()` + `tempFilePath`。下载失败时仍可能落到后面的 `startAbility(viewData)`。上一轮没有在真机上点开远程图片验证。
- 对方（`e369a18056`）：`downloadRemotePreview()` + `tempPath`，独立缓存目录 `t3-preview-remote`、下载序号、100MB 上限、60s 读超时；下载失败直接结束会话；PreviewKit 拒绝远程文件时明确拒绝外部查看器，不再 `startAbility`；`completeSession` / `failSession` / `dismissFile` 都会清理临时文件。

**取舍：整文件保留 `e369a18056`。** 两边做的是同一件事，我方这份没有真机证据，对方覆盖更完整，并且堵住了下载失败后仍跳外部浏览器的路径。合并结果里删掉我方的 `DownloadedPreviewFile`、`downloadRemoteToCache`、`inferExtFromContentType`、`tempFilePath`，避免重复下载和未定义字段。

### 2. `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets`（自动合并，无冲突标记）

- 我方：`!supportedLegacyHeader(props)` 时设置 `measuredHeaderHeight = 0` 并调用 `reportHeaderHeight()`，发出 `headerHeightChange(0)`，修 D12 模型弹层顶部空白。iOS 出处：`apps/mobile/src/features/threads/ThreadSettingsSheet.tsx:1244-1255`、`apps/mobile/src/components/ui/AppBar.tsx:131-134, 202`。
- 对方：`publishDetachedSheets` 增加 `[LegacyEnvelope][diag]` 诊断日志，不改变展示逻辑。

**取舍：两边都留。** 改动不在同一段，诊断日志不和 D12 冲突。

### 3. `harmony/metro/shims/legendList.js`（自动合并）

- 我方 `40447c079b` 没有改这个文件。
- 对方新增 scroll end：`scrollToEndWithOffset`，并用 `layoutContentLengthRef` 修正内容高度，避免滚不到底。

**取舍：保留 `e369a18056`。** 与我方修复无重叠。

### 4. `harmony/AppScope/app.json5`（无冲突）

两边都把版本从 0.2.33 / 1000135 改成 0.2.34 / 1000136，内容相同，自动合并。随后统一改为 **0.2.35 / 1000137**。

## 我方独有、原样保留

- `OriginalCompactStackHost.ets`：R01，按 UIKit 顺序发 `willDisappear` → `didDisappear` → `dismiss(true)`，并挡住已 dismiss 路由的迟到回调。
- `harmony/metro/shims/formSheet.js` + `apply-harmony-metro.cjs`：D01 Folder 的 `SheetBase` shim。
- `OriginalPassthroughViews.ets`：D14 筛选胶囊圆角。
- `harmony/metro/shims/providerIcon.js`：D13 部分修复。

## 共享代码

`apps/mobile/` 与 `packages/` 相对基线的 diff 必须为空。
