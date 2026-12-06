# Harmony 原生客户端 — 会话交接（2026-12-04）

> 供 [Harmony 测试版 CC 编排](t3-thread://v2/ce729c34-8b9a-4187-8ead-7c5f4245d042/mcp:95b0edba-2a3b-4847-a860-bcf862122878) 及后续开发读取。证据与密钥**不入库**。

## 用户目标（必须记住）

- **纯血 HarmonyOS NEXT**（ArkTS / ArkUI Stage），**不用 RN/Expo**。
- **自用**，不上架 AppGallery；走 **指定设备发布**（原内部测试）自下载安装。
- 长期：**全功能 / 交互 / 体验对齐**官方 iOS/Android T3 Code（估算 65–95 人周）；含 **折叠屏**、**语音转文字**（Core Speech Kit zh-CN）、**华为 Push**（需改 `infra/relay`）。
- **本轮交付**：开发 + 自验 + **指定设备发布**测试包 + **manifest + DeepLink**，通知用户下载。
- 用户口头授权：编排线程可 **commit/push**（若仅文档/工程配置且已验收）；密钥与 `agconnect-services.json` **禁止提交**。

## 仓库与分支

| 项 | 值 |
|----|-----|
| Fork | `git@github.com:qiuziz/t3code.git` |
| 分支 | `feat-harmony-native-client` |
| 工程目录 | 仓库根目录 `harmony/`（**不在** `apps/`，避免 pnpm workspace） |
| bundleName | `com.qiuz.t3code.mobile` |
| qiuz1 构建副本 | `~/work/t3code-harmony-build`（可与 git 同步；未提交改动可能在副本上） |

## 开发机 qiuz1（唯一原生构建面）

- T3 linked env：`0f33857a-4e11-4c61-917f-b522961951d8`（label `qiuz.m1.mbp`）
- SSH：`ssh qiuz1`
- DevEco Studio：**26.0.1**（Build 26.0.1.450），SDK **API 26 / HarmonyOS 26.0.1**
- `export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk`
- PATH：`/Applications/DevEco-Studio.app/Contents/tools/node/bin`
- 旧 DevEco 6.0.1 备份：`/Volumes/ajk-disk/DevEco-Studio-6.0.1-backup-20261204/` 与 `/Applications/DevEco-Studio-6.0.1.app`（安居客勿误用新编译器时可回退）

### DevEco CLI（关键）

```bash
npx -y @deveco/deveco-cli@stable   # v1.3.1-stable
```

常用：

```bash
# 镜像与模拟器
npx @deveco/deveco-cli@stable emulator license accept
npx @deveco/deveco-cli@stable emulator image download --device-type foldable --os-version "HarmonyOS 7.0.0(26.0.1)"
npx @deveco/deveco-cli@stable emulator create t3code_fold --device-type foldable --os-version "HarmonyOS 7.0.0(26.0.1)" --force
npx @deveco/deveco-cli@stable emulator start t3code_fold
npx @deveco/deveco-cli@stable emulator fold half-open|open|close --target t3code_fold

# 构建运行（在工程根）
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk
cd ~/work/t3code-harmony-build
npx @deveco/deveco-cli@stable run --device 127.0.0.1:5555 --build-mode debug
npx @deveco/deveco-cli@stable ui screenshot --device 127.0.0.1:5555 -o /tmp/shot.png
```

- 模拟器名 **不要带连字符**（`t3code-fold` 被拒，用 `t3code_fold`）。
- 串号：`127.0.0.1:5555`（`hdc list targets`）。
- **勿手搓 AVD**：CLI `emulator create` 会处理 license/image；手改 config.ini 易出现 uuid / image_signature 错误。
- 手搓 `hvigorw assembleHap` 前必须设 `DEVECO_SDK_HOME`，否则 `DEVECO_SDK_HOME invalid`。

### 已验证端到端（2026-12-04）

- `devecocli run --device 127.0.0.1:5555 --build-mode debug` → BUILD SUCCESSFUL → App installed → EntryAbility started。
- 截图证据（本机 evidence，非仓内）：
  - `/Users/qiuz/work/brain-evidence/t3code/2026-12-04-harmony-emulator/t3code_fold.png`
  - `.../t3code_fold_half.png`
- **已交付（2026-12-06）**：`build-profile.json5` 的 `signingConfigs` 仍为空（签名走下面的独立工具链），SDK 版本 `5.0.0(12)`；**device-test 签名 HAP 0.1.0 / 1000000 已发布**，SHA256 `e823b88ecd95846f6924dfd2d02e67c1ff8e4ffbd682e94331c06b18e55e3308`。

## 签名与 AGC（路径在 qiuz1，同步到本机 ~/Documents）

根目录：`~/Documents/t3code-harmony-signing/`

| 文件 | 用途 |
|------|------|
| `t3code-release.p12` | keystore，alias `t3code` |
| `t3code-release.password` | 密码（600） |
| `t3code_release_20261204.cer` | Release 证书 |
| `t3code_debug_20261204.cer` + `t3code_debug_profile_20261204.p7b` | 真机调试（Mate60Pro-qiuz1、Pura X Max） |
| **`t3code_device_test_profile_20261204.p7b`** | **指定设备发布**（本轮 HAP 应用此 profile） |
| `agconnect-services.json` | 复制到 `entry/` |

SHA256：

- release profile: `5bb181b27f0d1306d98b31b99642204b549741a7d147e0a00dda433a684b864a`
- device-test profile: `fe53d5d5b0237f21342cf4e73cb497521bf19da971c58699fdb32f5480eaeb3a`

签名工具（两个都要，**必须用 DevEco 自带 JBR 跑**，系统 JDK 不支持 HmacPBESHA256）：

- HAP：`/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/lib/hap-sign-tool.jar`
- manifest：`/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/lib/manifest-sign-tool-1.0.0.jar`

manifest 里的 `sign` 字段就是 `manifest-sign-tool` 的签名结果；`packageHash` 填 HAP 的 SHA256。

### AGC 应用信息

| 键 | 值 |
|----|-----|
| APP ID | `6917623545639458009` |
| packageName | `com.qiuz.t3code.mobile`（**禁止包名含 harmony**；曾误建 `moblie` 已删重建） |
| projectId | `101653523866005927` |
| teamId | `420086000305644115` |
| Push Kit | 已在开放能力管理开启；服务端 relay 仍仅 ios/android |

管理配置：

`/Users/qiuz/work/brain/projects/harmony/skills/harmony-ajk-agc-release/config/t3code.json`

- Service Account 必须是 **开发者级凭证**（非项目级），否则 Connect API **403**。
- 凭据：`~/.config/t3code/agc-service-account.json`（`key_id` / `private_key` / `sub_account`）
- 控制台内部 API 会话：`~/.config/t3code/agc-session.json`（Cookie + `csrf` + `teamId`）
- `agc_login.js` 已支持 `--app-url`；session CSRF 若 403，从浏览器 Network 抓 `X-HD-CSRF` + `agcTeamId` 修补。
- 验证：`agc_release status --config config/t3code.json` → `STATUS_DONE`

### 指定设备发布（测试通道）

2026-12-06 已发布的一版（地址随 CDN 内容哈希变化，重新发布后取最新）：

| 资源 | 地址 |
|---|---|
| HAP | `https://pages.anjukestatic.com/fe/esf/img/0f53e9d6/t3code-harmony-device-test-release.hap` |
| manifest | `https://pages.anjukestatic.com/fe/esf/img/cee0a293/manifest.json5` |
| 安装页 | `https://pages.anjukestatic.com/fe/esf/img/158e6dd6/t3code-harmony-install.html` |
| 二维码 | `https://pages.anjukestatic.com/fe/esf/img/3f9cb0e4/t3code-harmony-install-qr.png` |

CDN 上传后有 404 传播延迟，**必须轮询到 HTTP 200 且 SHA256 与本地一致** 才算发完。


- 不上架审核；自托管 **HTTPS** `manifest.json5` + HAP/HSP。
- DeepLink：`store://enterprise/manifest?url=https://.../manifest.json5`（url 需 encode）
- 设备上限 100，中国大陆。
- manifest 需 `bundleName`、`versionCode`、`packageUrl`、`packageHash` 等（查官方企业 manifest 文档）。

## 浏览器 / 自动化踩坑

- 查华为文档：**WebFetch 常 403**；用技能 **`wb-browser-companion`**（真实 Chrome + `127.0.0.1:18789` 桥）。
- AGC 下载私钥会 **触发多文件下载拦截**，浏览器停在「申请权限」→ 用户已要求：**结合 CUA/浏览器技能处理**，不要假设下载成功。
- Engram：`skill-feedback/wb-browser-companion/multi-download-permission`

## 功能与技术路线备忘

| 能力 | 方向 |
|------|------|
| 协议 | 对齐 `packages/contracts` + `packages/client-runtime`；WebSocket RPC 连 T3 Server（配对见 mobile/server 文档） |
| 语音 | `@hms.ai.speechRecognizer`，`zh-CN`，`online:1`；**小艺无公开 STT API** |
| Push | AGC Push + fork `infra/relay` 增加 `harmonyos` 或自建 sidecar |
| 折叠 | `module.json5` deviceTypes、`fold` 状态 UI；模拟器 `emulator fold` |
| 规模 | 全量 parity 非 2 天可完成；本轮 M1 骨架 + 测试包 |

## 编排线程契约（delivery-orchestration）

- `delegate_task` + `mode:async` + **`runtimeMode: full-access` 每层必写**。
- 构建类子任务 **`environmentId: 0f33857a-4e11-4c61-917f-b522961951d8`**。
- 禁止对子任务 `wait`（审批会卡父线程）。
- evidence 写到 `/Users/qiuz/work/brain-evidence/t3code/harmony-test-release/`，勿写业务仓。
- CDN：技能 **ajk-cdn-upload**（安居客 CDN，可托管 HAP/manifest）。

## 相关 T3 线程

- 用户对话线程：[T3 Code 鸿蒙安装与移动端构建](t3-thread://v2/ce729c34-8b9a-4187-8ead-7c5f4245d042/8dff5df1-6b10-4687-9bc1-c11e734f2501)
- 编排执行线程：[Harmony 测试版 CC 编排](t3-thread://v2/ce729c34-8b9a-4187-8ead-7c5f4245d042/mcp:95b0edba-2a3b-4847-a860-bcf862122878)

## 提交建议（编排线程）

合入前请包含（若已改）：

- `harmony/build-profile.json5`（SDK 26 + signingConfigs，**勿提交密码明文到仓**；可用本地 `signingConfigs` 指向 `~/Documents/...` 或文档说明）
- `harmony/entry/**` M1 / 折叠 UI
- `harmony/README.md`、`harmony/docs/*`
- 提交信息示例：`docs(harmony): session handoff and dev cli notes` / `feat(harmony): m1 connect skeleton`

---

*由主会话收尾写入；以 qiuz1 实机验证为准。*
