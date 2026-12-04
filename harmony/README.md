# T3 Code Harmony（自用）

纯血 HarmonyOS NEXT 原生客户端（ArkTS / ArkUI），不使用 React Native / Expo。

**交接文档（AGC、签名、qiuz1、踩坑）**：[`docs/SESSION_HANDOFF_2026-12-04.md`](docs/SESSION_HANDOFF_2026-12-04.md)

## 状态

- **M0**：工程骨架 + 模拟器已跑通（qiuz1，`t3code_fold` / API 26）。
- **进行中**：M1 连接、签名测试包、指定设备发布 manifest（见编排线程）。

## 结构

```
AppScope/                 应用级配置（bundleName: com.qiuz.t3code.mobile）
entry/                    entry 模块
  src/main/ets/
    entryability/         UIAbility 入口
    pages/Index.ets       首页
docs/                     会话交接与运维说明
build-profile.json5       构建与签名（本地配置）
hvigor/
```

## 开发机 qiuz1（必须）

原生构建、DevEco、模拟器均在 **qiuz1** 执行，不在主力机 `qiuz` 上跑 `assembleHap`。

工程副本常用路径：`~/work/t3code-harmony-build`（与仓库 `harmony/` 同步）。

## 构建与运行（DevEco CLI）

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export PATH=/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH

cd ~/work/t3code-harmony-build   # 或本仓库 harmony/

# 折叠模拟器
npx -y @deveco/deveco-cli@stable emulator start t3code_fold
npx -y @deveco/deveco-cli@stable run --device 127.0.0.1:5555 --build-mode debug
```

hvigor：在已设置 `DEVECO_SDK_HOME` 时可用 `./hvigorw assembleHap`。

## 签名（不入库）

目录：`~/Documents/t3code-harmony-signing/`

- Release：`t3code-release.p12`（alias `t3code`）、`t3code_release_20261204.cer`、`t3code_release_profile_20261204.p7b`
- 调试真机：`t3code_debug_*`
- **指定设备发布**：`t3code_device_test_profile_20261204.p7b` + 同上 p12/cer
- `agconnect-services.json` → `entry/`

详见交接文档中的 SHA256 与 AGC appId。

## 不入库

见 [`.gitignore`](.gitignore)：`*.p12`、`*.cer`、`*.p7b`、`agconnect-services.json`、构建产物等。

## 规划

M0 连接 T3 Server → M1 线程/审批 → M2 Push/语音 → M3 Diff/终端/体验对齐。全量工期见交接文档。
