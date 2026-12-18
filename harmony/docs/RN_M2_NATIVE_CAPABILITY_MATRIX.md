# T3 Code HarmonyOS NEXT 原版 RN（RNOH 0.88 + Hermes）M2 原生能力与降级矩阵

更新时间：2026-12-18（UTC+8）  
适用分支：`feat/harmony-rn-native-bridge`（同包 `com.qiuz.t3code.mobile`）

## 状态定义
- **Real Native**：已通过 RNOH 0.88 C++ `ArkTSTurboModule` + ArkTS 原生 Kit 落地，走真实系统能力。
- **Shared ArkTS Bridge**：与 ArkTS 主端共享同一份本地配对状态、数据存储、WebSocket/HTTP 或系统服务。
- **Graceful Fallback / Platform Limited**：受 HarmonyOS 平台能力、AGC/权限或 M2 范围限制，已确认调用不会抛未捕获异常或打白 RN 页面，按约定安全降级。

## M2 原生能力全量清点表

| 能力 | JS / 原生模块名 | 状态 | 实现文件与 HarmonyOS Kit API | 备注 / 平台限制 |
| :--- | :--- | :--- | :--- | :--- |
| 配对状态、会话列表与历史详情同步 | `T3HarmonyRendererWorkspace` | Shared ArkTS Bridge | `RendererWorkspaceHost.ets`、`OriginalWorkspaceOwner.ets`、`RendererRawShellTap.ets`、`PairedProjectionPackage.cpp` | 与 ArkTS 共用同一份配对凭证与本地状态，支持会话详情/历史分页与实时 WS 刷新 |
| 双向全进程重启切换（ArkTS ⇄ 原版 RN） | `T3HarmonyRendererWorkspace.restartInArkts` | Shared ArkTS Bridge | `EntryAbility.ets`、`RendererBootPreference`、`OriginalWorkspaceRoot.ets` | 默认 ArkTS 启动，设置页双向切换触发整进程重启 |
| 安全区与折叠屏/宽屏视口 | `RNCSafeAreaContext` / `SafeAreaTurboModule` | Real Native | `OriginalSafeAreaProvider.ets`、`OriginalSafeAreaFabricPackage.cpp` | 绑定 `@kit.ArkUI` `window` 安全区与 `onAreaChange` 视口测量 |
| 键盘高度与避让 | `KeyboardController` / `KeyboardObserver` | Real Native | `OriginalKeyboardPackage.ets`、`keyboard/` C++ | 监听 `@kit.ArkUI` 窗口键盘高度变化并转发 RN |
| 系统返回手势与物理返回键 | `BackHandler` / `hardwareBackPress` | Real Native | `OriginalWorkspaceRoot.ets`、`OriginalWorkspaceWindow.ets`、`OriginalCompactStackHost.ets`、`OriginalLegacyEnvelope.ets`、`workspace.runtime.bundle` (`mod 4487`) | `onBackPress` 转发 `core.dispatchBackPress()`；`CompactStack` 与 `LegacyEnvelope` 统一 200ms 防抖；放开 `useWorkspaceBack` 监听优先收起键盘再退页，根页交由 RNOH `DeviceEventManager` 退出 |
| 剪贴板读写 | `ExpoClipboard` | Real Native | `OriginalExpoClipboardModule.ets`、`OriginalExpoClipboard088.cpp` | 基于 `@kit.BasicServicesKit` `pasteboard` 读写文本与 URL；`addClipboardListener` 按平台限制显式不可用 |
| 系统分享 | `ShareModule` | Real Native | `OriginalShareModule.ets`、`OriginalShare088.cpp` | 基于 `@kit.ShareKit` `systemShare.ShareController`（文本与链接） |
| 图片/视频附件选择 | `ExponentImagePicker` | Real Native | `OriginalExpoImagePickerModule.ets`、`OriginalExpoImagePicker088.cpp` | 基于 `@kit.MediaLibraryKit` `photoAccessHelper.PhotoViewPicker` + `@kit.ImageKit` 读取宽高，拷贝到 `cacheDir/t3-picker-cache/` 返回可读 `file://` URI；拍照入口 `launchCameraAsync` 安全降级为 `canceled: true` |
| 文件/文档附件选择 | `ExpoDocumentPicker` | Real Native | `OriginalExpoDocumentPickerModule.ets`、`OriginalExpoDocumentPicker088.cpp` | 基于 `@kit.CoreFileKit` `picker.DocumentViewPicker`，拷贝到 `cacheDir/t3-picker-cache/` 返回可读 `file://` URI 与真实大小/MIME |
| 沙箱文件系统（附件持久化与读取） | `ExpoFileSystem` | Real Native | `OriginalExpoFileSystemModule.ets`、`OriginalExpoFileSystem088.cpp`、`workspace.runtime.bundle` (`mod 2646`) | 基于 `@kit.CoreFileKit` `fileIo` + `@kit.ArkTS` `util.Base64Helper`，严格限制在 `cacheDir`/`filesDir`/`tempDir` 内；支持 `File`/`Directory` 持久化、复制、删除、`base64/utf8` 读写与 `getInfoAsync` |
| 远程推送默认登记与权限查询 | `ExpoNotifications` | Shared ArkTS Bridge | `EntryAbility.ets`、`PushRegistration.ets`、`DefaultPushRegistration.ets`、`OriginalExpoNotificationsModule.ets`、`OriginalExpoNotifications088.cpp`、`workspace.runtime.bundle` (`mod 3242`) | `rn` 启动同步触发默认推送登记；复用 `@kit.PushKit` `pushService.getToken()` 与 `@kit.NotificationKit` `notificationManager`；模拟器或无 AGC 权限构建返回结构化降级 `{ type: 'harmony', data: '', status }`，不崩溃 |
| 触觉反馈 | `ExpoHaptics` | Real Native | `OriginalExpoHapticsModule.ets`、`OriginalExpoHaptics088.cpp`、`module.json5` (`ohos.permission.VIBRATE`) | 基于 `@kit.SensorServiceKit` `vibrator.startVibration`；无马达设备或模拟器静默降级不抛错 |
| 外部链接与 Deep Link | `ExpoLinking` / `LinkingManager` | Real Native | `OriginalExpoLinkingPackage.ets`、`OriginalExpoLinkingCppPackage` | 支持 `t3code://` 与外部 URL 打开 |
| 应用/设备元数据与本地化 | `ExponentConstants` / `ExpoApplication` / `ExpoDevice` / `GtReactNative` | Real Native | `OriginalExpoPublicMetadataModule.ets`、`OriginalExpoDevice088.cpp`、`OriginalGtLocaleModule.ets` | 提供真实鸿蒙包版本、设备信息与系统语言 |
| 字体与资源加载 | `ExpoAsset` / `ExpoFontLoader` / `ExpoFontUtils` | Real Native | `OriginalExpoAssetPackage.ets`、`OriginalExpoFontPackage.ets` | 加载 rawfile 内置字体与静态资源 |
| 动画与手势底座 | `ReanimatedModule` / `WorkletsModule` / `RNGestureHandlerModule` | Real Native | `OriginalReanimated048Package`、`OriginalWorklets014Package`、`OriginalRNGH35ModulePackage` | RNOH 0.88 原生动画与手势检测 |
| 文件排序 | `T3OriginalFileCollation` | Real Native | `OriginalFileCollationModule.ets`、`OriginalFileCollation088.cpp` | 基于 ICU 本地化自然排序 |
| 语音转写（音频录制/识别） | `T3VoiceTranscription` | Graceful Fallback / Platform Limited | ArkTS 侧已有 `voice/`（`CoreSpeechKit`），RN 侧通过 `requireOptionalNativeModule('T3VoiceTranscription')` 探测 | RN 侧检测到 `decodeRecording` 缺失时自动隐藏语音按钮，不崩溃；后续 M3 可桥接 ArkTS `voice/` |
| 相机直拍 | `ExponentImagePicker.launchCameraAsync` | Graceful Fallback / Platform Limited | `OriginalExpoImagePickerModule.ets` | 返回 `{ canceled: true, assets: null }` 且相机权限返回 `denied`；用户可通过相册选择器上传照片，后续 M3 可接 `@kit.CameraKit` `cameraPicker` |
| 图片编辑压缩 | `ExpoImageManipulator` | Graceful Fallback / Platform Limited | `requireOptionalNativeModule` 探测 | 未注册时调用方走原图上传路径，不崩溃 |
| 内置浏览器 / OAuth WebBrowser | `ExpoWebBrowser` | Graceful Fallback / Platform Limited | 外部链接走 `ExpoLinking` / 系统浏览器 | T3 鸿蒙走桌面配对与 Deep Link，不依赖 `ExpoWebBrowser` |
| 加密随机数 / 安全存储 | `ExpoCrypto` / `ExpoSecureStore` | Graceful Fallback / Platform Limited | 凭证由 ArkTS `CredentialStore.ets`（HUKS/Preferences）统一托管 | RN 侧 `bundle` 未调用 `AsyncStorage` / `ExpoSecureStore`，状态通过共享 ArkTS 桥接持久化 |
| iOS 专属原生控件 / Expo Go / 热更新 | `ExpoUI` / `T3ComposerEditor` / `T3NativeControls` / `ExpoUpdates` / `ExpoGo` / `ExpoDevMenu` / `ExpoSplashScreen` / `ClerkExpo` | Graceful Fallback / Platform Limited | 均通过 `requireOptionalNativeModule` 可选探测或 RN JS 兜底 | iOS SwiftUI / Expo 托管专属模块，缺失时自动走跨平台 RN 实现，无 `Invariant Violation` |

## 平台限制与后续 M3 建议
1. **推送 Token 依赖签名与 AGC 权益**：模拟器及未开通 Push Kit 权益的 Debug 包无法拿到真实 AGC Token，已由 `OriginalExpoNotificationsModule` 统一转为 `status: 'unavailable' | 'rights-inactive'` 温和降级，真机签名正式包可自动拿到 Token 并上报。
2. **相机直拍与语音转写**：当前已保证不崩溃且相册/文档附件链路完整可用；M3 可按需把 `@kit.CameraKit` `cameraPicker` 与既有 ArkTS `voice/` 桥接到 `ExponentImagePicker.launchCameraAsync` 和 `T3VoiceTranscription`。
3. **文件上传大文件流式分块**：当前 `ExpoFileSystem` 支持同步复制与 `base64`/`utf8` 读取，满足聊天图片/文档附件大小上限；若后续开放超大视频上传，可补充流式分块句柄 `open()`。

