# T3 Code Harmony 0.2.27 (versionCode 1000129)

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，基线 `0512f55046`（0.2.26）
- 代码和构建都在 box 上完成。之后已在 Mate 60 Pro 上真机验证，详见文末「真机验证」。
- 未改 `apps/mobile`。

## 1. 表格单元格行内 Markdown

问题：0.2.26 真机上表格单元格把 `**Android**` 这类标记按字面显示。

iOS 依据：`apps/mobile/node_modules/react-native-enriched-markdown/ios/segments/TableContainerView.m:100-135` 的 `ENRMTableRenderCellNode` 用 `AttributedRenderer` 渲染单元格的子节点（`:112`），并套用链接和图片属性（`:114-115`），所以加粗、斜体、行内代码、链接按样式显示。列宽按这个富文本测量（`:214-240`）。

鸿蒙改动：`harmony/entry/src/main/ets/originalRuntime/OriginalEnrichedMarkdown.ets`

- 新增 `renderTableCell`，表头和数据单元格都用 `parseInlineRuns` 拆成 Span，样式与正文 `renderRuns` 一致：加粗、斜体、等宽行内代码带底色、链接用链接色加下划线，点击链接派发 `linkPress`。
- 列宽改为按各段去掉标记后的文字测量，加粗段按粗体测量。
- 保留 0.2.26 的按列统一宽度、默认左对齐和横向滚动。

状态：真机通过（加粗、行内代码）；斜体、链接及其点击：未验证。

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

状态：未验证。

## 3. NATIVE-31 DPoP 签名

iOS 依据：`apps/mobile/modules/t3-native-controls/ios/T3DpopKeys.swift`

- `:7-10` `generate` 返回 32 字节私钥标量加 65 字节非压缩公钥点（`0x04|x|y`）。
- `:12-14` `matches` 比较私钥对应的公钥点。
- `:16-19` `sign` 返回 ES256 的 raw `r‖s`，64 字节。
- 暴露位置：`T3NativeControlsModule.swift:69-77`。JS 侧 `apps/mobile/src/features/cloud/dpop.ts:84-87` 使用 `Uint8Array`。

鸿蒙改动：

- 新增 `harmony/entry/src/main/ets/originalRuntime/OriginalDpopSignatureCodec.ts`：DER `SEQUENCE { INTEGER r, INTEGER s }` 与 64 字节 raw `r‖s` 互转，处理 DER 的符号位 `0x00` 和不足 32 字节的整数。`SignatureUtils` 要 API 20，工程 `compatibleSdkVersion` 是 5.0.1(13)，所以自己实现。
- `OriginalT3NativeControlsModule.ets` 新增 `generateDpopKey`、`dpopKeyMatches`、`signDpop`。签名结果从 DER 转成 raw。`dpopKeyMatches` 无法直接由私钥推出公钥，改为用私钥签一段固定内容，再用传入的公钥验签，与 Android `T3DpopKeys.kt` 相同。
- 单测 `harmony/scripts/dpop-signature-codec.test.mjs`：固定向量 1 为 r 带 `0x00` 符号位、s 只有 1 字节；固定向量 2 为两个整数都不足 32 字节；另用 Node 生成的 P-256 密钥签 200 次，检查 DER→raw→DER 往返一致并能验签；畸形输入应抛错。box 上运行结果：`dpop-signature-codec: all vectors passed`。

状态：真机通过（冷启动后配对保持 Connected，日志无签名错误）；实际 DPoP 签名：未验证。桥接层把 `Uint8Array` 以什么形态传给 ArkTS 也未上机确认，代码同时接受 `Uint8Array`、`ArrayBuffer`、数组和带 `length` 的对象。

## 4. 质检官 P2 疑似项

### SF Symbol 未知名称回落

- iOS 依据：`apps/mobile/node_modules/expo-symbols/ios/SymbolView.swift:51-53`，`UIImage(systemName:)` 返回 nil 时直接 return，不设置图片，界面上什么都不画，也不会画圆圈。
- 鸿蒙原状：`OriginalSymbolMap.ets` 的 `default` 返回 `sys.symbol.circle`。
- 改动：`default` 改为返回 `undefined`。`OriginalPassthroughViews.ets` 的 `OriginalSymbolView` 和 `OriginalV5NativeHeader.ets` 的菜单图标在结果为 `undefined` 时不渲染 `SymbolGlyph`。顶栏按钮经 `headerButtonSymbol` 得到 `undefined` 时，沿用原来的纯文字按钮。
- 状态：未验证。

### 语音 locale 失败回落 zh-CN

- iOS 依据：`apps/mobile/modules/t3-voice-transcription/ios/AppleSpeechEngine.swift:46-51`，找不到等价 locale 时抛 `unsupportedLocale`，不换成别的语言。`T3VoiceTranscriptionModule.swift:14-20` 把这个错误转成 `null`，JS `voiceTranscription.ios.ts:127-133` 据此报 unsupported-locale。
- 改动：`OriginalExpoGlassAndVoiceModule.ets` 的 `createSpeechEngineForLocale` 去掉失败后改用 zh-CN 的分支，直接抛出原错误。`prepareAppleSpeech` 捕获后返回 `null`，与 iOS 一致。
- 状态：未验证。

### 顶栏玻璃 BlurStyle.Thin

- iOS 依据：`apps/mobile/node_modules/expo-glass-effect/ios/GlassStyle.swift:11-16` 和 `GlassView.swift:179-180` 使用 `UIGlassEffect` 的 `.regular` / `.clear`，这是 iOS 26 的液态玻璃材质，不是 `UIBlurEffect`。
- 鸿蒙：SDK 的 `BlurStyle` 只有 Thin、Regular、Thick 等模糊材质（`common.d.ts` 中 BlurStyle 说明），没有液态玻璃对应物。`BlurStyle.Thin` 是模糊近似。换成别的 BlurStyle 也不会变成液态玻璃，所以不改。
- 状态：未验证（未改，依据如上）。

### legacy 栈边缘返回手势

- iOS 依据：`apps/mobile/src/features/layout/nested-stacks.tsx:23` `gestureEnabled: true`；`apps/mobile/src/native/createV5StackNavigator.ios.tsx:188` 只在 `gestureEnabled === false` 或 `preventRemove` 时禁止原生返回。
- 改动：`OriginalLegacyEnvelope.ets` 的 push 页面加 `parallelGesture` 横向右滑。起点在屏幕左侧 30vp 内、右滑超过 60vp、当前页是栈顶且栈深大于 1、`gestureEnabled` 不为 false、`preventNativeDismiss` 不为 true 时，发出与系统返回键相同的 `hardwareBackPress`，由 React 导航决定是否返回，不直接改 ArkUI 路径。
- 差异：iOS 是跟手的交互式返回动画，这里只在松手后触发返回，没有跟手动画。
- 状态：真机失败。

## 1 补充：表格单元格行内代码

质检官补充：0.2.26 表格单元格里的反引号行内代码也按字面显示。

- `f782f84aaf` 已让单元格走 `parseInlineRuns`，单反引号行内代码按 `renderRuns` 的样式显示（等宽、底色），与加粗同一处修改。iOS 依据同上：`TableContainerView.m:100-135`。
- 本次补两处会让反引号残留的情况：
  - 拆分表格行时原来直接按 `|` 切，代码里的 `|` 或 GFM 的 `\|` 会把单元格切断，反引号落单。现在代码段内的 `|` 和 `\|` 不作为分隔，`\|` 还原成 `|`。
  - `parseInlineRuns` 原来只认单反引号，`code` 会剩下外侧反引号。现在按相同长度的反引号串配对，并去掉代码两端各一个空格。这个解析也用于正文段落。
- 状态：真机通过（普通单反引号行内代码）；双反引号及代码内竖线：未验证。

## 构建

- 按本轮指定，在 Linux box 上用 `build-harmony-bundle.mjs` 生成 Release + Hermes 字节码（文件头 `c6 1f bc 03`），hvigor `assembleHap -p buildMode=release` 成功，签名后 `verify-app` 成功。
- HAP 内 `module.json`：bundleName `com.qiuz.t3code.mobile`，versionName `0.2.27`，versionCode `1000129`，buildMode `release`。包内 bundle 与构建产物 sha256 一致。
- HAP：`/workspace/t3-release-out/t3code-harmony-0.2.27-release-signed.hap`
- 大小：74,298,394 字节
- sha256：`9a759cb0999ebc3beb94609370782b33c2a1dd42a1ed46211ee3560a4cae8d3c`
- 未发布，未触碰 txy 和 hap.qiuz.site。

## 真机验证

- 时间：2026-12-30 09:49–10:09（UTC+8）。设备：Mate 60 Pro，经 qiuz1 连接。
- 安装包：`56cd05a67d` 对应的 0.2.27/1000129，sha256 与上文一致。从 0.2.26 覆盖安装，保留数据；`bm dump` 确认 versionName 0.2.27、versionCode 1000129。
- 装包前检查：没有正在进行的 uitest/aa 会话。只有 hdc 常驻服务，以及一个 01:52 开始、一直挂起的只读 hdc 命令（读取 `/proc` 线程信息）；手机上没有对应进程，未处理该挂起进程。
- 真实会话全程只读，没有发送消息，没有更换模型。未触碰 txy 和 hap.qiuz.site。
- 证据目录：box 上 `/workspace/t3-evidence/0.2.27-20261230/`。下表只列文件名。

### 5 步主线检查

| 步骤                          | 状态     | 证据               |
| ----------------------------- | -------- | ------------------ |
| 1. 打开会话                   | 真机通过 | `02-thread.jpeg`   |
| 2. 消息显示（只读）           | 真机通过 | `02-thread.jpeg`   |
| 3. 打开模型面板（未更换模型） | 真机通过 | `03-model.jpeg`    |
| 4. 进入设置                   | 真机通过 | `04-settings.jpeg` |
| 5. 返回列表                   | 真机通过 | `09-list.jpeg`     |

5 步主线检查全部通过，自测通过。

### 逐项验证

| 项目                   | 状态     | 结果与证据                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ---------------------- | -------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 表格单元格加粗         | 真机通过 | `11-table-bold.jpeg`。USER-29884「一、58 三端分别卡在哪里」，Android、iOS、鸿蒙 均显示为粗体，没有星号。对比 0.2.26 的 `/workspace/t3-evidence/0.2.26-20261230/17-table.jpeg`。                                                                                                                                                                                                                                                                                                                      |
| 表格单元格行内代码     | 真机通过 | `12-table-code.jpeg`。同一会话较早的一张表，`collection/list`、`focus/list`、`type=5`、`user_id`、`hasMore` 等显示为等宽字体和底色，没有反引号。原来加粗的那张表本身不含行内代码。                                                                                                                                                                                                                                                                                                                   |
| 剪贴板图片粘贴         | 未验证   | 已打开空白的 New thread 草稿页（`14-new-draft.jpeg`），这是不会发送的安全位置。但手机剪贴板为空，hdc 和 uitest 没有写入图片剪贴板的命令，无法准备图片后粘贴（`clipboard-state.txt`）。没有向任何输入框粘贴内容，随后退出空白草稿。                                                                                                                                                                                                                                                                   |
| DPoP：冷启动配对与日志 | 真机通过 | `01-cold.jpeg`、`05-environments.jpeg`、`06e-edge-back-70.jpeg`、`dpop-cold-start-log.txt`。冷启动后 qiuz.mbp.m1.16 仍为 Connected；应用进程 2647 行冷启动日志及结束前再次读取的日志中，都没有 DPoP 签名错误。                                                                                                                                                                                                                                                                                       |
| DPoP：实际签名         | 未验证   | 日志中也没有任何 DPoP 调用记录，当前是局域网直连，不能证明新增的签名方法被执行。检查源码发现：`harmony/entry/src/main/cpp/originalRuntime/OriginalT3BridgeModules088.cpp:96-117` 的 `T3NativeControls` 方法表没有注册 `generateDpopKey`、`dpopKeyMatches`、`signDpop`；签名 HAP 的 `libs/arm64-v8a/librnoh_app.so` 中也没有这三个方法名，而 ArkTS 的 `ets/modules.abc` 中有。JS `apps/mobile/src/features/cloud/dpop.ts:92` 从 `T3NativeControls` 调用这些方法，因此很可能调不到，需要补注册后重测。 |
| SF Symbol 未知名称回落 | 未验证   | 查看了设置页、会话页和 Usage 页（`04-settings.jpeg`、`08-settings-lower.jpeg`、`16-usage.jpeg`），设置页已知图标与 0.2.26 一致。没有找到并确认一个原来因未知名称而显示圆圈的具体位置，所以不能判定该修复。底部会话标签显示的是消息圆泡图标，由 `OriginalWorkspaceTabs.ets` 单独映射，与本次改动无关。                                                                                                                                                                                                |
| 设置二级页边缘返回     | 真机失败 | Environments 页从 x=8、x=40 向右滑，弹出的是系统侧边应用栏（`06-edge-back.jpeg`、`06c-edge-back-40.jpeg`）；从 x=70 向右滑没有反应（`06e-edge-back-70.jpeg`）。Appearance 页从 x=55 向右滑也没有返回（`06h-appearance-edge.jpeg`）。屏幕密度 3.25，以上起点都在 30vp 内。两次都用系统返回键回到设置页。                                                                                                                                                                                              |
| 语音 locale            | 未验证   | 按要求只看代码，没有录音。`OriginalExpoGlassAndVoiceModule.ets:126-165`：创建指定语言的引擎失败时直接抛错，`prepareAppleSpeech` 捕获后返回 `null`；`transcribeWithAppleSpeech` 同样调用该函数，错误继续向上抛。没有改用 zh-CN 的分支。                                                                                                                                                                                                                                                               |
| 顶栏玻璃               | 未验证   | 本版未改。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |

另外观察到：USER-29884 会话的输入框展开，显示灰色提示文字「继续 USER-29884……」，输入框区域较大且有模糊背景（`11-table-bold.jpeg`、`12-table-code.jpeg`）。0.2.26 的 `09-table-search.jpeg` 也出现过类似的展开输入框。未进一步定位，不能确定是本版引入的问题。

10:09（UTC+8）手机已回到桌面（`18-final-home.jpeg`），交还设备。截图和记录拉到 box 并核对哈希后，qiuz1 上的临时截图、脚本和 HAP 已移入废纸篓。
