# T3 Code Harmony 0.2.25 (versionCode 1000127)

- 日期：2026-12-30（UTC+8）
- 分支：`feat/harmony-upstream-sync-1229`，基线 `228ec2137c`
- 进度：已完成构建、签名和 Mate 60 Pro 真机验证。

## 改动

1. **SecureStore 落盘前加密**。iOS `expo-secure-store/ios/SecureStoreModule.swift:35-41,97-115` 的同步写入直接进入 Keychain。鸿蒙原先在 `setValueWithKeySync` 先把明文写入 preferences，再异步加密。现在 JS 的同步写入由 `harmony/entry/src/main/cpp/originalRuntime/OriginalExpoSecureStore088.cpp` 用 HUKS NDK 同步加密，只把密文交给 ArkTS 写盘。异步写入和加密失败都不再回退写明文，而是报错。启动预热会同步等待遗留明文迁移完成。空字符串原先无法通过 HUKS `finishSession`，现在用单独前缀加密固定标记，格式仍兼容原有 `__t3_huks_v1__:`。
2. **NATIVE-70 同步读取**。iOS `SecureStoreModule.swift:19-25,77-95`：同步与异步读取共用 Keychain 读取，键不存在才返回 null，出错时抛出。鸿蒙内部区分「不存在」「已解密」「存在但未解密」；预热超时或失败后，同步读取在 C++ 中阻塞调用 HUKS NDK 解密，解密失败抛错。JS shim 不再吞掉原生错误。每次写入和删除递增版本号，迟到的预热、异步读取和迁移不会覆盖新值或恢复已删除的值。
3. **ExpoNetwork 网络变化事件**。iOS `expo-network/ios/NetworkModule.swift:14-30、35-56、122-169` 在首个监听者订阅时启动监听，通过 `onNetworkStateChanged` 发送网络状态；JS 入口是 `expo-network/src/Network.ts` 的 `addNetworkStateListener`，共享代码在 `apps/mobile/src/connection/platform.ts:31-35` 订阅。鸿蒙监听默认网络的 `netAvailable`、`netLost`、`netCapabilitiesChange`，转换为相同事件，最后一个监听者移除或模块销毁时注销。

- Release + Hermes 包在 qiuz1 构建并签名，`verify-app` 成功。HAP：主力机 `~/work/brain-evidence/t3code/0.2.25-20261230/t3code-harmony-0.2.25-release-signed.hap`，74,280,942 字节，sha256 `0bfe3b53d1cbc020eaf1b4851f1f3d0e781c9ded52bf96c99aa75fb0a37d63ec`。未发布到 `hap.qiuz.site`。

## 真机验收（Mate 60 Pro）

证据目录：主力机 `~/work/brain-evidence/t3code/0.2.25-20261230/`。日志均为 UTC+8。

| 项                                       | 状态     | 证据与说明                                                                                                                                                                                                                                                                            |
| ---------------------------------------- | -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 启动迁移遗留明文                         | 真机通过 | `hilog-secure-network.txt`：升级前日志为 4 条记录、3 条加密。07:18 首次启动 0.2.25：`entries=4 encrypted=3 decrypted=3 legacy=1 migrated=1 failed=0`。07:21 最终包再次冷启动：`entries=4 encrypted=4 decrypted=4 legacy=0 failed=0`。应用沙箱无权限直接读取磁盘文件，依据为应用日志。 |
| HUKS NDK 同步加解密                      | 真机通过 | 同上：`sync native check stored=4 matched=4 roundtrip=1`。C++ 同步解密现有 4 条记录，结果与 ArkTS 解密缓存一致；普通值和空字符串的同步加密后解密成功。该自检不写盘，不记录凭据。                                                                                                      |
| 实际配对或重新保存凭据时的同步写入       | 未验证   | 未重新配对或改写真实凭据，以避免改动配对数据。                                                                                                                                                                                                                                        |
| 冷启动后配对保留                         | 真机通过 | `04-final-cold.jpeg`、`08-final-env.jpeg`：最终包冷启动后 Environments 中 `qiuz.mbp.m1.16` 为 Connected。                                                                                                                                                                             |
| 预热超时或失败后的同步读取、迟到预热竞态 | 未验证   | 正常启动预热仅 26–41 ms，未在真机注入超时、失败或并发写入。                                                                                                                                                                                                                           |
| 关闭 Wi-Fi 后提示断网                    | 真机通过 | `10-offline.jpeg`：07:23:32 `netLost type=NONE connected=false`，Environments 显示 `This device is offline`。手机无 SIM 卡。只关闭手机 Wi-Fi。                                                                                                                                        |
| 恢复 Wi-Fi 后重连                        | 真机通过 | `11-recovered.jpeg`、`12-connected.jpeg`：07:23:42 起收到 `netAvailable type=WIFI`，恢复过程中 07:23:44 又短暂出现一次 netLost，0.8 秒后再次 netAvailable。界面先显示 Reconnecting...，随后自动变为 Connected。Wi-Fi 已恢复开启。                                                     |
| 5 步 1：打开会话                         | 真机通过 | `05-thread.jpeg`                                                                                                                                                                                                                                                                      |
| 5 步 2：只读查看消息显示                 | 真机通过 | `05-thread.jpeg`，未发送消息或修改会话。                                                                                                                                                                                                                                              |
| 5 步 3：切模型                           | 未验证   | `06-model.jpeg`：模型面板可打开；为遵守真实会话只读要求，未实际更换模型。                                                                                                                                                                                                             |
| 5 步 4：进设置                           | 真机通过 | `02-settings.jpeg`、`08-final-env.jpeg`                                                                                                                                                                                                                                               |
| 5 步 5：返回列表                         | 真机通过 | `07-backlist.jpeg`                                                                                                                                                                                                                                                                    |

0.2.24 的其余结果和 P2 源码结论见 `parity-0.2.24-changes.md`。Markdown 表格列未对齐的问题本版未修改。
