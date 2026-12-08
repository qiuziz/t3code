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

import { bundleManager } from '@kit.AbilityKit';
import { RpcClient } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import { ProjectSummary } from '../state/ThreadStore';
import { ServerSettingsPatch, SettingsStore } from '../state/SettingsStore';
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
  persistColorScheme,
  persistThemeAccent,
  readStoredColorScheme,
  readStoredThemeAccent,
  THEME_ACCENT_OPTIONS,
  ThemeAccentId,
  ThemeAccentOption,
} from './components/AppearancePrefs';
import { common } from '@kit.AbilityKit';
import { IosColorScheme } from './components/IosTheme';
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
  formatHostLabel,
  formatRuntimeModeLabel,
  formatStreamingChoiceLabel,
} from './SettingsModel';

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
  /**
   * The connected RPC client. Not a @Prop: class instances passed at construction stay
   * stable across renders; the workspace owner recreates SettingsView on reconnect.
   */
  client: RpcClient | null = null;

  @Prop serverUrl: string = '';
  @Prop environmentId: string = '';
  @Prop credentialExpiresAtMs: number = 0;
  @Prop phase: string = 'idle';
  @Prop @Watch('onProjectsChanged') projects: ProjectSummary[] = [];
  /** Archived threads the workspace owner knows about; shown on the Archive row. */
  @Prop @Watch('onProjectsChanged') archivedCount: number = 0;
  @Prop savedEnvironments: SavedEnvironmentSummary[] = [];
  @Prop pushStatusLabel: string = '';

  @State page: string = 'list';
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
  @State pushTokenQaExport: string = '';
  @StorageLink('t3AppearanceDark') appearanceDark: boolean = false;
  @StorageLink('t3ThemeAccent') themeAccentId: string = 't3-code';

  onSwitchConnection: () => void = (): void => {};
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
  /** Older replies must not overwrite a newer optimistic value or its rollback. */
  private writeSequence: number = 0;

  aboutToAppear(): void {
    this.appVersion = readAppVersion();
    this.followUpBehavior = readFollowUpBehavior();
    this.usesLargeControls = AppStorage.get<boolean>(LARGE_CONTROLS_KEY) === true;
    this.colorSchemePreference = readStoredColorScheme();
    this.voiceQaFixture = AppStorage.get<boolean>('t3VoiceQaFixture') === true;
    this.prQaFixture = AppStorage.get<boolean>('t3PrQaFixture') === true;
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.rebuildSections();
    this.reload();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
  }

  private handleInnerBack(): boolean {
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
      environmentLabel: this.environmentId.length > 0 ? this.hostLabel() : '',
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
    if (page === 'environment' || page === 'providers' || page === 'threads' ||
      page === 'projects' || page === 'voice' || page === 'appearance' || page === 'chat' ||
      page === 'about') {
      this.page = page;
    }
  }

  private pageTitle(): string {
    if (this.page === 'environment') {
      return 'Environments';
    }
    if (this.page === 'providers') {
      return 'Providers';
    }
    if (this.page === 'threads') {
      return 'Threads';
    }
    if (this.page === 'projects') {
      return 'Projects';
    }
    if (this.page === 'voice') {
      return 'Voice';
    }
    if (this.page === 'appearance') {
      return 'Appearance';
    }
    if (this.page === 'chat') {
      return 'Chat';
    }
    if (this.page === 'about') {
      return 'About';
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
        .accessibilityText('Back')
        .onClick(() => {
          this.page = 'list';
        });
      }
      Text(this.pageTitle())
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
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
        TextInput({ placeholder: 'Search settings', text: this.searchQuery })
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
        SettingsSectionTitle({ title: section.title });
      }
      Column() {
        ForEach(section.rows, (row: SettingsListRow, index: number) => {
          Column() {
            SettingsGroupRow({
              icon: row.icon,
              label: row.label,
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
      .padding({ left: 16, right: 16, top: 4, bottom: 32 });
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top);
  }

  @Builder
  private EnvironmentBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.StatusStrip();

        Column({ space: 8 }) {
          Text('Saved on this device')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
          if (this.savedEnvironments.length === 0) {
            Text('No environments paired yet. Add one to keep several hosts and switch between them.')
              .fontSize(14)
              .fontColor(IosTheme.FOREGROUND_TERTIARY)
              .width('100%');
          } else {
            Column({ space: 0 }) {
              ForEach(this.savedEnvironments, (env: SavedEnvironmentSummary) => {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(env.label.length > 0 ? env.label : env.httpBaseUrl)
                      .fontSize(16)
                      .fontColor(IosTheme.FOREGROUND)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%');
                    Text(env.httpBaseUrl)
                      .fontSize(12)
                      .fontColor(IosTheme.FOREGROUND_MUTED)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%');
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start);

                  if (env.environmentId === this.environmentId) {
                    Text('Active')
                      .fontSize(12)
                      .fontColor(IosTheme.PRIMARY)
                      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .backgroundColor(IosTheme.SUBTLE_BG)
                      .borderRadius(8);
                  } else {
                    Text('Switch')
                      .fontSize(12)
                      .fontColor(IosTheme.PRIMARY_FOREGROUND)
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .backgroundColor(IosTheme.PRIMARY)
                      .borderRadius(8)
                      .onClick(() => {
                        this.onSelectSavedEnvironment(env.environmentId);
                      });
                  }
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                .onClick(() => {
                  if (env.environmentId !== this.environmentId) {
                    this.onSelectSavedEnvironment(env.environmentId);
                  }
                });
              }, (env: SavedEnvironmentSummary): string => env.environmentId);
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(14)
            .clip(true);
          }
        }
        .width('100%');

        this.DetailCard('Active connection', this.environmentRows());
        Column({ space: 10 }) {
          Button('Add environment')
            .width('100%')
            .height(44)
            .fontSize(16)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .onClick(() => {
              this.onSwitchConnection();
            });
          Text('Pair another host without removing the ones already saved. Switching reconnects to that environment.')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .width('100%');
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

  @Builder
  SchemeChip(id: string) {
    Button(this.schemeLabel(id as IosColorScheme))
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colorSchemePreference === id ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
      .backgroundColor(this.colorSchemePreference === id ? IosTheme.PRIMARY : SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(10)
      .height(40)
      .layoutWeight(1)
      .onClick((): void => {
        this.setColorSchemePreference(id as IosColorScheme);
      });
  }

  private setThemeAccentPreference(accentId: ThemeAccentId): void {
    this.themeAccentId = accentId;
    persistThemeAccent(accentId);
  }

  @Builder
  AccentChip(opt: ThemeAccentOption) {
    Button(opt.label)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.themeAccentId === opt.id ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
      .backgroundColor(this.themeAccentId === opt.id ? IosTheme.PRIMARY : SettingsTheme.GROUPED_CARD_BG)
      .borderRadius(10)
      .height(36)
      .padding({ left: 12, right: 12 })
      .margin({ right: 8, bottom: 8 })
      .onClick((): void => {
        this.setThemeAccentPreference(opt.id);
      });
  }

  @Builder
  private AppearanceBody() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 0 }) {
          SettingsSectionTitle({ title: 'Theme' });
          Row({ space: 8 }) {
            this.SchemeChip('system');
            this.SchemeChip('light');
            this.SchemeChip('dark');
          }
          .width('100%')
          .padding({ left: 4, right: 4, bottom: 8 });
        }
        .width('100%');

        Column({ space: 0 }) {
          SettingsSectionTitle({ title: 'Accent' });
          Row({ space: 0 }) {
            ForEach(THEME_ACCENT_OPTIONS, (opt: ThemeAccentOption) => {
              this.AccentChip(opt);
            }, (opt: ThemeAccentOption): string => opt.id);
          }
          .width('100%')
          .padding({ left: 4, right: 4, bottom: 8 });
          Text('Accent remints primary actions plus subtle surfaces, borders, and status sky (Cyan/Teal/Orange/Fuchsia). Material You / full uniwind packs still pending.')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .width('100%')
            .padding({ left: 4, right: 4, bottom: 8 });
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
        Text('Theme and controls are stored on this device. Dark tokens follow the iOS uniwind dark variant.')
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

  private async copyPushToken(): Promise<void> {
    const token: string = getCachedPushRegistrationSnapshot().token;
    if (token.length === 0) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'No AGC Push token on this device yet.' });
      } catch (_caught) {
      }
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, token);
      await pasteboard.getSystemPasteboard().setData(data);
      this.pushTokenQaExport = token;
      this.getUIContext().getPromptAction().showToast({ message: `Copied push token (${token.length} chars).` });
    } catch (_caught) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Could not copy push token.' });
      } catch (__caught) {
      }
    }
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
    const threadId: string = (AppStorage.get<string>('t3SelectedThreadId') ?? '').trim();
    const ok: boolean = await publishLocalPushNotification({
      title: 'T3 Code',
      body: threadId.length > 0
        ? `Done: Smoke · ${hh}:${mm}:${ss}`
        : `Done: Smoke (no thread) · ${hh}:${mm}:${ss}`,
      threadId: threadId,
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

  @Builder
  private AboutBody() {
    Scroll() {
      Column({ space: 22 }) {
        this.DetailCard('App', this.aboutRows());
        Column({ space: 0 }) {
          SettingsActionRow({
            title: 'Copy AGC Push token',
            onTap: (): void => {
              void this.copyPushToken();
            },
          });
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
        if (this.pushTokenQaExport.length > 0) {
          Text(this.pushTokenQaExport)
            .fontSize(10)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .width('100%')
            .padding({ left: 4, right: 4, top: 8 })
            .copyOption(CopyOptions.LocalDevice)
            .accessibilityText('qa-push-token');
        }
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
      } else if (this.page === 'providers') {
        this.ProvidersBody();
      } else if (this.page === 'threads') {
        this.ThreadsBody();
      } else if (this.page === 'projects') {
        this.ProjectsBody();
      } else if (this.page === 'voice') {
        this.VoiceBody();
      } else if (this.page === 'appearance') {
        this.AppearanceBody();
      } else if (this.page === 'chat') {
        this.ChatBody();
      } else {
        this.AboutBody();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
