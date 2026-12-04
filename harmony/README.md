# T3 Code Harmony（自用）

纯血 HarmonyOS NEXT 原生客户端（ArkTS / ArkUI），不使用 React Native / Expo。

## 状态

M0 工程骨架：仅包含 Stage 模型入口页，尚未接入 T3 Server。

## 结构

```
AppScope/                 应用级配置（bundleName: com.qiuz.t3code.mobile）
entry/                    entry 模块
  src/main/ets/
    entryability/         UIAbility 入口
    pages/Index.ets       首页
build-profile.json5       构建配置（签名需本地配置）
hvigor/                   hvigor 配置
```

## 本地构建

1. 在 DevEco Studio（qiuz1）打开本目录；
2. 签名使用 `~/Documents/t3code-harmony-signing/`：
   - `t3code-release.p12`（alias `t3code`，密码见同目录 `.password`）
   - `t3code_release_20261204.cer`
   - `t3code_release_profile_20261204.p7b`
   - 调试可用 `t3code_debug_20261204.cer` + `t3code_debug_profile_20261204.p7b`
3. 将 `agconnect-services.json` 放入 `entry/`（未入库）；
4. `hvigorw assembleHap` 或 DevEco Run。

## 不入库

- 签名材料、密码、`agconnect-services.json`；
- 构建产物 `build/`、`.hvigor/`、`oh_modules/`。

## 规划

M0：连接 T3 Server（配对 + WebSocket RPC）→ M1：线程/审批 → M2：Push/语音 →
M3：Diff/终端/全量体验对齐。详见 `docs/`（后续补充）。
