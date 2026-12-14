import { http } from '@kit.NetworkKit';
import { TestUpdateMetadata, readTestUpdateMetadata } from '../model/TestUpdateMetadata';
import { WORKSPACE_NAVIGATION_PREFS_KEY, WORKSPACE_NAVIGATION_DEFAULTS,
  readWorkspaceNavigationPrefs, resolveWorkspaceStartTab, moveWorkspaceNavigationTab,
  setWorkspaceNavigationTabVisible } from './components/WorkspaceNavigationPrefs';
import { ScheduledTaskEditBase, scheduledTaskEditPayload } from '../model/ScheduledTaskEdit';
import { APP_DISPLAY_LANGUAGE_KEY, AppDisplayLanguage, appText } from '../model/AppLanguage';
import { AppLanguageSettings } from './components/AppLanguageSettings';
/**
 * Native Settings entry for the HarmonyOS client.
 *
 * The grouped list mirrors apps/mobile/src/features/settings/SettingsRouteScreen.tsx; each
 * row is backed by a real capability of this client:
 *   - Environments: the paired environment from PairingAuth / CredentialStore.
 *   - Providers:  server.getConfig provider catalog, refreshable via server.refreshProviders.
 *   - Threads:    server.getSettings, written back through server.updateSettings.
 *   - Appearance / Chat: on-device preferences in AppStorage, mirrored through callbacks.
 *   - Projects:   projects from the shell snapshot, read-only.
 *   - Voice:      the on-device Core Speech Kit dictation facts.
 *   - About / Archive: client version, environment descriptor, archived-thread entry.
 *
 * Mount contract (the workspace owner supplies these):
 *   SettingsView({
 *     client: this.webSocket !== null ? this.webSocket.client : null,
 *     serverUrl: this.environmentLabel(),
 *     environmentId: this.activeEnv !== null ? this.activeEnv.environmentId : '',
 *     credentialExpiresAtMs: this.activeEnv !== null ? this.activeEnv.expiresAtMs : 0,
 *     phase: this.phase,
 *     projects: this.threadStore !== null ? this.threadStore.projects() : [],
 *     archivedCount: this.archivedCount(),
 *     onOpenArchive: () => this.openArchive(),
 *     onFollowUpBehaviorChange: (mode) => this.applyFollowUpBehavior(mode),
 *     onUsesLargeControlsChange: (large) => this.applyUsesLargeControls(large),
 *     onSwitchConnection: () => this.handleSwitchConnection(),
 *     registerBackHandler: (handler) => { this.settingsBackHandler = handler; },
 *   })
 */

import { WorkflowsReadView } from './WorkflowsReadView';
import { bundleManager } from '@kit.AbilityKit';
import { ProjectLicenseView } from './components/ProjectLicenseView';
import { WorktreeInventoryView } from './components/WorktreeInventoryView';
import { RpcClient } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import { ProjectSummary } from '../state/ThreadStore';
import { ServerSettingsPatch, SettingsStore } from '../state/SettingsStore';
import { ScheduledTaskView, ScheduledTasksStore } from '../state/ScheduledTasksStore';
import { formatRelativeTimeLabel } from './components/ThreadListModel';
import { formatErrorMessage } from '../model/ViewModels';
import { VOICE_RECORDING_LIMIT_SECONDS } from '../voice/VoiceInputTypes';
import {
  getCachedPushRegistrationSnapshot,
  promptEnableNotification,
  NotificationPermissionResult,
} from '../push/PushRegistration';
import { publishLocalPushNotification } from '../push/PushLocalNotifier';
import { pasteboard } from '@kit.BasicServicesKit';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import { EnvironmentRowState } from './SettingsModel';
import {
  SettingsActionRow,
  SettingsChoiceOption,
  SettingsChoiceRow,
  SettingsGroupRow,
  SettingsInfoRow,
  SettingsSectionTitle,
  SettingsTheme,
  SettingsToggleRow,
  SettingsValueRow,
} from './components/SettingsComponents';
import {
  applyApplicationColorMode,
  bumpAppearanceEpoch,
  DARK_THEME_ID_KEY,
  LIGHT_THEME_ID_KEY,
  MOBILE_THEME_OPTIONS,
  normalizeMobileThemeId,
  persistColorScheme,
  persistThemeAccent,
  persistThemeForAppearance,
  persistThemeForBothAppearances,
  readStoredColorScheme,
  readStoredThemeAccent,
  THEME_ACCENT_OPTIONS,
  ThemeAccentId,
  ThemeAccentOption,
  themePreviewPalette,
} from './components/AppearancePrefs';
import { common } from '@kit.AbilityKit';
import { IosColorScheme, MobileThemeId, MobileThemePalette } from './components/IosTheme';
import {
  SettingsProviderItem,
  SettingsSnapshot,
  SettingsValues,
  SettingsData,
  parseSettingsValues,
} from './SettingsData';
import { SavedEnvironmentSummary,
  SettingsListRow,
  SettingsSectionView,
  SettingsRowValues,
  buildSettingsSections,
  filterSettingsSections,
  formatAutoSettleChoiceLabel,
  formatConnectionPhaseLabel,
  formatCredentialExpiryLabel,
  formatFollowUpBehaviorLabel,
  findSavedEnvironmentDetail,
  formatHostLabel,
  savedEnvironmentDisplayHost,
  savedEnvironmentDisplayName,
  formatRuntimeModeLabel,
  formatStreamingChoiceLabel,
  formatThreadEnvModeLabel,
  formatWorktreeSubmodulesLabel,
} from './SettingsModel';

const TEST_UPDATES_PAGE: string = 'https://hap.qiuz.site/';
const UPDATE_REQUEST_TIMEOUT_MS: number = 8000;

const METHOD_REFRESH_PROVIDERS: string = 'server.refreshProviders';
const FOLLOW_UP_BEHAVIOR_KEY: string = 't3FollowUpBehavior';
const LARGE_CONTROLS_KEY: string = 't3UsesLargeControls';

/** contracts/settings.ts ResponseStreamingMode: exactly these two literals. */
const STREAMING_OPTIONS: SettingsChoiceOption[] = [
  { id: 'paragraph', label: 'Paragraph' },
  { id: 'turn', label: 'Whole turn' },
];

const AUTO_SETTLE_OPTIONS: SettingsChoiceOption[] = [
  { id: 'off', label: 'Off' },
  { id: '1', label: '1 day' },
  { id: '3', label: '3 days' },
  { id: '7', label: '7 days' },
  { id: '14', label: '14 days' },
  { id: '30', label: '30 days' },
];

const RUNTIME_MODE_OPTIONS: SettingsChoiceOption[] = [
  { id: 'approval-required', label: 'Supervised' },
  { id: 'auto-accept-edits', label: 'Auto-accept edits' },
  { id: 'auto', label: 'Auto' },
  { id: 'full-access', label: 'Full access' },
];

// contracts/settings.ts ClientSettings.followUpBehavior: "queue" or "steer".
const FOLLOW_UP_OPTIONS: SettingsChoiceOption[] = [
  { id: 'queue', label: 'Queue after active' },
  { id: 'steer', label: 'Steer active turn' },
];

const THREAD_ENV_MODE_OPTIONS: SettingsChoiceOption[] = [
  { id: 'inherit', label: 'Default (inherit)' },
  { id: 'local', label: 'Local workspace' },
  { id: 'worktree', label: 'New worktree' },
];

const WORKTREE_SUBMODULES_OPTIONS: SettingsChoiceOption[] = [
  { id: 'inherit', label: 'Default (inherit)' },
  { id: 'recursive', label: 'Recursive' },
  { id: 'top-level', label: 'Top-level only' },
  { id: 'none', label: 'None' },
];

interface SettingsDetailRow {
  label: string;
  value: string;
  subtitle: string;
}

function detailRow(label: string, value: string, subtitle: string = ''): SettingsDetailRow {
  return { label: label, value: value, subtitle: subtitle };
}

function readAppVersion(): string {
  try {
    const info: bundleManager.BundleInfo =
      bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return info.versionName;
  } catch (_caught) {
    return '';
  }
}

function readFollowUpBehavior(): string {
  const stored: string | undefined = AppStorage.get<string>(FOLLOW_UP_BEHAVIOR_KEY);
  return stored === 'steer' ? 'steer' : 'queue';
}

@Component
export struct SettingsView {
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) appLocale: AppDisplayLanguage = 'en';
  /**
   * The connected RPC client. Not a @Prop: class instances passed at construction stay
   * stable across renders; the workspace owner recreates SettingsView on reconnect.
   */
  client: RpcClient | null = null;
  verifyScheduledTaskWrite: (owner: string, expectedClient: RpcClient) => Promise<boolean> =
    async (_owner: string, _expectedClient: RpcClient): Promise<boolean> => false;
  @StorageLink('t3AppForeground') foreground: boolean = true;
  @State scheduledEditBase: ScheduledTaskEditBase | null = null;
  @State scheduledEditTitle: string = '';
  @State scheduledEditMinutes: string = '';
  @State scheduledEditReview: boolean = false;
  @State scheduledEditBusy: boolean = false;
  @State scheduledEditError: string = '';
  private scheduledEditVersion: number = 0;
  private scheduledEditProjectRoot: string = '';
  private mountedForTaskEdit: boolean = false;

  @Prop serverUrl: string = '';
  @Prop environmentId: string = '';
  @Prop credentialExpiresAtMs: number = 0;
  @Prop phase: string = 'idle';
  @Prop @Watch('onProjectsChanged') projects: ProjectSummary[] = [];
  /** Archived threads the workspace owner knows about; shown on the Archive row. */
  @Prop @Watch('onProjectsChanged') archivedCount: number = 0;
  @Prop savedEnvironments: SavedEnvironmentSummary[] = [];
  @Prop liveEnvironmentRows: EnvironmentRowState[] = [];
  @Prop pushStatusLabel: string = '';

  @State page: string = 'list';
  @State selectedSavedEnvironmentId: string = '';
  @State searchVisible: boolean = false;
  @State searchQuery: string = '';
  @State sections: SettingsSectionView[] = [];
  @State loading: boolean = false;
  @State loadError: string = '';
  @State serverVersion: string = '';
  @State serverPlatform: string = '';
  @State protocolVersion: number = 0;
  @State providers: SettingsProviderItem[] = [];
  @State values: SettingsValues | null = null;
  @State settingsError: string = '';
  @State appVersion: string = '';
  @State testUpdateChecking: boolean = false;
  @State testUpdateMessage: string = '';
  /** Settings write surface: the last failed update, cleared on the next attempt. */
  @State writeError: string = '';
  @State savingSetting: string = '';
  @State refreshingProviders: boolean = false;
  @State providersError: string = '';
  /** On-device preferences; AppStorage is the source of truth across mounts. */
  @State followUpBehavior: string = 'queue';
  @State usesLargeControls: boolean = false;
  @State colorSchemePreference: IosColorScheme = 'system';
  @State voiceQaFixture: boolean = false;
  @State prQaFixture: boolean = false;
  @State notifyOnTurnComplete: boolean = true;
  @State notifyOnApprovalRequired: boolean = true;
  @State notifyOnInput: boolean = true;
  @State notifyOnFailure: boolean = true;
  @State liveActivityEnabled: boolean = true;
  @State private envMaintenanceStatus: string = '';
  @State defaultStartTab: string = 'threads';
  @State swipeGesturesEnabled: boolean = true;
  @StorageLink(WORKSPACE_NAVIGATION_PREFS_KEY) navigationPrefs: string = WORKSPACE_NAVIGATION_DEFAULTS;
  @State storageFeedback: string = '';
  @State scheduledTasks: ScheduledTaskView[] = [];
  @State scheduledTasksTimeZone: string = '';
  @State scheduledTasksLoading: boolean = false;
  @State scheduledTasksError: string = '';
  @State scheduledTaskActionBusyId: string = '';
  @State scheduledTaskFeedback: string = '';
  @StorageLink('t3AppearanceDark') appearanceDark: boolean = false;
  @StorageLink('t3ThemeAccent') themeAccentId: string = 't3-code';
  @StorageLink(LIGHT_THEME_ID_KEY) lightThemeId: string = 't3-code';
  @StorageLink(DARK_THEME_ID_KEY) darkThemeId: string = 't3-code';

  onSwitchConnection: () => void = (): void => {};
  onSetEnvironmentPinned: (environmentId: string, pinned: boolean) => void =
    (_environmentId: string, _pinned: boolean): void => {};
  onSetEnvironmentEnabled: (environmentId: string, enabled: boolean) => void =
    (_environmentId: string, _enabled: boolean): void => {};
  onSelectSavedEnvironment: (environmentId: string) => void =
    (_environmentId: string): void => {};
  onRemoveSavedEnvironment: (environmentId: string) => void =
    (_environmentId: string): void => {};
  /** Opens the archived-threads destination; a no-op until the owner wires it. */
  onOpenArchive: () => void = (): void => {};
  /** The owner mirrors follow-up behavior into the composer (queue vs steer). */
  onFollowUpBehaviorChange: (mode: string) => void = (_mode: string): void => {};
  /** The owner mirrors the large-controls preference into the composer. */
  onUsesLargeControlsChange: (large: boolean) => void = (_large: boolean): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  private writeStore: SettingsStore | null = null;
  private writeClient: RpcClient | null = null;
  private scheduledTasksStore: ScheduledTasksStore | null = null;
  private scheduledTasksChangeHandler: () => void = (): void => {};
  /** Older replies must not overwrite a newer optimistic value or its rollback. */
  private writeSequence: number = 0;

  aboutToAppear(): void {
    this.mountedForTaskEdit = true;
    this.appVersion = readAppVersion();
    this.followUpBehavior = readFollowUpBehavior();
    this.usesLargeControls = AppStorage.get<boolean>(LARGE_CONTROLS_KEY) === true;
    this.colorSchemePreference = readStoredColorScheme();
    this.voiceQaFixture = AppStorage.get<boolean>('t3VoiceQaFixture') === true;
    this.prQaFixture = AppStorage.get<boolean>('t3PrQaFixture') === true;
    this.notifyOnTurnComplete = AppStorage.get<boolean>('t3NotifyOnTurnComplete') !== false;
    this.notifyOnApprovalRequired = AppStorage.get<boolean>('t3NotifyOnApprovalRequired') !== false;
    this.notifyOnInput = AppStorage.get<boolean>('t3NotifyOnInputRequired') !== false;
    this.notifyOnFailure = AppStorage.get<boolean>('t3NotifyOnFailure') !== false;
    this.liveActivityEnabled = AppStorage.get<boolean>('t3LiveActivityEnabled') !== false;
    const savedTab: string | undefined = AppStorage.get<string>('t3DefaultStartTab');
    this.defaultStartTab = resolveWorkspaceStartTab(this.navigationPrefs, savedTab ?? 'threads');
    this.swipeGesturesEnabled = AppStorage.get<boolean>('t3SwipeGesturesEnabled') !== false;
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.rebuildSections();
    this.reload();
  }

  aboutToDisappear(): void {
    this.mountedForTaskEdit = false;
    this.closeScheduledEditor();
    this.registerBackHandler(null);
    this.stopScheduledTasksStore();
  }

  private startScheduledTasksStore(): void {
    const client: RpcClient | null = this.client;
    if (client === null) {
      this.scheduledTasks = [];
      this.scheduledTasksLoading = false;
      this.scheduledTasksError = '';
      return;
    }
    if (this.scheduledTasksStore !== null) {
      return;
    }
    const store: ScheduledTasksStore = new ScheduledTasksStore(client);
    this.scheduledTasksStore = store;
    this.scheduledTasksChangeHandler = (): void => {
      if (this.scheduledTasksStore !== store) {
        return;
      }
      this.scheduledTasks = store.tasksView();
      this.scheduledTasksTimeZone = store.timeZoneView();
      this.scheduledTasksLoading = store.isLoading();
      this.scheduledTasksError = store.getError();
    };
    store.onChange(this.scheduledTasksChangeHandler);
    store.start();
  }

  private stopScheduledTasksStore(): void {
    const store: ScheduledTasksStore | null = this.scheduledTasksStore;
    this.scheduledTasksStore = null;
    if (store !== null) {
      store.removeChangeHandler(this.scheduledTasksChangeHandler);
      store.dispose();
    }
  }

  private workflowBack: (() => boolean) | null = null;
  private handleInnerBack(): boolean {
    if (this.page === 'workflows' && this.workflowBack?.() === true) {
      return true;
    }
    if (this.page === 'scheduled-tasks' && this.scheduledEditBase !== null) {
      if (this.scheduledEditReview && !this.scheduledEditBusy) {
        this.scheduledEditReview = false;
      } else {
        this.closeScheduledEditor();
      }
      return true;
    }
    if (this.page === 'environment-detail') {
      this.selectedSavedEnvironmentId = '';
      this.page = 'environment';
      return true;
    }
    if (this.page === 'project-license') {
      this.page = 'about';
      return true;
    }
    if (this.page !== 'list') {
      this.page = 'list';
      return true;
    }
    if (this.searchVisible) {
      this.searchVisible = false;
      return true;
    }
    return false;
  }

  private onProjectsChanged(): void {
    this.rebuildSections();
  }

  private hostLabel(): string {
    return formatHostLabel(this.serverUrl);
  }

  private rebuildSections(): void {
    const rowValues: SettingsRowValues = {
      // iOS Settings > Environments shows how many are saved, not the active host.
      environmentLabel: this.savedEnvironments.length > 0 ? String(this.savedEnvironments.length) : '',
      providerCount: this.providers.length,
      projectCount: this.projects.length,
      archivedCount: this.archivedCount,
    };
    this.sections = filterSettingsSections(buildSettingsSections(rowValues), this.searchQuery);
  }

  private async reload(): Promise<void> {
    const client: RpcClient | null = this.client;
    if (client === null) {
      this.loading = false;
      return;
    }
    this.loading = true;
    this.loadError = '';
    try {
      const snapshot: SettingsSnapshot = await new SettingsData(client).load();
      this.serverVersion = snapshot.serverVersion;
      this.serverPlatform = snapshot.platform;
      this.protocolVersion = snapshot.protocolVersion;
      this.providers = snapshot.providers;
      this.values = snapshot.values;
      this.settingsError = snapshot.settingsError;
      this.loadError = snapshot.configError;
      this.rebuildSections();
    } catch (caught) {
      this.loadError = formatErrorMessage(caught as Object);
    } finally {
      this.loading = false;
    }
  }

  private openPage(page: string): void {
    if (page === 'environment' || page === 'notifications' || page === 'navigation' ||
      page === 'storage' || page === 'diagnostics' || page === 'providers' ||
      page === 'threads' || page === 'scheduled-tasks' || page === 'projects' ||
      page === 'worktrees' || page === 'voice' || page === 'appearance' ||
      page === 'chat' || page === 'workflows' || page === 'about') {
      this.page = page;
      if (page === 'scheduled-tasks') {
        this.scheduledTaskFeedback = '';
        this.startScheduledTasksStore();
      }
    }
  }

  private pageTitle(): string {
    if (this.page === 'workflows') {
      return 'Workflow Runs';
    }
    if (this.page === 'environment-detail') {
      return 'Environment details';
    }
    if (this.page === 'environment') {
      return 'Environments';
    }
    if (this.page === 'notifications') {
      return 'Notifications';
    }
    if (this.page === 'navigation') {
      return 'Navigation';
    }
    if (this.page === 'storage') {
      return 'Client Storage';
    }
    if (this.page === 'diagnostics') {
      return 'Diagnostics';
    }
    if (this.page === 'providers') {
      return 'Providers';
    }
    if (this.page === 'threads') {
      return 'Threads';
    }
    if (this.page === 'scheduled-tasks') {
      return 'Scheduled Tasks';
    }
    if (this.page === 'projects') {
      return 'Projects';
    }
    if (this.page === 'worktrees') {
      return 'Worktrees';
    }
    if (this.page === 'voice') {
      return 'Voice';
    }
    if (this.page === 'appearance') {
      return 'Appearance';
    }
    if (this.page === 'language') {
      return 'Language';
    }
    if (this.page === 'chat') {
      return 'Chat';
    }
    if (this.page === 'about') {
      return 'About';
    }
    if (this.page === 'project-license') {
      return 'Open source license';
    }
    return 'Settings';
  }

  private environmentRows(): SettingsDetailRow[] {
    const rows: SettingsDetailRow[] = [];
    rows.push(detailRow('Host', this.hostLabel().length > 0 ? this.hostLabel() : 'Not paired'));
    rows.push(detailRow('Status', formatConnectionPhaseLabel(this.phase)));
    rows.push(detailRow(
      'Environment ID',
      this.environmentId.length > 0 ? this.environmentId : '',
      this.environmentId.length > 0 ? '' : 'Pair an environment to see its identity.',
    ));
    rows.push(detailRow('Server version', this.serverVersion));
    rows.push(detailRow('Platform', this.serverPlatform));
    rows.push(detailRow('Protocol', this.protocolVersion > 0 ? `v${this.protocolVersion}` : ''));
    rows.push(detailRow(
      'Credential',
      formatCredentialExpiryLabel(this.credentialExpiresAtMs, Date.now()),
    ));
    return rows;
  }

  private copyValues(): SettingsValues | null {
    const current: SettingsValues | null = this.values;
    if (current === null) {
      return null;
    }
    const copy: SettingsValues = {
      responseStreamingMode: current.responseStreamingMode,
      keepAwakeWhileAgentsWork: current.keepAwakeWhileAgentsWork,
      autoResumeLimitedThreads: current.autoResumeLimitedThreads,
      snoozeLimitedThreads: current.snoozeLimitedThreads,
      sidebarAutoSettleOnMerge: current.sidebarAutoSettleOnMerge,
      sidebarAutoSettleAfterDays: current.sidebarAutoSettleAfterDays,
      defaultRuntimeMode: current.defaultRuntimeMode,
      defaultThreadEnvMode: current.defaultThreadEnvMode,
      newWorktreesStartFromOrigin: current.newWorktreesStartFromOrigin,
      worktreeSubmodules: current.worktreeSubmodules,
      defaultAutoPull: current.defaultAutoPull,
    };
    return copy;
  }

  private settingsStoreFor(client: RpcClient): SettingsStore {
    if (this.writeStore === null || this.writeClient !== client) {
      this.writeStore = new SettingsStore(client);
      this.writeClient = client;
    }
    return this.writeStore;
  }

  private boolPatch(key: string, value: boolean): ServerSettingsPatch {
    // Record + bracket assignment: ArkTS rejects computed keys in object literals.
    const patch: ServerSettingsPatch = {};
    patch[key] = value;
    return patch;
  }

  /** Optimistic write: the new value shows at once and a failed RPC restores the old one. */
  private async commitSettings(
    previous: SettingsValues | null,
    patch: ServerSettingsPatch,
    label: string,
  ): Promise<void> {
    const client: RpcClient | null = this.client;
    if (client === null) {
      this.values = previous;
      this.writeError = 'Connect to an environment to change settings.';
      return;
    }
    const sequence: number = this.writeSequence + 1;
    this.writeSequence = sequence;
    this.savingSetting = label;
    this.writeError = '';
    try {
      const updated: object = await this.settingsStoreFor(client).updateSettings(patch);
      if (sequence !== this.writeSequence) {
        return;
      }
      this.values = parseSettingsValues(updated);
      this.settingsError = '';
    } catch (caught) {
      if (sequence !== this.writeSequence) {
        return;
      }
      this.values = previous;
      this.writeError = `Could not save ${label}. ${formatErrorMessage(caught as Object)}`;
    } finally {
      if (sequence === this.writeSequence) {
        this.savingSetting = '';
      }
    }
  }

  private writeStreamingMode(id: string): void {
    // server.updateSettings rejects anything outside ResponseStreamingMode.
    if (id !== 'paragraph' && id !== 'turn') {
      return;
    }
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.responseStreamingMode = id;
    this.values = next;
    const patch: ServerSettingsPatch = {};
    patch['responseStreamingMode'] = id;
    this.commitSettings(previous, patch, 'Response streaming');
  }

  private writeKeepAwake(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.keepAwakeWhileAgentsWork = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('keepAwakeWhileAgentsWork', value), 'Keep computer awake');
  }

  private writeSettleOnMerge(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.sidebarAutoSettleOnMerge = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('sidebarAutoSettleOnMerge', value), 'Auto-settle merged threads');
  }

  private writeAutoSettleDays(id: string): void {
    const days: number | null = id === 'off' ? null : Number(id);
    if (days !== null && (!Number.isFinite(days) || days < 1 || days > 90)) {
      return;
    }
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.sidebarAutoSettleAfterDays = days;
    this.values = next;
    const patch: ServerSettingsPatch = {};
    patch['sidebarAutoSettleAfterDays'] = days;
    this.commitSettings(previous, patch, 'Auto-settle inactive threads');
  }

  private writeAutoResume(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.autoResumeLimitedThreads = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('autoResumeLimitedThreads', value), 'Resume after usage limits');
  }

  private writeSnoozeLimited(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.snoozeLimitedThreads = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('snoozeLimitedThreads', value), 'Snooze until limits reset');
  }

  private writeRuntimeMode(id: string): void {
    if (id !== 'approval-required' && id !== 'auto-accept-edits' &&
      id !== 'auto' && id !== 'full-access') {
      return;
    }
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.defaultRuntimeMode = id;
    this.values = next;
    const patch: ServerSettingsPatch = {};
    patch['defaultRuntimeMode'] = id;
    this.commitSettings(previous, patch, 'Default permissions');
  }

  private writeThreadEnvMode(id: string): void {
    const value: string | null = id === 'local' || id === 'worktree' ? id : null;
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.defaultThreadEnvMode = value !== null ? value : '';
    this.values = next;
    const patch: ServerSettingsPatch = {};
    patch['defaultThreadEnvMode'] = value;
    this.commitSettings(previous, patch, 'Default workspace');
  }

  private writeNewWorktreesStartFromOrigin(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.newWorktreesStartFromOrigin = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('newWorktreesStartFromOrigin', value), 'Start from origin');
  }

  private writeWorktreeSubmodules(id: string): void {
    const value: string | null =
      id === 'recursive' || id === 'top-level' || id === 'none' ? id : null;
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.worktreeSubmodules = value !== null ? value : '';
    this.values = next;
    const patch: ServerSettingsPatch = {};
    patch['worktreeSubmodules'] = value;
    this.commitSettings(previous, patch, 'Worktree submodules');
  }

  private writeDefaultAutoPull(value: boolean): void {
    const previous: SettingsValues | null = this.copyValues();
    const next: SettingsValues | null = this.copyValues();
    if (next === null) {
      return;
    }
    next.defaultAutoPull = value;
    this.values = next;
    this.commitSettings(previous, this.boolPatch('defaultAutoPull', value), 'Auto-pull before starting');
  }

  private projectTitleForId(projectId: string): string {
    for (let i: number = 0; i < this.projects.length; i++) {
      if (this.projects[i].id === projectId) {
        return this.projects[i].title.length > 0 ? this.projects[i].title : this.projects[i].id;
      }
    }
    return projectId;
  }

  private closeScheduledEditor(): void {
    this.scheduledEditVersion += 1;
    this.scheduledEditBase = null;
    this.scheduledEditProjectRoot = '';
    this.scheduledEditReview = false;
    this.scheduledEditBusy = false;
    this.scheduledEditTitle = '';
    this.scheduledEditMinutes = '';
    this.scheduledEditError = '';
  }

  private startScheduledEditor(task: ScheduledTaskView): void {
    const base: ScheduledTaskEditBase | null = task.editBase;
    if (base === null || !this.foreground || this.phase !== 'connected' || this.environmentId.length === 0 ||
      this.scheduledTaskActionBusyId.length > 0 || this.scheduledTasksStore === null ||
      !this.projectIsKnownForSchedule(base.projectId)) return;
    this.closeScheduledEditor();
    this.scheduledTaskFeedback = '';
    this.scheduledEditProjectRoot = this.projectRootForSchedule(base.projectId);
    this.scheduledEditBase = base;
    this.scheduledEditTitle = base.title;
    this.scheduledEditMinutes = String(base.everyMs / 60000);
  }

  private projectRootForSchedule(id: string): string {
    if (id.length === 0) return '';
    return this.projects.find((row: ProjectSummary): boolean => row.id === id)?.workspaceRoot ?? '';
  }

  private projectIsKnownForSchedule(id: string): boolean {
    return this.projectRootForSchedule(id).trim().length > 0;
  }

  private scheduledEditValid(): boolean {
    const base: ScheduledTaskEditBase | null = this.scheduledEditBase;
    return base !== null && this.foreground && this.phase === 'connected' && this.environmentId.length > 0 &&
      !this.scheduledEditBusy && this.projectIsKnownForSchedule(base.projectId) &&
      scheduledTaskEditPayload(base, this.scheduledEditTitle, this.scheduledEditMinutes) !== null;
  }

  private async confirmScheduledEdit(): Promise<void> {
    const base: ScheduledTaskEditBase | null = this.scheduledEditBase;
    const store: ScheduledTasksStore | null = this.scheduledTasksStore;
    const client: RpcClient | null = this.client;
    if (base === null || store === null || client === null || !this.scheduledEditReview || !this.scheduledEditValid()) return;
    const env: string = this.environmentId;
    const version: number = this.scheduledEditVersion;
    const title: string = this.scheduledEditTitle;
    const minutes: string = this.scheduledEditMinutes;
    const targetRoot: string = this.scheduledEditProjectRoot;
    const live = (): boolean => this.mountedForTaskEdit && this.foreground && this.page === 'scheduled-tasks' &&
      this.phase === 'connected' && this.environmentId === env && this.client === client &&
      this.scheduledTasksStore === store && this.scheduledEditVersion === version &&
      this.scheduledEditBase === base && this.scheduledEditReview && this.scheduledEditTitle === title &&
      this.scheduledEditMinutes === minutes && targetRoot.length > 0 &&
      this.projectRootForSchedule(base.projectId) === targetRoot;
    this.scheduledEditBusy = true;
    this.scheduledEditError = '';
    try {
      const saved: boolean = await store.editTask(base, title, minutes, live,
        (): Promise<boolean> => this.verifyScheduledTaskWrite(env, client));
      if (!live()) return;
      if (!saved) {
        this.scheduledEditError = 'No update was submitted. Reopen the task to review its latest state and permissions.';
        return;
      }
      this.closeScheduledEditor();
      this.scheduledTaskFeedback = 'Scheduled task updated. It remains paused.';
    } catch (_caught) {
      if (live()) this.scheduledEditError = 'The Desktop did not confirm the edit. Reopen the task before retrying.';
    } finally {
      if (this.scheduledEditVersion === version) this.scheduledEditBusy = false;
    }
  }

  private async toggleScheduledTaskEnabled(task: ScheduledTaskView, enabled: boolean): Promise<void> {
    const store: ScheduledTasksStore | null = this.scheduledTasksStore;
    if (store === null || this.scheduledTaskActionBusyId.length > 0) {
      return;
    }
    this.scheduledTaskActionBusyId = task.id;
    this.scheduledTaskFeedback = '';
    try {
      await store.setEnabled(task.id, enabled);
      this.scheduledTaskFeedback = enabled ? `Enabled "${task.title}".` : `Paused "${task.title}".`;
    } catch (caught) {
      this.scheduledTaskFeedback = formatErrorMessage(caught as Object);
    } finally {
      this.scheduledTaskActionBusyId = '';
    }
  }

  private async runScheduledTaskNow(task: ScheduledTaskView): Promise<void> {
    const store: ScheduledTasksStore | null = this.scheduledTasksStore;
    if (store === null || this.scheduledTaskActionBusyId.length > 0) {
      return;
    }
    this.scheduledTaskActionBusyId = task.id;
    this.scheduledTaskFeedback = '';
    try {
      await store.runNow(task.id);
      this.scheduledTaskFeedback = `Triggered "${task.title}".`;
    } catch (caught) {
      this.scheduledTaskFeedback = formatErrorMessage(caught as Object);
    } finally {
      this.scheduledTaskActionBusyId = '';
    }
  }

  private async deleteScheduledTask(task: ScheduledTaskView): Promise<void> {
    const store: ScheduledTasksStore | null = this.scheduledTasksStore;
    if (store === null || this.scheduledTaskActionBusyId.length > 0) {
      return;
    }
    this.scheduledTaskActionBusyId = task.id;
    this.scheduledTaskFeedback = '';
    try {
      await store.deleteTask(task.id);
      this.scheduledTaskFeedback = `Deleted "${task.title}".`;
    } catch (caught) {
      this.scheduledTaskFeedback = formatErrorMessage(caught as Object);
    } finally {
      this.scheduledTaskActionBusyId = '';
    }
  }

  private setFollowUpBehavior(id: string): void {
    if (id !== 'queue' && id !== 'steer') {
      return;
    }
    this.followUpBehavior = id;
    AppStorage.setOrCreate<string>(FOLLOW_UP_BEHAVIOR_KEY, id);
    this.onFollowUpBehaviorChange(id);
  }

  private setUsesLargeControls(next: boolean): void {
    this.usesLargeControls = next;
    AppStorage.setOrCreate<boolean>(LARGE_CONTROLS_KEY, next);
    this.onUsesLargeControlsChange(next);
  }

  private async refreshProviders(): Promise<void> {
    const client: RpcClient | null = this.client;
    if (client === null) {
      return;
    }
    this.refreshingProviders = true;
    this.providersError = '';
    try {
      await client.request(METHOD_REFRESH_PROVIDERS, EMPTY_PAYLOAD);
      await this.reload();
    } catch (caught) {
      this.providersError = formatErrorMessage(caught as Object);
    } finally {
      this.refreshingProviders = false;
    }
  }

  private voiceRows(): SettingsDetailRow[] {
    return [
      detailRow('Engine', 'Core Speech Kit', 'Recognition runs entirely on this device.'),
      detailRow('Language', 'Chinese (zh-CN)', 'The on-device model supports Chinese only.'),
      detailRow('Recording limit', `${VOICE_RECORDING_LIMIT_SECONDS} seconds`),
      detailRow('Audio input', 'This device’s microphone'),
      detailRow('Permission', 'Asked on first mic tap', 'Deny → enable later in system Settings → Apps → T3 Code → Microphone.'),
    ];
  }

  private aboutRows(): SettingsDetailRow[] {
    const platformLabel: string =
      this.serverPlatform.length > 0 ? this.serverPlatform : 'HarmonyOS NEXT';
    return [
      detailRow('Client', 'T3 Code Harmony'),
      detailRow('Version', this.appVersion),
      detailRow('Server version', this.serverVersion),
      detailRow('Platform', platformLabel),
      detailRow('Protocol', this.protocolVersion > 0 ? `v${this.protocolVersion}` : ''),
      detailRow('Environment ID', this.environmentId),
      detailRow(
        'Push',
        this.pushStatusLabel.length > 0 ? this.pushStatusLabel : 'Not registered yet',
        'AGC Push token on-device. Tap Copy below to export for QA smoke tests only.',
      ),
    ];
  }

  @Builder
  private PageHeader() {
    Row({ space: 10 }) {
      if (this.page !== 'list') {
        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .accessibilityText(this.page === 'environment-detail' ? 'Back to Environments' : 'Back')
        .onClick(() => {
          this.page = 'list';
        });
      }
      Text(appText(this.appLocale, this.pageTitle()))
        .fontSize(this.page === 'list' ? 28 : 17)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .textAlign(this.page === 'list' ? TextAlign.Start : TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.page !== 'list' && this.page !== 'environment') {
        Row().width(40).height(40);
      }
      if (this.page === 'environment') {
        Row() {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(18)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('Add environment')
        .onClick(() => {
          this.onSwitchConnection();
        });
      }
      if (this.page === 'list') {
        Row() {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(18)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(this.searchVisible ? '#E0E6F7' : IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('Search settings')
        .onClick(() => {
          this.searchVisible = !this.searchVisible;
          if (!this.searchVisible && this.searchQuery.length > 0) {
            this.searchQuery = '';
            this.rebuildSections();
          }
        });
      }
    }
    .width('100%')
    .padding({ left: this.page === 'list' ? 20 : 14, right: 16, top: 14, bottom: 8 });
  }

  @Builder
  private SearchBar() {
    Row({ space: 10 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(15)
          .fontColor([IosTheme.FOREGROUND_TERTIARY]);
        TextInput({ placeholder: appText(this.appLocale, 'Search settings'), text: this.searchQuery })
          .layoutWeight(1)
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0, top: 4, bottom: 4 })
          .onChange((value: string) => {
            this.searchQuery = value;
            this.rebuildSections();
          });
        if (this.searchQuery.length > 0) {
          Text('✕')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .padding({ left: 4, right: 4 })
            .onClick(() => {
              this.searchQuery = '';
              this.rebuildSections();
            });
        }
      }
      .layoutWeight(1)
      .height(36)
      .padding({ left: 10, right: 8 })
      .borderRadius(10)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .alignItems(VerticalAlign.Center);

      Text('Cancel')
        .fontSize(14)
        .fontColor(IosTheme.PRIMARY)
        .onClick(() => {
          this.searchVisible = false;
          if (this.searchQuery.length > 0) {
            this.searchQuery = '';
            this.rebuildSections();
          }
        });
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 2, bottom: 8 });
  }

  @Builder
  private StatusStrip() {
    if (this.loading) {
      Row({ space: 8 }) {
        LoadingProgress().width(16).height(16).color(IosTheme.FOREGROUND_MUTED);
        Text('Reading server settings…')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 6 });
    } else if (this.loadError.length > 0) {
      Row({ space: 8 }) {
        Text(this.loadError)
          .fontSize(12)
          .fontColor(IosTheme.DANGER_FG)
          .layoutWeight(1)
          .copyOption(CopyOptions.LocalDevice);
        Text('Retry')
          .fontSize(12)
          .fontColor(IosTheme.PRIMARY)
          .onClick(() => {
            this.reload();
          });
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 6 })
      .alignItems(VerticalAlign.Center);
    }
  }

  @Builder
  private SectionCard(section: SettingsSectionView) {
    Column({ space: 8 }) {
      if (section.title.length > 0) {
        SettingsSectionTitle({ title: appText(this.appLocale, section.title) });
      }
      Column() {
        ForEach(section.rows, (row: SettingsListRow, index: number) => {
          Column() {
            SettingsGroupRow({
              icon: row.icon,
              label: appText(this.appLocale, row.label),
              value: row.value,
              onTap: (): void => {
                if (row.page === 'archive') {
                  this.onOpenArchive();
                  return;
                }
                this.openPage(row.page);
              },
            });
            if (index < section.rows.length - 1) {
              Divider()
                .strokeWidth('1px')
                .color(IosTheme.SEPARATOR)
                .margin({ left: SettingsTheme.SEPARATOR_INSET });
            }
          }
          .width('100%');
        }, (row: SettingsListRow): string => `${section.key}-${row.id}`);
      }
      .width('100%')
      .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(SettingsTheme.CARD_RADIUS)
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private DetailCard(title: string, rows: SettingsDetailRow[]) {
    Column({ space: 8 }) {
      if (title.length > 0) {
        SettingsSectionTitle({ title: title });
      }
      Column() {
        ForEach(rows, (row: SettingsDetailRow, index: number) => {
          Column() {
            SettingsValueRow({
              label: row.label,
              value: row.value,
              subtitle: row.subtitle,
            });
            if (index < rows.length - 1) {
              Divider()
                .strokeWidth('1px')
                .color(IosTheme.SEPARATOR)
                .margin({ left: SettingsTheme.SEPARATOR_INSET });
            }
          }
          .width('100%');
        }, (row: SettingsDetailRow, index: number): string => `${index}-${row.label}`);
      }
      .width('100%')
      .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(SettingsTheme.CARD_RADIUS)
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private ListBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();
        if (this.sections.length === 0 && !this.loading) {
          Column({ space: 6 }) {
            Text('No results')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text(this.searchQuery.trim().length > 0
              ? `No settings match “${this.searchQuery.trim()}”.`
              : 'No settings available.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 60 });
        } else {
          ForEach(this.sections, (section: SettingsSectionView) => {
            this.SectionCard(section);
          }, (section: SettingsSectionView): string => section.key);
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 96 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  private openSavedEnvironmentDetail(environmentId: string): void {
    if (this.page !== 'environment' || findSavedEnvironmentDetail(environmentId, this.savedEnvironments) === null) {
      return;
    }
    this.selectedSavedEnvironmentId = environmentId;
    this.page = 'environment-detail';
  }

  private savedEnvironmentDetailRows(): SettingsDetailRow[] {
    const row: SavedEnvironmentSummary | null =
      findSavedEnvironmentDetail(this.selectedSavedEnvironmentId, this.savedEnvironments);
    if (row === null) {
      return [];
    }
    return [
      detailRow('Name', savedEnvironmentDisplayName(row)),
      detailRow('Host', savedEnvironmentDisplayHost(row.httpBaseUrl)),
      detailRow('Status', formatConnectionPhaseLabel(this.phase)),
      detailRow('Pairing expiry', formatCredentialExpiryLabel(row.expiresAtMs, Date.now())),
    ];
  }

  private environmentRow(environmentId: string): EnvironmentRowState {
    for (let i: number = 0; i < this.liveEnvironmentRows.length; i++) {
      if (this.liveEnvironmentRows[i].environmentId === environmentId) {
        return this.liveEnvironmentRows[i];
      }
    }
    const fallback: EnvironmentRowState = {
      environmentId: environmentId, enabled: true, pinned: false, state: 'offline', statusText: 'Offline',
      statusIsError: false, machineKind: 'server',
    };
    return fallback;
  }

  /** iOS ConnectionStatusDot tones. */
  private statusDotColor(row: EnvironmentRowState): string {
    if (!row.enabled) {
      return IosTheme.FOREGROUND_MUTED;
    }
    switch (row.state) {
      case 'connected':
        return IosTheme.isDark ? '#34d399' : '#059669';
      case 'connecting':
      case 'reconnecting':
        return IosTheme.WARNING_FG;
      case 'offline':
      case 'error':
        return IosTheme.DANGER_FG;
      default:
        return IosTheme.FOREGROUND_MUTED;
    }
  }

  /** iOS ENVIRONMENT_MACHINE_SYMBOLS mapped onto the glyphs this client draws. */
  private machineIconName(kind: string): string {
    switch (kind) {
      case 'laptop':
        return NativeIcons.MACHINE_LAPTOP;
      case 'linux':
        return NativeIcons.TERMINAL;
      case 'desktop':
      case 'mac-mini':
      case 'mac-studio':
        return NativeIcons.HOST;
      default:
        return NativeIcons.MACHINE_SERVER;
    }
  }

  /** iOS ConnectionEnvironmentRow (opensDetails): dot + machine + label, URL, status, | switch, chevron. */
  @Builder
  private SavedEnvironmentDetailsButton(env: SavedEnvironmentSummary) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Row() {
            if (this.environmentRow(env.environmentId).enabled &&
              (this.environmentRow(env.environmentId).state === 'connecting' ||
                this.environmentRow(env.environmentId).state === 'reconnecting')) {
              Circle()
                .width(12)
                .height(12)
                .fill(this.statusDotColor(this.environmentRow(env.environmentId)))
                .opacity(0.3)
                .position({ x: 1, y: 1 });
            }
            Circle()
              .width(8)
              .height(8)
              .fill(this.statusDotColor(this.environmentRow(env.environmentId)));
          }
          .width(14)
          .height(14)
          .justifyContent(FlexAlign.Center);
          NativeIcon({
            name: this.machineIconName(this.environmentRow(env.environmentId).machineKind),
            glyphSize: 13,
            color: IosTheme.FOREGROUND_MUTED,
          });
          Text(savedEnvironmentDisplayName(env))
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
        }
        .alignItems(VerticalAlign.Center);
        Text(savedEnvironmentDisplayHost(env.httpBaseUrl))
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.environmentRow(env.environmentId).statusText.length > 0) {
          Text(this.environmentRow(env.environmentId).statusText)
            .fontSize(12)
            .fontColor(this.environmentRow(env.environmentId).statusIsError
              ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .accessibilityText('Manage ' + savedEnvironmentDisplayName(env))
      .onClick((): void => {
        this.openSavedEnvironmentDetail(env.environmentId);
      });
      Row() {
        SymbolGlyph($r('sys.symbol.pin'))
          .fontSize(15)
          .fontColor([this.environmentRow(env.environmentId).pinned ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_TERTIARY])
          .opacity(this.environmentRow(env.environmentId).pinned ? 1 : 0.45);
      }
      .width(40)
      .height(40)
      .borderRadius(12)
      .justifyContent(FlexAlign.Center)
      .accessibilityText((this.environmentRow(env.environmentId).pinned ? 'Unpin ' : 'Pin ') + savedEnvironmentDisplayName(env))
      .onClick((): void => {
        this.onSetEnvironmentPinned(env.environmentId, !this.environmentRow(env.environmentId).pinned);
      });
      Divider()
        .vertical(true)
        .height(24)
        .strokeWidth(1)
        .color(IosTheme.BORDER_SUBTLE);
      Toggle({ type: ToggleType.Switch, isOn: this.environmentRow(env.environmentId).enabled })
        .selectedColor(IosTheme.PRIMARY)
        .accessibilityText('Enable ' + savedEnvironmentDisplayName(env))
        .onChange((isOn: boolean): void => {
          this.onSetEnvironmentEnabled(env.environmentId, isOn);
        });
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([IosTheme.FOREGROUND_MUTED])
        .onClick((): void => {
          this.openSavedEnvironmentDetail(env.environmentId);
        });
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private EnvironmentDetailBody() {
    Scroll() {
      Column({ space: 16 }) {
        if (findSavedEnvironmentDetail(this.selectedSavedEnvironmentId, this.savedEnvironments) === null) {
          Text('This saved environment is no longer available.')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
        } else {
          this.DetailCard('Saved connection', this.savedEnvironmentDetailRows());
          Column() {
            SettingsToggleRow({
              title: 'Pin',
              subtitle: 'Pinned environments come first in environment pickers.',
              checked: this.environmentRow(this.selectedSavedEnvironmentId).pinned,
              onChange: (next: boolean): void => {
                this.onSetEnvironmentPinned(this.selectedSavedEnvironmentId, next);
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
          Column() {
            SettingsActionRow({
              title: 'Remove environment',
              onTap: (): void => {
                const removeId: string = this.selectedSavedEnvironmentId;
                this.selectedSavedEnvironmentId = '';
                this.page = 'environment';
                this.onRemoveSavedEnvironment(removeId);
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);

          Column({ space: 8 }) {
            SettingsSectionTitle({ title: 'Cloud & Relay (T3 Connect)' });
            Column() {
              SettingsValueRow({
                label: 'Transport',
                value: this.serverUrl.indexOf('.ts.net') >= 0
                  ? 'Tailscale'
                  : (this.serverUrl.indexOf('t3.codes') >= 0 ? 'T3 Connect Relay' : 'Direct / LAN'),
              });
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
              SettingsValueRow({
                label: 'Push Relay',
                value: 'harmony-push.qiuz.site',
              });
            }
            .width('100%')
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .clip(true);
          }
          .width('100%');

          Column({ space: 8 }) {
            SettingsSectionTitle({ title: 'Source Control & Issue Tracker' });
            Column() {
              SettingsValueRow({
                label: 'Git & Pull Requests',
                value: this.phase === 'connected' ? 'Available via Desktop RPC' : 'Offline',
              });
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
              SettingsValueRow({
                label: 'Issue Tracker',
                value: this.phase === 'connected' ? 'Synced (GitHub / Linear)' : 'Offline',
              });
            }
            .width('100%')
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .clip(true);
          }
          .width('100%');

          Column({ space: 8 }) {
            SettingsSectionTitle({ title: 'Server Maintenance' });
            Column() {
              SettingsValueRow({
                label: 'Connection State',
                value: this.phase === 'connected' ? 'Healthy' : this.phase,
              });
              if (this.envMaintenanceStatus.length > 0) {
                Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
                SettingsValueRow({
                  label: 'Last Check',
                  value: this.envMaintenanceStatus,
                });
              }
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
              SettingsActionRow({
                title: 'Reconnect & Refresh Config',
                onTap: (): void => {
                  this.envMaintenanceStatus = 'Config refresh requested';
                  if (this.environmentId.length > 0) {
                    this.onSelectSavedEnvironment(this.environmentId);
                  }
                },
              });
            }
            .width('100%')
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .clip(true);
          }
          .width('100%');
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  private pinnedSavedEnvironments(): SavedEnvironmentSummary[] {
    return this.savedEnvironments.filter((env: SavedEnvironmentSummary): boolean => this.environmentRow(env.environmentId).pinned);
  }

  private unpinnedSavedEnvironments(): SavedEnvironmentSummary[] {
    return this.savedEnvironments.filter((env: SavedEnvironmentSummary): boolean => !this.environmentRow(env.environmentId).pinned);
  }

  @Builder
  private EnvironmentCard(pinnedSection: boolean) {
    Column({ space: 0 }) {
      ForEach(this.savedEnvironments, (env: SavedEnvironmentSummary) => {
        if (this.environmentRow(env.environmentId).pinned === pinnedSection) {
          Row({ space: 10 }) {
            this.SavedEnvironmentDetailsButton(env);
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 14, bottom: 14 });
        }
      }, (env: SavedEnvironmentSummary): string => env.environmentId + (this.environmentRow(env.environmentId).pinned ? ':p' : ':u'));
    }
    .width('100%')
    .backgroundColor(IosTheme.CARD_BG)
    .borderRadius(24)
    .clip(true);
  }

  @Builder
  private EnvironmentBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();

        Column({ space: 8 }) {
          if (this.savedEnvironments.length === 0) {
            Text('No environments paired yet.')
              .fontSize(14)
              .fontColor(IosTheme.FOREGROUND_TERTIARY)
              .width('100%');
          } else {
            if (this.pinnedSavedEnvironments().length > 0) {
              Column({ space: 12 }) {
                Text('Pinned')
                  .fontSize(14)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .textCase(TextCase.UpperCase)
                  .width('100%')
                  .padding({ left: 4, right: 4 });
                this.EnvironmentCard(true);
              }
              .width('100%');
            }
            if (this.unpinnedSavedEnvironments().length > 0) {
              Column({ space: 12 }) {
                if (this.pinnedSavedEnvironments().length > 0) {
                  Text('Other environments')
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .textCase(TextCase.UpperCase)
                    .width('100%')
                    .padding({ left: 4, right: 4 });
                }
                this.EnvironmentCard(false);
              }
              .width('100%');
            }
          }
        }
        .width('100%');

      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private ProvidersBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();
        if (this.providers.length === 0) {
          Column({ space: 6 }) {
            Text(this.client === null ? 'Not connected' : 'No providers reported')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text(this.client === null
              ? 'Connect to an environment to read its provider catalog.'
              : 'The server did not return any providers.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 60 });
        } else {
          Column({ space: 8 }) {
            SettingsSectionTitle({ title: 'Agents' });
            Column() {
              ForEach(this.providers, (provider: SettingsProviderItem, index: number) => {
                Column() {
                  SettingsInfoRow({
                    title: provider.displayName,
                    subtitle: `${provider.driver.length > 0 ? provider.driver : provider.instanceId} · ${provider.statusLabel}`,
                    detail: provider.modelCount > 0 ? `${provider.modelCount} models` : '',
                  });
                  if (index < this.providers.length - 1) {
                    Divider()
                      .strokeWidth('1px')
                      .color(IosTheme.SEPARATOR)
                      .margin({ left: SettingsTheme.SEPARATOR_INSET });
                  }
                }
                .width('100%');
              }, (provider: SettingsProviderItem): string => provider.instanceId);
            }
            .width('100%')
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .clip(true);
          }
          .width('100%');
        }
        Column() {
          SettingsActionRow({
            title: this.refreshingProviders ? 'Refreshing providers…' : 'Refresh providers',
            busy: this.refreshingProviders,
            rowEnabled: this.client !== null,
            onTap: (): void => {
              this.refreshProviders();
            },
          });
        }
        .width('100%')
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
        .borderRadius(SettingsTheme.CARD_RADIUS)
        .clip(true);
        if (this.providersError.length > 0) {
          Row({ space: 8 }) {
            Text(this.providersError)
              .fontSize(12)
              .fontColor(IosTheme.DANGER_FG)
              .layoutWeight(1)
              .copyOption(CopyOptions.LocalDevice);
            Text('Dismiss')
              .fontSize(12)
              .fontColor(IosTheme.PRIMARY)
              .onClick(() => {
                this.providersError = '';
              });
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderRadius(10)
          .backgroundColor(IosTheme.DANGER_BG)
          .alignItems(VerticalAlign.Center);
        }
        Text('Provider sign-in and model preferences stay on the desktop and mobile apps.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private SettingsCardDivider() {
    // These rows have no leading icon, so the divider starts at the text inset.
    Divider()
      .strokeWidth('1px')
      .color(IosTheme.SEPARATOR)
      .margin({ left: SettingsTheme.ROW_PADDING_LEFT });
  }

  @Builder
  private WriteErrorBanner() {
    if (this.writeError.length > 0) {
      Row({ space: 8 }) {
        Text(this.writeError)
          .fontSize(12)
          .fontColor(IosTheme.DANGER_FG)
          .layoutWeight(1)
          .copyOption(CopyOptions.LocalDevice);
        Text('Dismiss')
          .fontSize(12)
          .fontColor(IosTheme.PRIMARY)
          .onClick(() => {
            this.writeError = '';
          });
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .borderRadius(10)
      .backgroundColor(IosTheme.DANGER_BG)
      .alignItems(VerticalAlign.Center);
    }
  }

  @Builder
  private ThreadsSettingsCard(values: SettingsValues) {
    Column({ space: 8 }) {
      SettingsSectionTitle({ title: 'Thread behavior' });
      Column() {
        SettingsChoiceRow({
          title: 'Response streaming',
          subtitle: 'How assistant text appears while a turn is still running.',
          valueLabel: formatStreamingChoiceLabel(values.responseStreamingMode),
          options: STREAMING_OPTIONS,
          rowEnabled: this.savingSetting.length === 0,
          onSelect: (id: string): void => {
            this.writeStreamingMode(id);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Keep computer awake while agents work',
          checked: values.keepAwakeWhileAgentsWork,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeKeepAwake(next);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Auto-settle merged threads',
          checked: values.sidebarAutoSettleOnMerge,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeSettleOnMerge(next);
          },
        });
        this.SettingsCardDivider();
        SettingsChoiceRow({
          title: 'Auto-settle inactive threads',
          valueLabel: formatAutoSettleChoiceLabel(values.sidebarAutoSettleAfterDays),
          options: AUTO_SETTLE_OPTIONS,
          rowEnabled: this.savingSetting.length === 0,
          onSelect: (id: string): void => {
            this.writeAutoSettleDays(id);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Resume after usage limits',
          checked: values.autoResumeLimitedThreads,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeAutoResume(next);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Snooze until limits reset',
          checked: values.snoozeLimitedThreads,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeSnoozeLimited(next);
          },
        });
        this.SettingsCardDivider();
        SettingsChoiceRow({
          title: 'Default permissions',
          subtitle: 'The runtime mode new threads start with.',
          valueLabel: formatRuntimeModeLabel(values.defaultRuntimeMode),
          options: RUNTIME_MODE_OPTIONS,
          rowEnabled: this.savingSetting.length === 0,
          onSelect: (id: string): void => {
            this.writeRuntimeMode(id);
          },
        });
      }
      .width('100%')
      .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(SettingsTheme.CARD_RADIUS)
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private ThreadsBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();
        this.WriteErrorBanner();
        if (this.values === null) {
          Column({ space: 6 }) {
            Text(this.settingsError.length > 0 ? 'Could not read settings' : 'Not connected')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text(this.settingsError.length > 0
              ? this.settingsError
              : 'Connect to an environment to read its thread settings.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center)
              .copyOption(CopyOptions.LocalDevice);
            Button('Retry')
              .height(34)
              .fontSize(13)
              .backgroundColor(IosTheme.ROW_HOVER_BG)
              .fontColor(IosTheme.FOREGROUND)
              .onClick(() => {
                this.reload();
              });
          }
          .width('100%')
          .padding({ top: 60 });
        } else {
          this.ThreadsSettingsCard(this.values as SettingsValues);
        }
        Text('Changes are written to the paired environment as soon as you make them.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private ChatBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column() {
          SettingsChoiceRow({
            title: 'Follow-up messages',
            subtitle: 'What sending while a turn is active does.',
            valueLabel: formatFollowUpBehaviorLabel(this.followUpBehavior),
            options: FOLLOW_UP_OPTIONS,
            onSelect: (id: string): void => {
              this.setFollowUpBehavior(id);
            },
          });
        }
        .width('100%')
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
        .borderRadius(SettingsTheme.CARD_RADIUS)
        .clip(true);
        Text('Stored on this device. It changes how the composer sends, not the environment.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  private schemeLabel(scheme: IosColorScheme): string {
    if (scheme === 'light') {
      return 'Light';
    }
    if (scheme === 'dark') {
      return 'Dark';
    }
    return 'System';
  }

  private setColorSchemePreference(scheme: IosColorScheme): void {
    this.colorSchemePreference = scheme;
    persistColorScheme(scheme);
    try {
      const ability: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      applyApplicationColorMode(scheme, ability.getApplicationContext());
    } catch (_caught) {
      // Tokens already applied; system chrome updates on next launch if this fails.
    }
    bumpAppearanceEpoch();
  }

  private currentLightTheme(): MobileThemeId {
    return normalizeMobileThemeId(this.lightThemeId);
  }

  private currentDarkTheme(): MobileThemeId {
    return normalizeMobileThemeId(this.darkThemeId);
  }

  private selectThemeForAppearance(appearance: 'light' | 'dark', themeId: MobileThemeId): void {
    if (appearance === 'light') {
      this.lightThemeId = themeId;
    } else {
      this.darkThemeId = themeId;
    }
    persistThemeForAppearance(appearance, themeId);
    this.themeAccentId = readStoredThemeAccent();
  }

  private selectThemeForBoth(themeId: MobileThemeId): void {
    this.lightThemeId = themeId;
    this.darkThemeId = themeId;
    this.themeAccentId = themeId;
    persistThemeForBothAppearances(themeId);
  }

  @Builder
  private ModePreviewPane(palette: MobileThemePalette, compact: boolean) {
    Column() {
      Row({ space: compact ? 2 : 3 }) {
        Column()
          .width(5)
          .height(5)
          .borderRadius(2.5)
          .backgroundColor(palette.primary);
        Column()
          .height(3)
          .layoutWeight(1)
          .borderRadius(1.5)
          .backgroundColor(palette.foregroundMuted);
      }
      .width('100%')
      .height(16)
      .padding({ left: compact ? 3 : 5, right: compact ? 3 : 5, top: 6 })
      .backgroundColor(palette.card)
      .alignItems(VerticalAlign.Center);

      Column() {
        Column({ space: 3 }) {
          Column()
            .width('72%')
            .height(5)
            .borderRadius(2.5)
            .backgroundColor(palette.subtleStrong);
          Column()
            .width('48%')
            .height(5)
            .borderRadius(2.5)
            .backgroundColor(palette.subtleStrong);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);

        Column({ space: 3 }) {
          Column()
            .width('78%')
            .height(10)
            .borderRadius(5)
            .backgroundColor(palette.userBubble);
          Column()
            .width('40%')
            .height(3)
            .borderRadius(1.5)
            .backgroundColor(palette.foregroundMuted);
        }
        .width('100%')
        .alignItems(HorizontalAlign.End)
        .padding({ bottom: 6 });
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: compact ? 3 : 5, right: compact ? 3 : 5, top: 6, bottom: 4 })
      .justifyContent(FlexAlign.SpaceBetween);
    }
    .layoutWeight(1)
    .height('100%')
    .backgroundColor(palette.screen)
    .clip(true);
  }

  @Builder
  private ModeCard(id: IosColorScheme) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.Bottom }) {
        Row() {
          if (id === 'system') {
            this.ModePreviewPane(themePreviewPalette(this.currentLightTheme(), false), true);
            this.ModePreviewPane(themePreviewPalette(this.currentDarkTheme(), true), true);
          } else if (id === 'light') {
            this.ModePreviewPane(themePreviewPalette(this.currentLightTheme(), false), false);
          } else {
            this.ModePreviewPane(themePreviewPalette(this.currentDarkTheme(), true), false);
          }
        }
        .width('100%')
        .height('100%')
        .borderRadius(11)
        .clip(true);

        Column()
          .width(16)
          .height(3)
          .borderRadius(1.5)
          .backgroundColor(IosTheme.FOREGROUND_MUTED)
          .margin({ bottom: 4 });
      }
      .width(56)
      .height(94)
      .padding(3)
      .borderRadius(16)
      .backgroundColor(IosTheme.DRAWER_BG)
      .border({ width: 1.5, color: IosTheme.BORDER });

      Text(this.schemeLabel(id))
        .fontSize(15)
        .fontWeight(this.colorSchemePreference === id ? FontWeight.Bold : FontWeight.Regular)
        .fontColor(this.colorSchemePreference === id ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .maxLines(1);
    }
    .layoutWeight(1)
    .padding({ top: 10, bottom: 10, left: 6, right: 6 })
    .borderRadius(24)
    .backgroundColor(this.colorSchemePreference === id ? IosTheme.SUBTLE_BG : SettingsTheme.GROUPED_CARD_BG)
    .border({
      width: this.colorSchemePreference === id ? 2 : 1,
      color: this.colorSchemePreference === id ? IosTheme.PRIMARY : IosTheme.BORDER,
    })
    .alignItems(HorizontalAlign.Center)
    .onClick((): void => {
      this.setColorSchemePreference(id);
    });
  }

  @Builder
  private ThemePreviewOrb(themeId: MobileThemeId, dark: boolean, selected: boolean) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          Row()
            .width('100%')
            .height('55%')
            .backgroundColor(themePreviewPalette(themeId, dark).screen);
          Row() {
            Column()
              .layoutWeight(1)
              .height('100%')
              .backgroundColor(themePreviewPalette(themeId, dark).userBubble);
            Column()
              .layoutWeight(1)
              .height('100%')
              .backgroundColor(themePreviewPalette(themeId, dark).primary);
          }
          .width('100%')
          .height('45%');
        }
        .width(52)
        .height(52)
        .borderRadius(26)
        .border({ width: 1, color: themePreviewPalette(themeId, dark).border })
        .clip(true);
      }
      .width(62)
      .height(62)
      .borderRadius(31)
      .border({ width: 3, color: selected ? IosTheme.PRIMARY : Color.Transparent });

      if (selected) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(dark ? $r('sys.symbol.moon') : $r('sys.symbol.sun_max'))
            .fontSize(11)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(20)
        .height(20)
        .borderRadius(10)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER });
      }
    }
    .width(62)
    .height(62)
    .onClick((): void => {
      this.selectThemeForAppearance(dark ? 'dark' : 'light', themeId);
    });
  }

  @Builder
  private ThemePackCard(opt: ThemeAccentOption) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        this.ThemePreviewOrb(opt.id, false, this.currentLightTheme() === opt.id);
        this.ThemePreviewOrb(opt.id, true, this.currentDarkTheme() === opt.id);
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 2, bottom: 2 });

      Text(opt.label)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 6, right: 6 });
    }
    .layoutWeight(1)
    .padding({ left: 8, right: 8, top: 14, bottom: 14 })
    .borderRadius(24)
    .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
    .border({
      width: (this.currentLightTheme() === opt.id && this.currentDarkTheme() === opt.id) ? 1.5 : 1,
      color: (this.currentLightTheme() === opt.id && this.currentDarkTheme() === opt.id) ? IosTheme.PRIMARY : IosTheme.BORDER,
    })
    .alignItems(HorizontalAlign.Start)
    .onClick((): void => {
      this.selectThemeForBoth(opt.id);
    });
  }

  @Builder
  private AppearanceBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Color scheme' });
          Row({ space: 10 }) {
            this.ModeCard('system');
            this.ModeCard('light');
            this.ModeCard('dark');
          }
          .width('100%');
        }
        .width('100%');

        Column({ space: 10 }) {
          SettingsSectionTitle({ title: 'Themes' });
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              this.ThemePackCard(MOBILE_THEME_OPTIONS[0]);
              this.ThemePackCard(MOBILE_THEME_OPTIONS[1]);
            }
            .width('100%');
            Row({ space: 12 }) {
              this.ThemePackCard(MOBILE_THEME_OPTIONS[2]);
              this.ThemePackCard(MOBILE_THEME_OPTIONS[3]);
            }
            .width('100%');
            Row({ space: 12 }) {
              this.ThemePackCard(MOBILE_THEME_OPTIONS[4]);
              this.ThemePackCard(MOBILE_THEME_OPTIONS[5]);
            }
            .width('100%');
          }
          .width('100%');
        }
        .width('100%');

        Column() {
          SettingsToggleRow({
            title: 'Large composer controls',
            subtitle: 'Bigger send and stop buttons in the composer.',
            checked: this.usesLargeControls,
            onChange: (next: boolean): void => {
              this.setUsesLargeControls(next);
            },
          });
        }
        .width('100%')
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
        .borderRadius(SettingsTheme.CARD_RADIUS)
        .clip(true);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 96 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private ProjectsBody() {
    Scroll() {
      Column({ space: 22 }) {
        if (this.projects.length === 0) {
          Column({ space: 6 }) {
            Text('No projects yet')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('Add projects on desktop; they appear here after the shell snapshot syncs.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 60 });
        } else {
          Column({ space: 8 }) {
            SettingsSectionTitle({ title: 'Projects' });
            Column() {
              ForEach(this.projects, (project: ProjectSummary, index: number) => {
                Column() {
                  SettingsInfoRow({
                    title: project.title.length > 0 ? project.title : project.id,
                    subtitle: project.workspaceRoot,
                  });
                  if (index < this.projects.length - 1) {
                    Divider()
                      .strokeWidth('1px')
                      .color(IosTheme.SEPARATOR)
                      .margin({ left: SettingsTheme.SEPARATOR_INSET });
                  }
                }
                .width('100%');
              }, (project: ProjectSummary): string => project.id);
            }
            .width('100%')
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .clip(true);
          }
          .width('100%');
        }
        Text('Project management stays on the desktop app.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private VoiceBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.DetailCard('On-device dictation', this.voiceRows());
        SettingsToggleRow({
          title: 'QA speech fixture',
          subtitle: 'Feed bundled Chinese PCM into Core Speech Kit (device QA only).',
          checked: this.voiceQaFixture,
          onChange: (next: boolean): void => {
            this.voiceQaFixture = next;
            AppStorage.setOrCreate('t3VoiceQaFixture', next);
          },
        });
        SettingsToggleRow({
          title: 'QA PR fixture',
          subtitle: 'Inject one open PR so review/comment can be exercised offline.',
          checked: this.prQaFixture,
          onChange: (next: boolean): void => {
            this.prQaFixture = next;
            AppStorage.setOrCreate('t3PrQaFixture', next);
          },
        });
        Text('Voice input starts from the composer’s microphone button. HarmonyOS asks for microphone access the first time you tap it. If you deny it, dictation stays unavailable until you enable Microphone for T3 Code in system Settings → Apps.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
        Text('Recognition uses Core Speech Kit on-device (zh-CN). Audio does not leave this device for dictation.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
        Text('Cloud Voice / iOS server-side voice features are not available on Harmony — on-device dictation only. Gap is intentional until a product decision.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }



  private async requestNotificationPermission(): Promise<void> {
    try {
      const ability: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const result: NotificationPermissionResult = await promptEnableNotification(ability);
      this.getUIContext().getPromptAction().showToast({ message: result.message });
    } catch (_caught) {
      try {
        this.getUIContext().getPromptAction().showToast({
          message: 'Could not request notification permission.',
        });
      } catch (__caught) {
      }
    }
  }

  private async smokeLocalLockNotification(): Promise<void> {
    try {
      const ability: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const permission: NotificationPermissionResult = await promptEnableNotification(ability);
      if (!permission.enabled) {
        this.getUIContext().getPromptAction().showToast({ message: permission.message });
        return;
      }
    } catch (_permCaught) {
    }
    const now: Date = new Date();
    const hh: string = `${now.getHours()}`.padStart(2, '0');
    const mm: string = `${now.getMinutes()}`.padStart(2, '0');
    const ss: string = `${now.getSeconds()}`.padStart(2, '0');
    const environmentId: string = this.phase === 'connected' ? this.environmentId.trim() : '';
    const threadId: string = environmentId.length > 0
      ? (AppStorage.get<string>('t3SelectedThreadId') ?? '').trim()
      : '';
    const ok: boolean = await publishLocalPushNotification({
      title: 'T3 Code',
      body: threadId.length > 0
        ? `Done: Smoke · ${hh}:${mm}:${ss}`
        : `Done: Smoke (no thread) · ${hh}:${mm}:${ss}`,
      threadId: threadId,
      environmentId: threadId.length > 0 ? environmentId : '',
    });
    try {
      this.getUIContext().getPromptAction().showToast({
        message: ok
          ? (threadId.length > 0
            ? 'Local notification published (tap opens selected thread).'
            : 'Local notification published (no selected thread for deep link).')
          : 'Local notification publish failed.',
      });
    } catch (_caught) {
    }
  }

  private async checkForTestUpdate(): Promise<void> {
    if (this.testUpdateChecking) {
      return;
    }
    this.testUpdateChecking = true;
    this.testUpdateMessage = '';
    const query = http.createHttp();
    try {
      const installed: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      const response: http.HttpResponse = await query.request(TEST_UPDATES_PAGE, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: UPDATE_REQUEST_TIMEOUT_MS,
        readTimeout: UPDATE_REQUEST_TIMEOUT_MS,
        usingCache: false,
        maxLimit: 65536,
      });
      const metadata: TestUpdateMetadata | null = response.responseCode === 200 && typeof response.result === 'string'
        ? readTestUpdateMetadata(response.result, installed.versionCode) : null;
      if (metadata === null) {
        this.testUpdateMessage = 'Could not read the published test version.';
      } else if (metadata.canUpdate) {
        this.testUpdateMessage = 'Test version ' + metadata.versionName + ' is available on ' + TEST_UPDATES_PAGE;
      } else {
        this.testUpdateMessage = 'This build is at or above the published test version (' + metadata.versionName + ').';
      }
    } catch (_error) {
      this.testUpdateMessage = 'Could not check for a test update. Try again later.';
    } finally {
      query.destroy();
      this.testUpdateChecking = false;
    }
  }

  @Builder
  private AboutBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.DetailCard('App', this.aboutRows());
        Column({ space: 8 }) {
          SettingsActionRow({
            title: this.testUpdateChecking ? 'Checking for test updates…' : 'Check for test updates',
            onTap: (): void => { void this.checkForTestUpdate(); },
          });
          if (this.testUpdateMessage.length > 0) {
            Text(this.testUpdateMessage)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_TERTIARY)
              .width('100%')
              .padding({ left: 12, right: 12, bottom: 10 });
          }
        }
        .width('100%')
        .borderRadius(12)
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG);
        Column() {
          SettingsActionRow({
            title: 'Open source license',
            onTap: (): void => { this.page = 'project-license'; },
          });
        }
        .width('100%')
        .borderRadius(12)
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG);
        Column({ space: 0 }) {
          SettingsActionRow({
            title: 'Request notification permission',
            onTap: (): void => {
              void this.requestNotificationPermission();
            },
          });
          SettingsActionRow({
            title: 'Smoke completion notification (deep link)',
            onTap: (): void => {
              void this.smokeLocalLockNotification();
            },
          });
        }
        .width('100%')
        .borderRadius(12)
        .clip(true)
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG);
        Text('Server details are read from server.getConfig on the paired environment.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  private startTabLabel(tab: string): string {
    if (tab === 'workflows') {
      return 'Workflows';
    }
    if (tab === 'pulls') {
      return 'Pull Requests';
    }
    if (tab === 'issues') {
      return 'Issues';
    }
    if (tab === 'usage') {
      return 'Usage';
    }
    return 'Threads';
  }

  private copyDiagnosticsReport(): void {
    const lines: string[] = [
      `appVersion: ${this.appVersion}`,
      `phase: ${this.phase}`,
      `serverUrl: ${this.serverUrl}`,
      `environmentId: ${this.environmentId}`,
      `serverVersion: ${this.serverVersion}`,
      `serverPlatform: ${this.serverPlatform}`,
      `protocolVersion: ${this.protocolVersion}`,
      `pushStatus: ${this.pushStatusLabel}`,
      `savedEnvironments: ${this.savedEnvironments.length}`,
      `wsHeartbeat: 10s ping / 30s timeout`,
      `timestamp: ${new Date().toISOString()}`,
    ];
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, lines.join('\n'));
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.getUIContext().getPromptAction().showToast({ message: 'Diagnostic report copied.' });
    } catch (_caught) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Failed to copy diagnostic report.' });
      } catch (__caught) {
      }
    }
  }

  @Builder
  private NotificationsBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Alerts' });
          Column() {
            SettingsToggleRow({
              title: 'Turn completion alerts',
              subtitle: 'Notify when an agent finishes a run while the app is in background.',
              checked: this.notifyOnTurnComplete,
              onChange: (next: boolean): void => {
                this.notifyOnTurnComplete = next;
                AppStorage.setOrCreate<boolean>('t3NotifyOnTurnComplete', next);
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsToggleRow({
              title: 'Approval requests',
              subtitle: 'Notify when an agent needs approval.',
              checked: this.notifyOnApprovalRequired,
              onChange: (next: boolean): void => {
                this.notifyOnApprovalRequired = next;
                AppStorage.setOrCreate<boolean>('t3NotifyOnApprovalRequired', next);
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsToggleRow({
              title: 'Input requests',
              subtitle: 'Notify when an agent needs an answer.',
              checked: this.notifyOnInput,
              onChange: (next: boolean): void => {
                this.notifyOnInput = next;
                AppStorage.setOrCreate<boolean>('t3NotifyOnInputRequired', next);
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsToggleRow({
              title: 'Turn failure alerts',
              subtitle: 'Notify when an agent run fails.',
              checked: this.notifyOnFailure,
              onChange: (next: boolean): void => {
                this.notifyOnFailure = next;
                AppStorage.setOrCreate<boolean>('t3NotifyOnFailure', next);
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsToggleRow({
              title: 'Live Activity (Ongoing Status)',
              subtitle: 'Keep an ongoing HarmonyOS status notification while an agent works in background.',
              checked: this.liveActivityEnabled,
              onChange: (next: boolean): void => {
                this.liveActivityEnabled = next;
                AppStorage.setOrCreate<boolean>('t3LiveActivityEnabled', next);
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');

        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Push delivery' });
          Text('Background alerts and ongoing status notifications are enabled automatically once notification permission is granted.').fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).padding(8);
          Column() {
            SettingsValueRow({
              label: 'Registration',
              value: this.pushStatusLabel.length > 0 ? this.pushStatusLabel : 'Checking…',
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsActionRow({
              title: 'Request notification permission',
              onTap: (): void => {
                void this.requestNotificationPermission();
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsActionRow({
              title: 'Send test notification (deep link)',
              onTap: (): void => {
                void this.smokeLocalLockNotification();
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  private availableStartTabOptions(): SettingsChoiceOption[] {
    const options: SettingsChoiceOption[] = [
      { id: 'threads', label: 'Threads' },
      { id: 'pulls', label: 'Pull Requests' },
      { id: 'issues', label: 'Issues' },
      { id: 'usage', label: 'Usage' },
      { id: 'workflows', label: 'Workflows' },
    ];
    const hidden: string[] = readWorkspaceNavigationPrefs(this.navigationPrefs).hidden;
    return options.filter((entry: SettingsChoiceOption): boolean => !hidden.includes(entry.id));
  }

  private updateWorkspaceNavigationPrefs(next: string): void {
    this.navigationPrefs = next;
    const startTab: string = resolveWorkspaceStartTab(next, this.defaultStartTab);
    if (startTab !== this.defaultStartTab) {
      this.defaultStartTab = startTab;
      AppStorage.setOrCreate<string>('t3DefaultStartTab', startTab);
    }
  }

  @Builder
  private NavigationTabControls(tab: string, position: number) {
    Row({ space: 6 }) {
      Text(this.startTabLabel(tab))
        .layoutWeight(1)
        .fontColor(IosTheme.FOREGROUND);
      Button('↑')
        .height(36)
        .enabled(position > 0)
        .accessibilityText('Move ' + this.startTabLabel(tab) + ' up')
        .onClick((): void => {
          this.updateWorkspaceNavigationPrefs(moveWorkspaceNavigationTab(this.navigationPrefs, tab, -1));
        });
      Button('↓')
        .height(36)
        .enabled(position < readWorkspaceNavigationPrefs(this.navigationPrefs).order.length - 1)
        .accessibilityText('Move ' + this.startTabLabel(tab) + ' down')
        .onClick((): void => {
          this.updateWorkspaceNavigationPrefs(moveWorkspaceNavigationTab(this.navigationPrefs, tab, 1));
        });
      if (tab !== 'threads') {
        Button(readWorkspaceNavigationPrefs(this.navigationPrefs).hidden.includes(tab) ? 'Show' : 'Hide')
          .height(36)
          .accessibilityText((readWorkspaceNavigationPrefs(this.navigationPrefs).hidden.includes(tab) ? 'Show ' : 'Hide ')
            + this.startTabLabel(tab))
          .onClick((): void => {
            const hidden: boolean = readWorkspaceNavigationPrefs(this.navigationPrefs).hidden.includes(tab);
            this.updateWorkspaceNavigationPrefs(setWorkspaceNavigationTabVisible(this.navigationPrefs, tab, hidden));
          });
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 4, bottom: 4 });
  }

  @Builder
  private NavigationBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Workspace' });
          Column() {
            SettingsChoiceRow({
              title: 'Default start tab',
              subtitle: 'Tab shown first when opening the app.',
              valueLabel: this.startTabLabel(this.defaultStartTab),
              options: this.availableStartTabOptions(),
              onSelect: (id: string): void => {
                const startTab: string = resolveWorkspaceStartTab(this.navigationPrefs, id);
                this.defaultStartTab = startTab;
                AppStorage.setOrCreate<string>('t3DefaultStartTab', startTab);
              },
            });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsToggleRow({
              title: 'List swipe actions',
              subtitle: 'Enable left and right swipe shortcuts on the thread list.',
              checked: this.swipeGesturesEnabled,
              onChange: (next: boolean): void => {
                this.swipeGesturesEnabled = next;
                AppStorage.setOrCreate<boolean>('t3SwipeGesturesEnabled', next);
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Bottom navigation tabs' });
          Column() {
            ForEach(readWorkspaceNavigationPrefs(this.navigationPrefs).order,
              (tab: string, position: number) => {
                this.NavigationTabControls(tab, position);
              },
              (tab: string, position: number): string => tab + ':' + position);
            SettingsActionRow({
              title: 'Reset tabs',
              onTap: (): void => {
                this.updateWorkspaceNavigationPrefs(WORKSPACE_NAVIGATION_DEFAULTS);
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private ClientStorageBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'On-device state' });
          Column() {
            SettingsValueRow({ label: 'Saved environments', value: `${this.savedEnvironments.length}` });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Archived threads', value: `${this.archivedCount}` });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Theme accent', value: this.themeAccentId });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');

        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Maintenance' });
          Column() {
            SettingsActionRow({
              title: 'Reset local appearance & chat defaults',
              onTap: (): void => {
                this.followUpBehavior = 'queue';
                this.usesLargeControls = false;
                AppStorage.setOrCreate<string>(FOLLOW_UP_BEHAVIOR_KEY, 'queue');
                AppStorage.setOrCreate<boolean>(LARGE_CONTROLS_KEY, false);
                this.onFollowUpBehaviorChange('queue');
                this.onUsesLargeControlsChange(false);
                this.storageFeedback = 'Local appearance and chat defaults restored.';
              },
            });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');

        if (this.storageFeedback.length > 0) {
          Text(this.storageFeedback)
            .fontSize(13)
            .fontColor(IosTheme.PRIMARY)
            .width('100%')
            .padding({ left: 8, right: 8 });
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private ScheduledTaskEditor(base: ScheduledTaskEditBase) {
    Column({ space: 12 }) {
      Text(this.scheduledEditReview ? 'Review paused task edit' : 'Edit paused task')
        .fontSize(18).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND).width('100%');
      Text(`${this.hostLabel()} · ${this.projectTitleForId(base.projectId)}`)
        .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
      Text(`Target: new thread · project root · ${base.instanceId} / ${base.model}`)
        .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
      if (this.scheduledEditReview) {
        Text(`Title: ${base.title} → ${this.scheduledEditTitle.trim()}`)
          .fontSize(14).fontColor(IosTheme.FOREGROUND).width('100%');
        Text(`Interval: ${base.everyMs / 60000} → ${this.scheduledEditMinutes} minutes`)
          .fontSize(14).fontColor(IosTheme.FOREGROUND).width('100%');
        Text('The task remains paused. This does not run it, and the prompt and target do not change.')
          .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
      } else {
        TextInput({ text: this.scheduledEditTitle, placeholder: 'Task title' }).maxLength(1024).width('100%')
          .onChange((value: string): void => { this.scheduledEditTitle = value; });
        TextInput({ text: this.scheduledEditMinutes, placeholder: 'Interval in whole minutes' })
          .type(InputType.Number).maxLength(11).width('100%')
          .onChange((value: string): void => { this.scheduledEditMinutes = value; });
      }
      if (this.scheduledEditError.length > 0) {
        Text(this.scheduledEditError).fontSize(13).fontColor(IosTheme.DANGER_FG).width('100%');
      }
      if (this.scheduledEditReview) {
        Button(this.scheduledEditBusy ? 'Saving…' : 'Save paused task')
          .enabled(this.scheduledEditValid()).width('100%').onClick((): void => { void this.confirmScheduledEdit(); });
      } else {
        Button('Review edit').enabled(this.scheduledEditValid()).width('100%')
          .onClick((): void => { this.scheduledEditReview = true; });
      }
      Blank();
    }.width('100%').layoutWeight(1).padding(16);
  }

  @Builder
  private ScheduledTasksBody() {
    Scroll() {
      Column({ space: 16 }) {
        if (this.scheduledTasksTimeZone.length > 0) {
          Text(`Server time zone: ${this.scheduledTasksTimeZone}`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%')
            .padding({ left: 4, right: 4 });
        }
        if (this.scheduledTaskFeedback.length > 0) {
          Text(this.scheduledTaskFeedback)
            .fontSize(13)
            .fontColor(IosTheme.PRIMARY)
            .width('100%')
            .padding({ left: 4, right: 4 });
        }
        if (this.scheduledTasksError.length > 0) {
          Row({ space: 8 }) {
            Text(this.scheduledTasksError)
              .fontSize(12)
              .fontColor(IosTheme.DANGER_FG)
              .layoutWeight(1);
            Text('Retry')
              .fontSize(12)
              .fontColor(IosTheme.PRIMARY)
              .onClick(() => {
                this.stopScheduledTasksStore();
                this.startScheduledTasksStore();
              });
          }
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor(IosTheme.DANGER_BG);
        }
        if (this.scheduledTasksLoading && this.scheduledTasks.length === 0) {
          Row({ space: 8 }) {
            LoadingProgress().width(18).height(18).color(IosTheme.FOREGROUND_MUTED);
            Text('Loading scheduled tasks…')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          .width('100%')
          .padding({ top: 36 })
          .justifyContent(FlexAlign.Center);
        } else if (this.scheduledTasks.length === 0) {
          Column({ space: 6 }) {
            Text(this.client === null ? 'Not connected' : 'No scheduled tasks')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text(this.client === null
              ? 'Connect to an environment to manage scheduled tasks.'
              : 'Recurring prompts and webhook automations configured on this environment appear here.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 56, left: 16, right: 16 });
        } else {
          ForEach(this.scheduledTasks, (task: ScheduledTaskView) => {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(task.title.length > 0 ? task.title : 'Untitled task')
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(IosTheme.FOREGROUND)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                  Text(`${task.scheduleSummary} · ${this.projectTitleForId(task.projectId)}`)
                    .fontSize(12)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start);

                Toggle({ type: ToggleType.Switch, isOn: task.enabled })
                  .selectedColor(IosTheme.PRIMARY)
                  .enabled(this.scheduledTaskActionBusyId.length === 0 && task.blockedByPolicy.length === 0)
                  .onChange((isOn: boolean) => {
                    if (isOn !== task.enabled) {
                      void this.toggleScheduledTaskEnabled(task, isOn);
                    }
                  });
              }
              .width('100%')
              .alignItems(VerticalAlign.Center);

              if (task.prompt.length > 0) {
                Text(task.prompt)
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%');
              }

              Row({ space: 8 }) {
                if (task.lastRunAt.length > 0) {
                  Text(`Last: ${task.lastRunStatus || 'done'} (${formatRelativeTimeLabel(task.lastRunAt)})`)
                    .fontSize(11)
                    .fontColor(task.lastRunStatus === 'failed' ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_TERTIARY);
                } else {
                  Text(`Runs: ${task.runCount}`)
                    .fontSize(11)
                    .fontColor(IosTheme.FOREGROUND_TERTIARY);
                }
                if (task.nextRunAt.length > 0 && task.enabled) {
                  Text(`· Next: ${task.nextRunAt.substring(0, 16).replace('T', ' ')}`)
                    .fontSize(11)
                    .fontColor(IosTheme.FOREGROUND_TERTIARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1);
                } else {
                  Blank();
                }
              }
              .width('100%');

              if (task.lastRunError.length > 0) {
                Text(task.lastRunError)
                  .fontSize(11)
                  .fontColor(IosTheme.DANGER_FG)
                  .maxLines(2)
                  .width('100%');
              }

              Row({ space: 8 }) {
                Button(this.scheduledTaskActionBusyId === task.id ? 'Running…' : 'Run now')
                  .height(30)
                  .fontSize(12)
                  .fontColor(IosTheme.PRIMARY_FOREGROUND)
                  .backgroundColor(IosTheme.PRIMARY)
                  .borderRadius(8)
                  .enabled(this.scheduledTaskActionBusyId.length === 0 && task.blockedByPolicy.length === 0)
                  .onClick(() => {
                    void this.runScheduledTaskNow(task);
                  });
                if (task.editBase !== null && this.projectIsKnownForSchedule(task.projectId)) {
                  Button('Edit').height(30).fontSize(12)
                    .enabled(this.scheduledTaskActionBusyId.length === 0)
                    .onClick((): void => { this.startScheduledEditor(task); });
                }
                Button('Delete')
                  .height(30)
                  .fontSize(12)
                  .fontColor(IosTheme.DANGER_FG)
                  .backgroundColor(IosTheme.DANGER_BG)
                  .borderRadius(8)
                  .enabled(this.scheduledTaskActionBusyId.length === 0)
                  .onClick(() => {
                    void this.deleteScheduledTask(task);
                  });
              }
              .width('100%');
            }
            .width('100%')
            .padding(14)
            .borderRadius(SettingsTheme.CARD_RADIUS)
            .backgroundColor(SettingsTheme.GROUPED_CARD_BG);
          }, (task: ScheduledTaskView): string =>
            `${task.id}:${task.enabled ? '1' : '0'}:${task.lastRunAt}:${task.runCount}:${task.nextRunAt}:${task.editBase?.updatedAt ?? ''}`);
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private WorktreesSettingsCard(values: SettingsValues) {
    Column({ space: 8 }) {
      SettingsSectionTitle({ title: 'New worktrees' });
      Column() {
        SettingsChoiceRow({
          title: 'Default workspace',
          subtitle: 'Whether new threads run in the local checkout or an isolated Git worktree.',
          valueLabel: formatThreadEnvModeLabel(values.defaultThreadEnvMode),
          options: THREAD_ENV_MODE_OPTIONS,
          rowEnabled: this.savingSetting.length === 0,
          onSelect: (id: string): void => {
            this.writeThreadEnvMode(id);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Start new worktrees from origin',
          subtitle: 'Fetch and branch from the remote tracking branch instead of local HEAD.',
          checked: values.newWorktreesStartFromOrigin,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeNewWorktreesStartFromOrigin(next);
          },
        });
        this.SettingsCardDivider();
        SettingsChoiceRow({
          title: 'Submodules',
          subtitle: 'How Git submodules are initialized in newly created worktrees.',
          valueLabel: formatWorktreeSubmodulesLabel(values.worktreeSubmodules),
          options: WORKTREE_SUBMODULES_OPTIONS,
          rowEnabled: this.savingSetting.length === 0,
          onSelect: (id: string): void => {
            this.writeWorktreeSubmodules(id);
          },
        });
        this.SettingsCardDivider();
        SettingsToggleRow({
          title: 'Auto-pull before starting',
          subtitle: 'Pull latest upstream changes before starting work on clean branches.',
          checked: values.defaultAutoPull,
          rowEnabled: this.savingSetting.length === 0,
          onChange: (next: boolean): void => {
            this.writeDefaultAutoPull(next);
          },
        });
      }
      .width('100%')
      .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(SettingsTheme.CARD_RADIUS)
      .clip(true);
    }
    .width('100%');
  }

  @Builder
  private WorktreesBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();
        WorktreeInventoryView({
          client: this.client,
          ownerId: this.environmentId,
          permissionExpiresAt: this.credentialExpiresAtMs,
          projects: this.projects,
        });
        this.WriteErrorBanner();
        if (this.values === null) {
          Column({ space: 6 }) {
            Text(this.settingsError.length > 0 ? 'Could not read settings' : 'Not connected')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text(this.settingsError.length > 0
              ? this.settingsError
              : 'Connect to an environment to configure worktree defaults.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          }
          .width('100%')
          .padding({ top: 60 });
        } else {
          this.WorktreesSettingsCard(this.values as SettingsValues);
        }
        Text('Worktree defaults sync immediately to the paired environment.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 4, right: 4 });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private DiagnosticsBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          SettingsSectionTitle({ title: 'Connection & runtime' });
          Column() {
            SettingsValueRow({ label: 'Connection phase', value: formatConnectionPhaseLabel(this.phase) });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Server host', value: formatHostLabel(this.serverUrl) });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Server version', value: this.serverVersion.length > 0 ? this.serverVersion : '—' });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Protocol version', value: this.protocolVersion > 0 ? `v${this.protocolVersion}` : '—' });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'WebSocket heartbeat', value: '10s ping / 30s timeout' });
            Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: SettingsTheme.SEPARATOR_INSET });
            SettingsValueRow({ label: 'Push status', value: this.pushStatusLabel.length > 0 ? this.pushStatusLabel : '—' });
          }
          .width('100%')
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .borderRadius(SettingsTheme.CARD_RADIUS)
          .clip(true);
        }
        .width('100%');

        Column() {
          SettingsActionRow({
            title: 'Copy diagnostic report',
            onTap: (): void => {
              this.copyDiagnosticsReport();
            },
          });
        }
        .width('100%')
        .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
        .borderRadius(SettingsTheme.CARD_RADIUS)
        .clip(true);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  build() {
    Column() {
      this.PageHeader();
      if (this.page === 'list' && this.searchVisible) {
        this.SearchBar();
      }
      if (this.page === 'list') {
        this.ListBody();
      } else if (this.page === 'environment') {
        this.EnvironmentBody();
      } else if (this.page === 'environment-detail') {
        this.EnvironmentDetailBody();
      } else if (this.page === 'notifications') {
        this.NotificationsBody();
      } else if (this.page === 'navigation') {
        this.NavigationBody();
      } else if (this.page === 'storage') {
        this.ClientStorageBody();
      } else if (this.page === 'diagnostics') {
        this.DiagnosticsBody();
      } else if (this.page === 'providers') {
        this.ProvidersBody();
      } else if (this.page === 'threads') {
        this.ThreadsBody();
      } else if (this.page === 'scheduled-tasks') {
        if (this.scheduledEditBase !== null) {
          this.ScheduledTaskEditor(this.scheduledEditBase);
        } else {
          this.ScheduledTasksBody();
        }
      } else if (this.page === 'projects') {
        this.ProjectsBody();
      } else if (this.page === 'workflows') {
        WorkflowsReadView({
          client: this.client,
          online: this.phase === 'connected',
          registerBack: (handler: (() => boolean) | null): void => { this.workflowBack = handler; },
        });
      } else if (this.page === 'worktrees') {
        this.WorktreesBody();
      } else if (this.page === 'voice') {
        this.VoiceBody();
      } else if (this.page === 'appearance') {
        this.AppearanceBody();
      } else if (this.page === 'language') {
        Scroll() {
          Column({ space: 16 }) {
            AppLanguageSettings();
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 28 });
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off);
      } else if (this.page === 'chat') {
        this.ChatBody();
      } else if (this.page === 'project-license') {
        ProjectLicenseView({ chinese: false });
      } else {
        this.AboutBody();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
