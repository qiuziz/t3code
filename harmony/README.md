# T3 Code Harmony（自用）

纯血 HarmonyOS NEXT 原生客户端（ArkTS / ArkUI），不使用 React Native / Expo。

**交接文档（AGC、签名、qiuz1、踩坑）**：[`docs/SESSION_HANDOFF_2026-12-04.md`](docs/SESSION_HANDOFF_2026-12-04.md)

## 状态

- **已交付 0.1.0（versionCode 1000000）**：device-test 签名 HAP + 已签名的企业 manifest + 安装页 + 二维码。
- 协议层、认证层、状态层、列表/会话页均已接通真实 T3 Server（配对 → token → WebSocket → 会话 → 消息流）。
- 签名与发布的完整命令见 [`docs/SESSION_HANDOFF_2026-12-04.md`](docs/SESSION_HANDOFF_2026-12-04.md)。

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

hvigor：仓库里没有 `hvigorw` wrapper，用 DevEco 自带的：

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
export PATH=/Applications/DevEco-Studio.app/Contents/tools/node/bin:$PATH
/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap
```

`assembleHap` 不会签名（`build-profile.json5` 的 `signingConfigs` 为空），签名与 manifest 步骤见交接文档。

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

已交付：M0 工程骨架 + M1 连接/会话/列表/消息流 + iOS 对齐功能（底部 4 Tab 导航、语音输入、Files 目录与多媒体/PDF 预览、Diff 审阅、多会话 PTY 终端、PR 列表与详情、Usage、Settings、附件上传与内联预览、草稿工作区与分支分页搜索、顶栏 Git 操作与项目脚本菜单）+ 指定设备发布测试包。

未交付：Push 推送、左滑手势、深色主题、多环境切换与部分 Settings 子页。全量工期见交接文档。

## CI

`harmony-release.yml` 的 `paths` 只评估一次 push 的前 300 个变更文件。上游合并一次改动超过 300 个文件，且前 300 个落在 `.agents/`、`.repos/`，所以 `6e70bd998e` 推到 `feat/harmony-upstream-sync-1229` 后没有触发签名构建。本段只改 `harmony/README.md`，用来触发 `0.2.15 (1000117)` 的 Release 签名。
