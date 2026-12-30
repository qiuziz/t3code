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

状态：未上机验证。桥接层把 `Uint8Array` 以什么形态传给 ArkTS 也未上机确认，代码同时接受 `Uint8Array`、`ArrayBuffer`、数组和带 `length` 的对象。

## 4. 质检官 P2 疑似项

### SF Symbol 未知名称回落

- iOS 依据：`apps/mobile/node_modules/expo-symbols/ios/SymbolView.swift:51-53`，`UIImage(systemName:)` 返回 nil 时直接 return，不设置图片，界面上什么都不画，也不会画圆圈。
- 鸿蒙原状：`OriginalSymbolMap.ets` 的 `default` 返回 `sys.symbol.circle`。
- 改动：`default` 改为返回 `undefined`。`OriginalPassthroughViews.ets` 的 `OriginalSymbolView` 和 `OriginalV5NativeHeader.ets` 的菜单图标在结果为 `undefined` 时不渲染 `SymbolGlyph`。顶栏按钮经 `headerButtonSymbol` 得到 `undefined` 时，沿用原来的纯文字按钮。
- 状态：未上机验证。

### 语音 locale 失败回落 zh-CN

- iOS 依据：`apps/mobile/modules/t3-voice-transcription/ios/AppleSpeechEngine.swift:46-51`，找不到等价 locale 时抛 `unsupportedLocale`，不换成别的语言。`T3VoiceTranscriptionModule.swift:14-20` 把这个错误转成 `null`，JS `voiceTranscription.ios.ts:127-133` 据此报 unsupported-locale。
- 改动：`OriginalExpoGlassAndVoiceModule.ets` 的 `createSpeechEngineForLocale` 去掉失败后改用 zh-CN 的分支，直接抛出原错误。`prepareAppleSpeech` 捕获后返回 `null`，与 iOS 一致。
- 状态：未上机验证。

### 顶栏玻璃 BlurStyle.Thin

- iOS 依据：`apps/mobile/node_modules/expo-glass-effect/ios/GlassStyle.swift:11-16` 和 `GlassView.swift:179-180` 使用 `UIGlassEffect` 的 `.regular` / `.clear`，这是 iOS 26 的液态玻璃材质，不是 `UIBlurEffect`。
- 鸿蒙：SDK 的 `BlurStyle` 只有 Thin、Regular、Thick 等模糊材质（`common.d.ts` 中 BlurStyle 说明），没有液态玻璃对应物。`BlurStyle.Thin` 是模糊近似。换成别的 BlurStyle 也不会变成液态玻璃，所以不改。
- 状态：未上机验证（未改，依据如上）。

### legacy 栈边缘返回手势

- iOS 依据：`apps/mobile/src/features/layout/nested-stacks.tsx:23` `gestureEnabled: true`；`apps/mobile/src/native/createV5StackNavigator.ios.tsx:188` 只在 `gestureEnabled === false` 或 `preventRemove` 时禁止原生返回。
- 改动：`OriginalLegacyEnvelope.ets` 的 push 页面加 `parallelGesture` 横向右滑。起点在屏幕左侧 30vp 内、右滑超过 60vp、当前页是栈顶且栈深大于 1、`gestureEnabled` 不为 false、`preventNativeDismiss` 不为 true 时，发出与系统返回键相同的 `hardwareBackPress`，由 React 导航决定是否返回，不直接改 ArkUI 路径。
- 差异：iOS 是跟手的交互式返回动画，这里只在松手后触发返回，没有跟手动画。
- 状态：未上机验证。

## 1 补充：表格单元格行内代码

质检官补充：0.2.26 表格单元格里的反引号行内代码也按字面显示。

- `f782f84aaf` 已让单元格走 `parseInlineRuns`，单反引号行内代码按 `renderRuns` 的样式显示（等宽、底色），与加粗同一处修改。iOS 依据同上：`TableContainerView.m:100-135`。
- 本次补两处会让反引号残留的情况：
  - 拆分表格行时原来直接按 `|` 切，代码里的 `|` 或 GFM 的 `\|` 会把单元格切断，反引号落单。现在代码段内的 `|` 和 `\|` 不作为分隔，`\|` 还原成 `|`。
  - `parseInlineRuns` 原来只认单反引号，`code` 会剩下外侧反引号。现在按相同长度的反引号串配对，并去掉代码两端各一个空格。这个解析也用于正文段落。
- 状态：未上机验证。

## 构建

- 按本轮指定，在 Linux box 上用 `build-harmony-bundle.mjs` 生成 Release + Hermes 字节码（文件头 `c6 1f bc 03`），hvigor `assembleHap -p buildMode=release` 成功，签名后 `verify-app` 成功。
- HAP 内 `module.json`：bundleName `com.qiuz.t3code.mobile`，versionName `0.2.27`，versionCode `1000129`，buildMode `release`。包内 bundle 与构建产物 sha256 一致。
- HAP：`/workspace/t3-release-out/t3code-harmony-0.2.27-release-signed.hap`
- 大小：74,298,394 字节
- sha256：`9a759cb0999ebc3beb94609370782b33c2a1dd42a1ed46211ee3560a4cae8d3c`
- 未发布，未触碰 txy 和 hap.qiuz.site。
