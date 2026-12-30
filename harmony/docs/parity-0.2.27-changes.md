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
