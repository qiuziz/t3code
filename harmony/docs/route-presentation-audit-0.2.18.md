# T3 Code Harmony 0.2.18 — Route & Presentation Static Audit

- **Source audited**: `apps/mobile/src/Stack.tsx` (124 routes), `apps/mobile/src/features/layout/route-options.ts`, `harmony/entry/src/main/ets/originalLegacyEnvelope/LegacyEnvelopePolicy.ts`, `harmony/entry/src/main/ets/originalLegacyEnvelope/OriginalLegacyEnvelope.ets`, `harmony/entry/src/main/ets/originalCompactStack/OriginalCompactStackHost.ets`.
- **Distribution**: 82 `card (push)`, 31 `formSheet`, 9 `fullScreenModal`, 2 `modal` (total **124**).

## Presentation Support Matrix (Harmony Envelope)

| iOS `stackPresentation`     | `LegacyEnvelopePolicy` (`RNSScreen`)    | `OriginalLegacyEnvelope` (`RNSModalScreen`)                                                                                                                                                                     | 0.2.18 Status |
| --------------------------- | --------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------- |
| `push` (`card`)             | Supported (ArkUI `Navigation` stack)    | N/A                                                                                                                                                                                                             | Aligned       |
| `formSheet`                 | Supported                               | Supported — **fixed in 0.2.18** to honor `sheetAllowedDetents` (`detent: "full"` -> `100%`, numeric detent -> `45%..95%`) and `Color.Transparent` outer sheet container (no light `#FFF7F7F7` rim in dark mode) | Aligned       |
| `pageSheet` / `modal`       | Supported                               | Supported (overlay sheet)                                                                                                                                                                                       | Aligned       |
| `fullScreenModal`           | Supported                               | Supported (`100%` full-screen overlay)                                                                                                                                                                          | Aligned       |
| `containedModal`            | Supported                               | **Fixed in 0.2.18** (`isFullScreen: true`)                                                                                                                                                                      | Aligned       |
| `transparentModal`          | Supported (`NavDestinationMode.DIALOG`) | **Fixed in 0.2.18** (`isTransparent: true`, `isFullScreen: true`, `Color.Transparent`)                                                                                                                          | Aligned       |
| `containedTransparentModal` | Supported (`NavDestinationMode.DIALOG`) | **Fixed in 0.2.18** (`isTransparent: true`, `isFullScreen: true`, `Color.Transparent`)                                                                                                                          | Aligned       |

## Complete Route Inventory (124 Routes in `apps/mobile/src/Stack.tsx`)

|   # | Route                              | Line | Screen                                        | Helper                          | iOS Presentation  | Detent | Harmony Status                        |
| --: | ---------------------------------- | ---: | --------------------------------------------- | ------------------------------- | ----------------- | ------ | ------------------------------------- |
|   1 | `Settings`                         |  283 | `SettingsRouteScreen`                         | pageRoute                       | `card (push)`     | -      | Aligned                               |
|   2 | `SettingsEnvironments`             |  291 | `SettingsEnvironmentsRouteScreen`             | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   3 | `SettingsEnvironmentDetail`        |  296 | `SettingsEnvironmentDetailRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   4 | `SettingsAccess`                   |  301 | `SettingsAccessRouteScreen`                   | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   5 | `SettingsAccessClient`             |  306 | `SettingsAccessClientRouteScreen`             | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   6 | `SettingsAccessPermissions`        |  310 | `SettingsAccessPermissionsRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   7 | `SettingsPairingLink`              |  314 | `SettingsPairingLinkRouteScreen`              | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   8 | `SettingsEnvironmentNewThreads`    |  319 | `SettingsThreadsRouteScreen`                  | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|   9 | `SettingsEnvironmentSourceControl` |  324 | `SettingsEnvironmentSourceControlRouteScreen` | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  10 | `SettingsSourceControlProvider`    |  329 | `SettingsSourceControlProviderRouteScreen`    | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  11 | `SettingsIssueTracker`             |  333 | `SettingsIssueTrackerRouteScreen`             | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  12 | `SettingsEnvironmentAgentBehavior` |  337 | `SettingsThreadsRouteScreen`                  | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  13 | `SettingsWorktrees`                |  342 | `SettingsWorktreesRouteScreen`                | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  14 | `SettingsLabs`                     |  347 | `SettingsLabsRouteScreen`                     | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  15 | `SettingsProviderAccounts`         |  352 | `SettingsProviderAccountsRouteScreen`         | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  16 | `SettingsProviderEnvironments`     |  357 | `SettingsProviderEnvironmentsRouteScreen`     | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  17 | `SettingsTextGenerator`            |  361 | `SettingsTextGeneratorRouteScreen`            | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  18 | `SettingsUsageSource`              |  365 | `SettingsUsageSourceRouteScreen`              | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  19 | `SettingsProviderSessions`         |  369 | `SettingsProviderSessionsRouteScreen`         | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  20 | `SettingsProvider`                 |  373 | `SettingsProviderRouteScreen`                 | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  21 | `SettingsProviderModels`           |  377 | `SettingsProviderModelsRouteScreen`           | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  22 | `SettingsEnvironmentMaintenance`   |  381 | `SettingsEnvironmentMaintenanceRouteScreen`   | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  23 | `SettingsNotifications`            |  386 | `SettingsNotificationsRouteScreen`            | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  24 | `SettingsThreads`                  |  391 | `SettingsThreadsRouteScreen`                  | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  25 | `SettingsAbout`                    |  396 | `SettingsAboutRouteScreen`                    | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  26 | `SettingsEnvironmentNew`           |  401 | `ConnectionsNewRouteScreen`                   | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  27 | `SettingsArchive`                  |  406 | `ArchivedThreadsRouteScreen`                  | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  28 | `SettingsNavigation`               |  411 | `SettingsNavigationRouteScreen`               | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  29 | `SettingsThreadRows`               |  416 | `SettingsThreadRowsRouteScreen`               | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  30 | `SettingsAppearance`               |  421 | `SettingsAppearanceRouteScreen`               | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  31 | `SettingsProjectGrouping`          |  426 | `SettingsProjectGroupingRouteScreen`          | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  32 | `SettingsOrganization`             |  431 | `SettingsProjectGroupingRouteScreen`          | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  33 | `SettingsLanguage`                 |  436 | `SettingsLanguageRouteScreen`                 | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  34 | `SettingsProjectOverview`          |  441 | `SettingsProjectOverviewRouteScreen`          | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  35 | `SettingsKeyboard`                 |  446 | `SettingsKeyboardRouteScreen`                 | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  36 | `SettingsVoice`                    |  451 | `SettingsVoiceRouteScreen`                    | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  37 | `SettingsVoiceAdvanced`            |  456 | `SettingsVoiceAdvancedRouteScreen`            | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  38 | `SettingsTextGeneratorModels`      |  461 | `SettingsTextGeneratorModelsRouteScreen`      | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  39 | `SettingsVoiceModels`              |  465 | `SettingsVoiceModelsRouteScreen`              | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  40 | `SettingsFollowUp`                 |  469 | `SettingsFollowUpRouteScreen`                 | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  41 | `SettingsTools`                    |  474 | `SettingsToolsRouteScreen`                    | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  42 | `SettingsToolsServer`              |  479 | `SettingsToolsServerRouteScreen`              | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  43 | `SettingsScheduledTasks`           |  483 | `SettingsScheduledTasksRouteScreen`           | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  44 | `SettingsScheduledTaskNew`         |  491 | `SettingsScheduledTaskNewRouteScreen`         | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  45 | `SettingsScheduledTaskEdit`        |  496 | `SettingsScheduledTaskEditRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  46 | `SettingsScheduledTaskBranch`      |  500 | `ScheduledTaskBranchPickerRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  47 | `SettingsScheduledTaskThread`      |  504 | `ScheduledTaskThreadPickerRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  48 | `SettingsScheduledTaskModel`       |  508 | `ScheduledTaskModelPickerRouteScreen`         | custom                          | `card (push)`     | -      | Aligned                               |
|  49 | `SettingsClientStorage`            |  512 | `SettingsClientStorageRouteScreen`            | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  50 | `SettingsDiagnostics`              |  517 | `SettingsDiagnosticsRouteScreen`              | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  51 | `SettingsUsageAccount`             |  524 | `UsageLimitAccountScreen`                     | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  52 | `SettingsOpenSourceLicenses`       |  528 | `SettingsOpenSourceLicensesRouteScreen`       | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  53 | `SettingsOpenSourceLicense`        |  533 | `SettingsOpenSourceLicenseRouteScreen`        | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  54 | `SettingsUsage`                    |  538 | `UsageRouteScreen`                            | settingsPage (pageRoute)        | `card (push)`     | -      | Aligned                               |
|  55 | `SettingsAuth`                     |  543 | `AccountRouteScreen`                          | inline                          | `modal`           | -      | Aligned                               |
|  56 | `SettingsWaitlist`                 |  548 | `AccountRouteScreen`                          | inline                          | `modal`           | -      | Aligned                               |
|  57 | `ComponentCatalog`                 |  679 | `ComponentCatalogScreen`                      | custom                          | `card (push)`     | -      | Aligned                               |
|  58 | `Home`                             |  685 | `WorkspaceRootScreen`                         | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  59 | `PullRequest`                      |  699 | `PullRequestRouteScreen`                      | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  60 | `PullRequestGuideStop`             |  707 | `PullRequestGuideStopScreen`                  | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  61 | `PullRequestFile`                  |  711 | `PullRequestFileRouteScreen`                  | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  62 | `PullRequestFiles`                 |  715 | `PullRequestFilesSheet`                       | sheetRoute                      | `formSheet`       | 0.6    | Aligned (0.2.18 detent + dark bg fix) |
|  63 | `PullRequestReviewers`             |  719 | `PullRequestReviewersScreen`                  | sheetRoute                      | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  64 | `PullRequestLabels`                |  723 | `PullRequestLabelsScreen`                     | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  65 | `PullRequestFilterSearch`          |  727 | `PullRequestFilterSearchScreen`               | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  66 | `PullRequestDiscussion`            |  731 | `PullRequestDiscussionScreen`                 | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  67 | `PullRequestInlineComment`         |  735 | `PullRequestInlineCommentScreen`              | sheetRoute                      | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  68 | `PullRequestReview`                |  739 | `PullRequestReviewSheet`                      | sheetRoute                      | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  69 | `PullRequestEdit`                  |  743 | `PullRequestEditScreen`                       | sheetRoute                      | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  70 | `Issue`                            |  747 | `IssueRouteScreen`                            | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  71 | `IssueEdit`                        |  752 | `IssueEditScreen`                             | sheetRoute                      | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  72 | `IssueLabels`                      |  756 | `IssueLabelsScreen`                           | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  73 | `IssueAssignees`                   |  760 | `IssueAssigneesScreen`                        | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  74 | `IssueFilterSearch`                |  764 | `IssueFilterSearchScreen`                     | SEARCH_SHEET_ROUTE (sheetRoute) | `formSheet`       | 0.75   | Aligned (0.2.18 detent + dark bg fix) |
|  75 | `Thread`                           |  768 | `ThreadRouteScreen`                           | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  76 | `NewTaskProject`                   |  773 | `NewTaskRouteScreen`                          | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  77 | `NewTaskEnvironment`               |  778 | `NewTaskEnvironmentPickerRouteScreen`         | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  78 | `NewTaskBranch`                    |  783 | `NewTaskBranchPickerRouteScreen`              | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  79 | `NewTaskRepositories`              |  788 | `NewTaskRepositoriesPickerRouteScreen`        | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  80 | `AddProject`                       |  793 | `AddProjectSourceRoute`                       | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  81 | `AddProjectRepository`             |  799 | `AddProjectRepositoryRoute`                   | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  82 | `AddProjectDestination`            |  804 | `AddProjectDestinationRoute`                  | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  83 | `AddProjectLocal`                  |  809 | `AddProjectLocalRoute`                        | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  84 | `AddProjectNew`                    |  814 | `AddProjectNewRoute`                          | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  85 | `NewTaskFiles`                     |  819 | `ThreadFilesTreeScreen`                       | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  86 | `NewTaskFile`                      |  824 | `ThreadFileScreen`                            | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  87 | `NewTaskAttachment`                |  829 | `AttachmentFileScreen`                        | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  88 | `NewTaskThreadSettings`            |  834 | `NewTaskThreadSettingsRouteScreen`            | custom                          | `card (push)`     | -      | Aligned                               |
|  89 | `ThreadTerminal`                   |  839 | `ThreadTerminalRouteScreen`                   | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  90 | `ThreadInspectorFullscreen`        |  844 | `createNativeStackScreen`                     | modalRoute                      | `fullScreenModal` | -      | Aligned                               |
|  91 | `ThreadDevicePreview`              |  848 | `DevicePreviewRouteScreen`                    | immersiveRoute                  | `fullScreenModal` | -      | Aligned                               |
|  92 | `ThreadBrowserPreview`             |  853 | `BrowserPreviewRouteScreen`                   | immersiveRoute                  | `fullScreenModal` | -      | Aligned                               |
|  93 | `ThreadLocalPreview`               |  858 | `LocalPreviewRouteScreen`                     | immersiveRoute                  | `fullScreenModal` | -      | Aligned                               |
|  94 | `ThreadReview`                     |  863 | `ReviewSheet`                                 | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  95 | `ThreadReviewComment`              |  868 | `ReviewCommentComposerSheet`                  | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
|  96 | `ThreadFiles`                      |  873 | `ThreadFilesTreeScreen`                       | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  97 | `ThreadFile`                       |  878 | `ThreadFileScreen`                            | pageRoute                       | `card (push)`     | -      | Aligned                               |
|  98 | `ThreadMcpApp`                     |  883 | `McpAppFullscreenScreen`                      | modalRoute                      | `fullScreenModal` | -      | Aligned                               |
|  99 | `ThreadAttachment`                 |  888 | `AttachmentFileScreen`                        | pageRoute                       | `card (push)`     | -      | Aligned                               |
| 100 | `ThreadSettingsSheet`              |  893 | `ExistingThreadSettingsRouteScreen`           | custom                          | `card (push)`     | -      | Aligned                               |
| 101 | `ThreadQueue`                      |  897 | `ThreadQueueSheet`                            | sheetRoute                      | `formSheet`       | 0.65   | Aligned (0.2.18 detent + dark bg fix) |
| 102 | `WorkflowRun`                      |  901 | `WorkflowRunRouteScreen`                      | pageRoute                       | `card (push)`     | -      | Aligned                               |
| 103 | `WorkflowStep`                     |  906 | `WorkflowStepSheet`                           | sheetRoute                      | `formSheet`       | 0.6    | Aligned (0.2.18 detent + dark bg fix) |
| 104 | `ThreadBackgroundWork`             |  910 | `ThreadBackgroundWorkSheet`                   | sheetRoute                      | `formSheet`       | 0.82   | Aligned (0.2.18 detent + dark bg fix) |
| 105 | `ThreadGroupEdit`                  |  914 | `ThreadGroupEditSheet`                        | sheetRoute                      | `formSheet`       | 0.82   | Aligned (0.2.18 detent + dark bg fix) |
| 106 | `ThreadAgents`                     |  918 | `ThreadAgentsSheet`                           | sheetRoute                      | `formSheet`       | 0.5    | Aligned (0.2.18 detent + dark bg fix) |
| 107 | `LinkedThread`                     |  922 | `LinkedThreadSheet`                           | sheetRoute                      | `formSheet`       | 0.9    | Aligned (0.2.18 detent + dark bg fix) |
| 108 | `LinkedThreadFullscreen`           |  927 | `createNativeStackScreen`                     | modalRoute                      | `fullScreenModal` | -      | Aligned                               |
| 109 | `ThreadGuestShare`                 |  931 | `ThreadGuestShareSheet`                       | sheetRoute                      | `formSheet`       | 0.5    | Aligned (0.2.18 detent + dark bg fix) |
| 110 | `ThreadWorkspaceFolder`            |  935 | `ThreadWorkspaceFolderRoute`                  | pageRoute                       | `card (push)`     | -      | Aligned                               |
| 111 | `ThreadWorkspace`                  |  939 | `ThreadWorkspaceSheet`                        | sheetRoute                      | `formSheet`       | 0.62   | Aligned (0.2.18 detent + dark bg fix) |
| 112 | `ThreadHandoff`                    |  943 | `ThreadHandoffSheet`                          | sheetRoute                      | `formSheet`       | 0.5    | Aligned (0.2.18 detent + dark bg fix) |
| 113 | `GitOverview`                      |  947 | `GitOverviewSheet`                            | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
| 114 | `ThreadPullRequests`               |  952 | `ThreadPullRequestsSheet`                     | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
| 115 | `GitCommit`                        |  957 | `GitCommitSheet`                              | sheetRoute                      | `formSheet`       | 0.8    | Aligned (0.2.18 detent + dark bg fix) |
| 116 | `GitBranches`                      |  962 | `GitBranchesSheet`                            | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
| 117 | `GitConfirm`                       |  967 | `GitConfirmSheet`                             | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
| 118 | `SettingsLegal`                    |  973 | `SettingsLegalRouteScreen`                    | modalRoute                      | `fullScreenModal` | -      | Aligned                               |
| 119 | `Wrapped`                          |  978 | `WrappedRouteScreen`                          | modalRoute                      | `fullScreenModal` | -      | Aligned                               |
| 120 | `Welcome`                          |  983 | `WelcomeRouteScreen`                          | immersiveRoute                  | `fullScreenModal` | -      | Aligned                               |
| 121 | `ConnectOnboarding`                |  990 | `ConnectOnboardingRouteScreen`                | sheetRoute                      | `formSheet`       | 0.6    | Aligned (0.2.18 detent + dark bg fix) |
| 122 | `Connections`                      |  999 | `ConnectionsRouteScreen`                      | sheetRoute                      | `formSheet`       | 0.55   | Aligned (0.2.18 detent + dark bg fix) |
| 123 | `ConnectionsNew`                   | 1004 | `ConnectionsNewRouteScreen`                   | sheetRoute                      | `formSheet`       | "full" | Aligned (0.2.18 full-detent fix)      |
| 124 | `NotFound`                         | 1012 | `NotFoundScreen`                              | custom                          | `card (push)`     | -      | Aligned                               |
