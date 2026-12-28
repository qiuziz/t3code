# T3 Code Fork 功能地图

本文件是 `qiuziz/t3code` 相对上游 `pingdotgg/t3code` 全部定制改动的**唯一权威索引**。每次新增/删除定制能力、改动 fork 专属文件或合并上游版本时，必须同步更新本文件；GitHub Actions `fork-feature-map-check.yml` 会在每个 PR 和 `main` push 自动运行 `node scripts/check-fork-feature-map.mjs` 强制校验。

## 基准锚点

- **上游基准 Tag**：`v0.1.18`
- **最近一次核对提交**：`1d6bba8711`（`origin/main`）
- **本地增量查看命令**：`git diff --stat 1d6bba8711..HEAD`（只看上次登记后的新增改动，无需重查全量 diff）
- **本地同步校验命令**：`node scripts/check-fork-feature-map.mjs`
- **关联 Brain 控制面**：`/Users/qiuz/work/brain/projects/t3code`

## 定制能力总览

| ID | 能力模块 | 核心入口 / 范围 | 上游冲突策略 | 守卫 / 验证 |
|---|---|---|---|---|
| `desktop-branding-proxy-signing` | 桌面端品牌、默认代理 `7897`、无签名 ad-hoc 重签与启动恢复 | `apps/desktop/src/boot.ts`、`apps/desktop/package.json`、`scripts/adhoc-sign-after-pack.cjs`、`scripts/build-desktop-artifact.ts` | **保留 fork**：`boot.ts`、bundle/产品名与 ad-hoc 签名保留 fork 策略 | `scripts/build-desktop-artifact.test.ts`、`build-custom-desktop.yml` |
| `telemetry-stub` | 彻底移除官方遥测上报与 OTel 环境探测 | `apps/server/src/telemetry/AnalyticsService.ts`、`packages/shared/src/otelEnvironment.ts` | **保留 fork**：遥测保持无上报 stub | `AnalyticsService.test.ts`、`otelEnvironment.test.ts` |
| `custom-ci-release-and-source-guard` | 双平台（macOS Desktop + Linux CLI）定制发布、上游自动同步、下载源守卫与本机功能地图 CI | `.github/workflows/{build-custom-*,sync-upstream,retry-custom-release,repair-release-latest,fork-feature-map-check,ci}.yml`、`cliRelease.ts`、`npmRelease.ts`、`install.sh`、`release-source-guard.test.ts` | **保留 fork**：所有 fork workflow 与下载源常量保留指向 `qiuziz/t3code`（`install.ps1` 刻意留上游） | `scripts/release-source-guard.test.ts`、`node scripts/check-fork-feature-map.mjs` |
| `local-acp-brand-icons` | 本地 ACP 提供商动态品牌识别与多账号角标（Web / RN / Nitro 三端） | `packages/contracts/src/acpRegistry.ts`、`packages/provider-acp-registry/**`、`apps/{web,mobile,mobile-nitro}` 图标资源与 picker/sidebar/settings 组件、`packages/client-runtime/src/state/*` | **合并上游并保留 fork**：新增本地品牌须同改 contracts、driver、三端 PNG 与 nitro 生成器 | `acpRegistry.test.ts`、`driver.test.ts`、`codebuddyAcp.test.ts`、`providerInstances.test.ts` |
| `antigravity-account-and-quota` | Antigravity（AGY）CLI 账号识别、受控额度探针（强杀超时子进程、无凭据文件兼容） | `apps/server/src/provider/AntigravityProvider.ts`、`antigravityAccountIdentity.ts`、`antigravityAuthSupport.ts`、`antigravityUsageLimits.ts`、`AntigravityDriver.ts`、`ProviderEventIngestor.ts` | **合并上游并保留 fork**：保留 CLI 自管凭据与超时强杀逻辑，防后台弹窗/孤儿进程 | `AntigravityProvider.test.ts`、`antigravityUsageLimits.test.ts`、`antigravityAccountIdentity.test.ts`、`ProviderEventIngestor.test.ts` |
| `harmony-private-push-replica` | 鸿蒙端私有远程推送活动副本与配对设备注册 | `apps/server/src/relay/{AgentAwarenessRelay,AgentAwarenessReplica,PrivateHarmonyActivitySink,PrivateHarmonyMac,PrivateHarmonySourceDevice}.ts`、`EnvironmentAuth.ts`、`cloud/http.ts` | **保留 fork**：私有推送链路与配对设备注册端点保持兼容上游 server 结构 | `AgentAwarenessRelay.test.ts`、`AgentAwarenessReplica.test.ts`、`PrivateHarmony*.test.ts`、`EnvironmentAuth.test.ts` |
| `usage-limits-ui-and-silent-errors` | 额度读取失败静默处理（不弹用户提醒）与三端 Usage UI / 文案 / 格式化调整 | `apps/server/src/usage/UsageService.ts`、`packages/shared/src/usage*.ts`、`apps/{web,mobile,mobile-nitro}` Usage 组件与多语言 `i18n/translations/*.json` | **合并上游并保留 fork**：保留失败不弹用户 notice 的策略 | `UsageService.test.ts`、`usageFormat.test.ts`、`usageLimits.test.ts`、`usageLimitsCopy.test.ts` |
| `provider-runtime-and-acp-tweaks` | Codex / ACP / ProviderRegistry 运行时微调（共享 T3 工具注册与审批、steer 拒绝处理、auth shell 等） | `apps/server/src/provider/{CodexProvider,ProviderRegistry}.ts`、`packages/provider-acp/**`、`packages/provider-core/src/server/snapshot.ts`、`packages/contracts/src/{environmentHttp,keybindings,server}.ts`、`knip.jsonc` | **按上游进展评估**：上游已修复项优先采纳上游，避免长期维护无必要分叉 | `ProviderRegistry.test.ts`、`steerDeclined.test.ts` |

## 机读清单（CI 同步守卫事实源）

```json fork-feature-map
{
  "schemaVersion": 1,
  "repo": "qiuziz/t3code",
  "upstreamRepo": "pingdotgg/t3code",
  "upstreamTag": "v0.1.18",
  "forkHead": "1d6bba8711",
  "features": [
    {
      "id": "desktop-branding-proxy-signing",
      "title": "桌面端品牌、默认代理与无签名 ad-hoc 重签",
      "purpose": "默认代理 127.0.0.1:7897、关闭遥测、com.qiuz.t3code 定制打包与无签名 macOS ad-hoc 重签",
      "conflictPolicy": "keep-fork",
      "patterns": [
        "apps/desktop/package.json",
        "apps/desktop/scripts/electron-launcher.mjs",
        "apps/desktop/src/app/DesktopStartupRecovery.ts",
        "apps/desktop/src/boot.ts",
        "apps/desktop/src/ipc/methods/window.test.ts",
        "scripts/adhoc-sign-after-pack.cjs",
        "scripts/build-desktop-artifact.ts",
        "scripts/build-desktop-artifact.test.ts"
      ],
      "verify": "vp test run scripts/build-desktop-artifact.test.ts"
    },
    {
      "id": "telemetry-stub",
      "title": "遥测无上报 Stub 与 OTel 屏蔽",
      "purpose": "彻底关闭官方遥测上报与 OTel 环境上报",
      "conflictPolicy": "keep-fork",
      "patterns": [
        "apps/server/src/telemetry/AnalyticsService.ts",
        "apps/server/src/telemetry/AnalyticsService.test.ts",
        "packages/shared/src/otelEnvironment.ts",
        "packages/shared/src/otelEnvironment.test.ts"
      ],
      "verify": "vp test run apps/server/src/telemetry/AnalyticsService.test.ts packages/shared/src/otelEnvironment.test.ts"
    },
    {
      "id": "custom-ci-release-and-source-guard",
      "title": "双平台定制 CI、发布源守卫与功能地图同步检查",
      "purpose": "GitHub Actions 定制构建 macOS Desktop 与 Linux CLI、自动同步上游、防止下载源回退上游、强制功能地图与 diff 同步",
      "conflictPolicy": "keep-fork",
      "patterns": [
        ".github/workflows/build-custom-desktop.yml",
        ".github/workflows/build-custom-linux-cli.yml",
        ".github/workflows/ci.yml",
        ".github/workflows/fork-feature-map-check.yml",
        ".github/workflows/repair-release-latest.yml",
        ".github/workflows/retry-custom-release.yml",
        ".github/workflows/sync-upstream.yml",
        "apps/server/src/cli/update.ts",
        "apps/server/src/cli/update.test.ts",
        "apps/server/src/cloud/npmRelease.ts",
        "apps/server/src/cloud/npmRelease.test.ts",
        "apps/web/src/components/desktopUpdate.logic.ts",
        "apps/web/src/components/desktopUpdate.logic.test.ts",
        "apps/web/vite.config.ts",
        "docs/fork-feature-map.md",
        "packages/shared/src/cliRelease.ts",
        "packages/shared/src/cliRelease.test.ts",
        "scripts/check-fork-feature-map.mjs",
        "scripts/install.sh",
        "scripts/install.test.ts",
        "scripts/npm-launcher/t3.mjs",
        "scripts/release-source-guard.test.ts"
      ],
      "verify": "vp test run scripts/release-source-guard.test.ts && node scripts/check-fork-feature-map.mjs"
    },
    {
      "id": "local-acp-brand-icons",
      "title": "本地 ACP 动态品牌图标与多账号角标（三端）",
      "purpose": "按可执行命令与实例 ID 识别 codebuddy/doubao/gemini/grok-bot 等本地品牌，并在 Web/RN/Nitro 三端渲染图标与账号角标",
      "conflictPolicy": "merge-upstream-keep-fork",
      "patterns": [
        "apps/mobile-nitro/scripts/provider-icons.ts",
        "apps/mobile-nitro/src/features/home/ThreadListRow.tsx",
        "apps/mobile-nitro/src/features/home/ThreadRowLines.tsx",
        "apps/mobile-nitro/src/features/modelPicker/**",
        "apps/mobile-nitro/src/features/settings/ProvidersScreen.tsx",
        "apps/mobile-nitro/src/features/thread/Composer.tsx",
        "apps/mobile-nitro/src/features/thread/ComposerCommandMenu.tsx",
        "apps/mobile-nitro/src/features/thread/ProviderSubagentBar.tsx",
        "apps/mobile-nitro/src/features/thread/SubagentMeta.tsx",
        "apps/mobile-nitro/src/features/thread/ThreadHandoffRow.tsx",
        "apps/mobile/assets/provider-icons/**",
        "apps/mobile/src/components/ComposerModelControl.tsx",
        "apps/mobile/src/components/ProviderIcon.tsx",
        "apps/mobile/src/features/settings/ProviderAccount.tsx",
        "apps/mobile/src/features/settings/SettingsEnvironmentDetailRouteScreen.tsx",
        "apps/mobile/src/features/settings/SettingsProviderAccountsRouteScreen.tsx",
        "apps/mobile/src/features/settings/environment-maintenance.test.ts",
        "apps/mobile/src/features/threads/**",
        "apps/mobile/src/lib/modelOptions.ts",
        "apps/mobile/src/lib/modelOptions.test.ts",
        "apps/web/src/assets/provider-icons/**",
        "apps/web/src/components/CommandPaletteThreadItems.tsx",
        "apps/web/src/components/Sidebar.tsx",
        "apps/web/src/components/ThreadChipHoverCard.tsx",
        "apps/web/src/components/ThreadCommandSubtitle.tsx",
        "apps/web/src/components/chat/ComposerCommandMenu.tsx",
        "apps/web/src/components/chat/ModelListRow.tsx",
        "apps/web/src/components/chat/ModelMentionChip.tsx",
        "apps/web/src/components/chat/ModelPickerContent.tsx",
        "apps/web/src/components/chat/ModelPickerSidebar.tsx",
        "apps/web/src/components/chat/ProviderInstanceIcon.tsx",
        "apps/web/src/components/chat/ProviderModelPicker.tsx",
        "apps/web/src/components/chat/ProviderStartingIcon.tsx",
        "apps/web/src/components/chat/ProviderSubagentBar.tsx",
        "apps/web/src/components/chat/SubagentTooltipContent.tsx",
        "apps/web/src/components/chat/ThreadRelationshipIcon.tsx",
        "apps/web/src/components/chat/V2LifecycleRow.tsx",
        "apps/web/src/components/chat/composerModelMentions.ts",
        "apps/web/src/components/onboarding/WelcomePage.tsx",
        "apps/web/src/components/settings/AcpRegistryIcon.tsx",
        "apps/web/src/components/settings/ProviderInstanceDetail.tsx",
        "apps/web/src/components/settings/ProviderInstanceParts.tsx",
        "apps/web/src/components/settings/ProviderInstanceRow.tsx",
        "apps/web/src/components/settings/ProviderSettingsPanel.tsx",
        "apps/web/src/components/sidebar/SidebarThreadRow.tsx",
        "apps/web/src/components/workflows/WorkflowRunFeed.tsx",
        "apps/web/src/providerInstances.ts",
        "apps/web/src/providerInstances.test.ts",
        "packages/client-runtime/src/providersMatrix.ts",
        "packages/client-runtime/src/state/providerInstanceDisplay.ts",
        "packages/client-runtime/src/state/threadListEnvironments.ts",
        "packages/client-runtime/src/state/threadProviderInstance.ts",
        "packages/contracts/src/acpRegistry.ts",
        "packages/contracts/src/acpRegistry.test.ts",
        "packages/provider-acp-registry/**"
      ],
      "verify": "vp test run packages/contracts/src/acpRegistry.test.ts packages/provider-acp-registry/src/server/driver.test.ts apps/web/src/providerInstances.test.ts"
    },
    {
      "id": "antigravity-account-and-quota",
      "title": "Antigravity（AGY）账号识别与受控额度探针",
      "purpose": "使用官方 CLI 自管凭据与 usage --json 探测额度，合并并发请求、超时强杀子进程、支持无凭据文件识别账号",
      "conflictPolicy": "merge-upstream-keep-fork",
      "patterns": [
        "apps/server/src/orchestration-v2/ProviderEventIngestor.ts",
        "apps/server/src/orchestration-v2/ProviderEventIngestor.test.ts",
        "apps/server/src/provider/AntigravityProvider.ts",
        "apps/server/src/provider/AntigravityProvider.test.ts",
        "apps/server/src/provider/Drivers/AntigravityDriver.ts",
        "apps/server/src/provider/Drivers/AntigravityDriver.test.ts",
        "apps/server/src/provider/antigravityAccountIdentity.ts",
        "apps/server/src/provider/antigravityAccountIdentity.test.ts",
        "apps/server/src/provider/antigravityAuthSupport.ts",
        "apps/server/src/provider/antigravityAuthSupport.test.ts",
        "apps/server/src/provider/antigravityUsageLimits.ts",
        "apps/server/src/provider/antigravityUsageLimits.test.ts",
        "docs/user/providers-antigravity.md"
      ],
      "verify": "vp test run apps/server/src/provider/AntigravityProvider.test.ts apps/server/src/provider/antigravityUsageLimits.test.ts apps/server/src/provider/antigravityAccountIdentity.test.ts"
    },
    {
      "id": "harmony-private-push-replica",
      "title": "鸿蒙私有远程推送活动副本与设备配对注册",
      "purpose": "将完整 agent 活动状态转发到私有推送副本并支持鸿蒙配对设备注册",
      "conflictPolicy": "keep-fork",
      "patterns": [
        "apps/server/src/auth/EnvironmentAuth.ts",
        "apps/server/src/auth/EnvironmentAuth.test.ts",
        "apps/server/src/cloud/http.ts",
        "apps/server/src/cloud/relayTracing.test.ts",
        "apps/server/src/relay/AgentAwarenessRelay.ts",
        "apps/server/src/relay/AgentAwarenessRelay.test.ts",
        "apps/server/src/relay/AgentAwarenessReplica.ts",
        "apps/server/src/relay/AgentAwarenessReplica.test.ts",
        "apps/server/src/relay/PrivateHarmonyActivitySink.ts",
        "apps/server/src/relay/PrivateHarmonyActivitySink.test.ts",
        "apps/server/src/relay/PrivateHarmonyMac.ts",
        "apps/server/src/relay/PrivateHarmonySourceDevice.ts",
        "apps/server/src/relay/PrivateHarmonySourceDevice.test.ts",
        "docs/user/remote-access.md"
      ],
      "verify": "vp test run apps/server/src/relay/AgentAwarenessRelay.test.ts apps/server/src/relay/PrivateHarmonyActivitySink.test.ts apps/server/src/auth/EnvironmentAuth.test.ts"
    },
    {
      "id": "usage-limits-ui-and-silent-errors",
      "title": "额度读取失败静默降级与三端 Usage UI / i18n",
      "purpose": "额度读取失败不再作为用户通知弹出，并统一三端 Usage 展示、格式化与文案翻译",
      "conflictPolicy": "merge-upstream-keep-fork",
      "patterns": [
        "apps/mobile-nitro/src/features/thread/ComposerUsageLimits.tsx",
        "apps/mobile/src/features/usage/**",
        "apps/mobile/src/i18n/translations/*.json",
        "apps/server/src/usage/UsageService.ts",
        "apps/server/src/usage/UsageService.test.ts",
        "apps/web/src/components/chat/ComposerUsageLimits.tsx",
        "apps/web/src/components/chat/ThreadDetailsUsage.tsx",
        "apps/web/src/components/usage/**",
        "apps/web/src/i18n/translations/*.json",
        "packages/shared/src/usageFormat.ts",
        "packages/shared/src/usageFormat.test.ts",
        "packages/shared/src/usageLimits.ts",
        "packages/shared/src/usageLimits.test.ts",
        "packages/shared/src/usageLimitsCopy.ts",
        "packages/shared/src/usageLimitsCopy.test.ts"
      ],
      "verify": "vp test run apps/server/src/usage/UsageService.test.ts packages/shared/src/usageLimits.test.ts packages/shared/src/usageLimitsCopy.test.ts"
    },
    {
      "id": "provider-runtime-and-acp-tweaks",
      "title": "Codex / ACP / 认证壳与共享契约微调",
      "purpose": "Codex T3 工具注册与审批共享、ACP steer 拒绝处理、ProviderRegistry 与相关契约/主题/快捷键适配",
      "conflictPolicy": "evaluate-with-upstream",
      "patterns": [
        "apps/server/src/provider/CodexProvider.ts",
        "apps/server/src/provider/ProviderRegistry.ts",
        "apps/server/src/provider/ProviderRegistry.test.ts",
        "apps/web/src/components/clerk/BrowserManagedAuthShell.tsx",
        "apps/web/src/components/clerk/ElectronManagedAuthShell.tsx",
        "apps/web/src/components/settings/KeybindingsSettings.logic.ts",
        "knip.jsonc",
        "packages/contracts/src/environmentHttp.ts",
        "packages/contracts/src/keybindings.ts",
        "packages/contracts/src/server.ts",
        "packages/provider-acp/**",
        "packages/provider-core/src/server/snapshot.ts",
        "packages/shared/src/themePalettes.ts"
      ],
      "verify": "vp test run apps/server/src/provider/ProviderRegistry.test.ts packages/provider-acp/src/server/steerDeclined.test.ts"
    }
  ]
}
```
