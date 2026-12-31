# T3 Code Harmony 0.2.35 远程图片预览

- 本地提交，**未推送**。
- 基线：`809142c1108`（0.2.35 / 1000137）。
- 版本保持 `0.2.35` / `1000137`。

## 现象

真机只读点开「房贷计算器重复展示贷款广告」内嵌图：下载成功（HTTP 200，336987 字节），随后进入 `com.huawei.hmos.hipreview`，但显示「预览失败」。hipreview 记录 `fileType=image/png`、`fileSize: 0`。Back 能回到 T3 会话，没有跳外部浏览器。

## 根因

`OriginalT3NativeControlsModule.ets` 在 PreviewKit 打开后，T3 进入后台。`hasDisplayed` 在 hipreview 仍展示、且首次「文件预览服务」授权弹窗尚未结束时返回 false。探测逻辑把 `backgroundObserved && !displayed` 当成预览已关闭，于 `16:13:15.036` 调用 `completeSession`，立刻 `unlink` 下载文件。

hipreview 是另一个进程。授权弹窗约到 `16:13:37` 才结束，之后才读文件，此时文件已被删，所以 `fileSize: 0`。

排除项：

- 写文件已经 `closeSync`，并且是同步 `writeSync`。本次补了 `fsyncSync`，不是主因。
- URI 已由 `fileUri.getUriFromPath(destPath)` 生成。hipreview 能拿到 `image/png` 和标题 `image.png`，说明 URI 和类型已被识别。
- 文件名是 `preview-<time>-<seq>.png`，扩展名存在。

## 修改

只改鸿蒙原生 `OriginalT3NativeControlsModule.ets`：

- 记录宿主是否仍在后台。
- 宿主仍在后台时，不因为 `hasDisplayed == false` 结束会话，也不删除临时文件。
- T3 回到前台且预览已不在显示时，再结束会话并清理临时文件。
- 下载落盘后 `fsyncSync`。

iOS 对照：`apps/mobile/modules/t3-native-controls/ios/T3NativeImageViewer.swift:38` `present` 在 App 内展示图片，`:70` `dismiss` 关闭后回到原界面。

## 共享代码

不改 `apps/mobile`、`packages`。
