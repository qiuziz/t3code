# T3 Code Harmony 0.2.27 (versionCode 1000129)

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，基线 `0512f55046`（0.2.26）
- 本轮只在 box 上改代码和构建，没有安装、没有操作真机。所有项状态均为「未上机验证」。
- 未改 `apps/mobile`。

## 1. 表格单元格行内 Markdown

问题：0.2.26 真机上表格单元格把 `**Android**` 这类标记按字面显示。

iOS 依据：`apps/mobile/node_modules/react-native-enriched-markdown/ios/segments/TableContainerView.m:100-135` 的 `ENRMTableRenderCellNode` 用 `AttributedRenderer` 渲染单元格的子节点（`:112`），并套用链接和图片属性（`:114-115`），所以加粗、斜体、行内代码、链接按样式显示。列宽按这个富文本测量（`:214-240`）。

鸿蒙改动：`harmony/entry/src/main/ets/originalRuntime/OriginalEnrichedMarkdown.ets`

- 新增 `renderTableCell`，表头和数据单元格都用 `parseInlineRuns` 拆成 Span，样式与正文 `renderRuns` 一致：加粗、斜体、等宽行内代码带底色、链接用链接色加下划线，点击链接派发 `linkPress`。
- 列宽改为按各段去掉标记后的文字测量，加粗段按粗体测量。
- 保留 0.2.26 的按列统一宽度、默认左对齐和横向滚动。

状态：未上机验证。

## 2. NATIVE-04 剪贴板图片粘贴

iOS 依据：

- `apps/mobile/modules/t3-composer-editor/ios/T3ComposerEditorView.swift:285-296`：剪贴板里有图片时，把图片写成临时文件交给 JS，不当文字插入。
- 同文件 `:589-609`：写到 `temporaryDirectory/t3-composer-paste/<uuid>.png`，返回 `url.absoluteString`（`file://` 开头）。`:611-624` 清掉超过 1 小时的旧文件。
- 同文件 `:712-714`：事件 `onComposerPasteImages`，内容 `{ uris, resetGeneration }`。
- `apps/mobile/src/native/T3ComposerEditor.native.tsx:383` 读取 `event.nativeEvent.uris`。

鸿蒙改动：`harmony/entry/src/main/ets/originalRuntime/OriginalPassthroughViews.ets` 的 `OriginalComposerEditorView`

- `TextArea.onPaste` 里同步调用 `pasteboard.getSystemPasteboard().getDataSync()`。含 `pixelMap` 类型时同步 `preventDefault()`，不把图片当文字插入。
- 逐条读取 PixelMap 记录，用 `image.createImagePacker` 编码成 PNG，写到应用 `cacheDir/t3-composer-paste/<uuid>.png`，清掉超过 1 小时的旧文件。
- 派发 `composerPasteImages`，内容 `{ uris: ['file://...'] }`。没有带 `resetGeneration`：`T3ComposerEditor.native.tsx` 不检查这个字段，只有 iOS 专用实现检查。
- 剪贴板没有图片时，原来的文字粘贴 `composerPaste` 不变。
- 读剪贴板沿用已有的 `OriginalExpoClipboardModule` 做法，没有新增 `ohos.permission.READ_PASTEBOARD`。

状态：未上机验证。
