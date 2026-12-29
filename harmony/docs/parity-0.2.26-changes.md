# T3 Code Harmony 0.2.26 (versionCode 1000128)

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，基线 `2d734d27f4`
- 状态：**未上机验证**。真机正在由质检官使用，本版未安装、未操作真机。

## Markdown 表格列对齐

问题：此前 `harmony/entry/src/main/ets/originalRuntime/OriginalEnrichedMarkdown.ets` 的每个单元格按自身内容在 88–220vp 之间定宽，同一列上下行宽度不同；表格内的各行和单元格文字默认居中。证据：主力机 `~/work/brain-evidence/t3code/0.2.24-20261230/0.2.23-p6-md-table.jpeg`。

iOS 依据（react-native-enriched-markdown 1.2.0-t3.21，`apps/mobile/node_modules/react-native-enriched-markdown/`）：

- `ios/segments/TableContainerView.m:214-240`：遍历表头和所有数据行，每列取该列最宽单元格。单元格宽度为文字宽度向上取整后加上左右内边距，最小 60，最大为 300 加左右内边距。
- `ios/segments/TableContainerView.m:242-255` 以及 `ios/segments/ENRMTableIOSGridView.m:271-304`：同一行取最高单元格的高度，各行共用同一组列宽，按列依次累加横坐标。
- `ios/segments/TableContainerView.m:60-67`、`:120-132`、`:191`：单元格默认左对齐，Markdown 明确指定居中或右对齐时按指定方式显示。
- `ios/segments/TableContainerView.m:946-958`、`:977-983`：默认整个表格从左侧开始，超宽时横向滚动。
- `apps/mobile/src/native/EnrichedMarkdownText.tsx:156-164`：左右内边距各 10。

鸿蒙改动：只改 `OriginalEnrichedMarkdown.ets` 桥接组件。渲染前用 ArkUI 文本测量计算并缓存每列宽度，表头和数据行共用；禁止单元格在行内被压缩。各行和整个表格默认左对齐，单元格文字默认左对齐，保留 Markdown 分隔行指定的居中、右对齐。超宽表格仍可横向滚动。未改 `apps/mobile`。同一行各单元格是否完全等高，留待真机检查。

## 构建

- 按本轮指定，在 Linux box 上构建 Release + Hermes 包、签名，`verify-app` 成功。
- HAP：`/workspace/t3-release-out/t3code-harmony-0.2.26-release-signed.hap`
- 大小：74,281,953 字节
- sha256：`84c8a90d13e13c07fcf7811a8eddd140f5084b5734a12820a66d35bf874d7dfa`

| 项                                      | 状态       |
| --------------------------------------- | ---------- |
| p6 所在表格及普通 Markdown 表格的列对齐 | 未上机验证 |
| Markdown 明确指定居中、右对齐的列       | 未上机验证 |
| 超宽表格横向滚动、横屏及折叠屏          | 未上机验证 |
| 5 步主线检查                            | 未上机验证 |

未发布到 `hap.qiuz.site`。
