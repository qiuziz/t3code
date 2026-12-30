"use strict";

/**
 * Audited apps/mobile/src files whose Platform.OS / Platform.select checks should
 * take the iOS parity branch on Harmony (single shared RN codebase, zero edits to
 * apps/mobile/). Full audit & explicit exclusion list:
 *   harmony/docs/platform-branch-audit-0.2.29.md
 */
const IOS_PARITY_PLATFORM_FILES = new Set([
  // P1: Notifications & Agent Awareness
  "apps/mobile/src/features/settings/SettingsNotificationsRouteScreen.tsx",
  "apps/mobile/src/features/agent-awareness/notificationPermissions.ts",

  // P2: Home / PRs / Issues / Threads layout, insets, pull-to-refresh, share & sheets
  "apps/mobile/src/features/home/HomeScreen.tsx",
  "apps/mobile/src/features/home/RecentSearchList.tsx",
  "apps/mobile/src/features/home/ThreadUndoNotice.tsx",
  "apps/mobile/src/features/pull-requests/PullRequestsScreen.tsx",
  "apps/mobile/src/features/pull-requests/PullRequestRouteScreen.tsx",
  "apps/mobile/src/features/pull-requests/PullRequestFilterSearchScreen.tsx",
  "apps/mobile/src/features/pull-requests/PullRequestLabelsScreen.tsx",
  "apps/mobile/src/features/pull-requests/pullRequestLink.ts",
  "apps/mobile/src/features/issues/IssuesScreen.tsx",
  "apps/mobile/src/features/issues/IssueRouteScreen.tsx",
  "apps/mobile/src/features/issues/IssueCandidatesSheet.tsx",
  "apps/mobile/src/features/threads/ThreadRouteScreen.tsx",
  "apps/mobile/src/features/threads/ThreadGuestShareSheet.tsx",
  "apps/mobile/src/features/threads/ThreadWorkspaceSheet.tsx",
  "apps/mobile/src/features/threads/ThreadHandoffSheet.tsx",
  "apps/mobile/src/features/threads/ThreadListSelectionBar.tsx",
  "apps/mobile/src/features/threads/ThreadNavigationSidebar.tsx",
  "apps/mobile/src/features/threads/NewTaskDraftScreen.tsx",
  "apps/mobile/src/features/threads/NewTaskContextPickerScreens.tsx",
  "apps/mobile/src/features/threads/useFileChipShare.ts",

  // P2: Settings, Pickers, Archive, Browser chrome, UI primitives
  "apps/mobile/src/features/settings/SettingsRouteScreen.tsx",
  "apps/mobile/src/features/settings/ThreadSettingsSections.tsx",
  "apps/mobile/src/features/settings/ScheduledTaskPickerScreens.tsx",
  "apps/mobile/src/features/settings/SettingsTextGeneratorModelsRouteScreen.tsx",
  "apps/mobile/src/features/settings/SettingsVoiceModelsRouteScreen.tsx",
  "apps/mobile/src/features/settings/access/PairingLinkDetails.tsx",
  "apps/mobile/src/features/archive/ArchivedThreadsScreen.tsx",
  "apps/mobile/src/features/browser/BrowserBar.tsx",
  "apps/mobile/src/features/browser/TunnelWebView.tsx",
  "apps/mobile/src/components/ui/Toast.tsx",
  "apps/mobile/src/components/ui/ScreenScrollView.tsx",
  "apps/mobile/src/components/ui/SheetScrollView.tsx",
  "apps/mobile/src/components/ui/SheetFormScrollView.tsx",
  "apps/mobile/src/components/ui/CameraPanel.tsx",
  "apps/mobile/src/components/ui/Notice.tsx",
  "apps/mobile/src/components/ui/RowPressable.tsx",
  "apps/mobile/src/components/CompactBrandTitle.tsx",
  "apps/mobile/src/components/AssistantCitationSheet.tsx",
  "apps/mobile/src/lib/saveToMediaLibrary.ts",
]);

module.exports = { IOS_PARITY_PLATFORM_FILES };
