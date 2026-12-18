import { threadBodyFontVp, THREAD_SYSTEM_FONT_SCALE_KEY } from './components/ThreadChromePresentation';
import { KeyCode } from '@kit.InputKit';
import {
  ComposerModelControl,
  ModelOptionItem,
  ModelSelectionPayload,
  resolveCurrentModelOption,
} from './components/ComposerModelControl';
import { formatErrorMessage } from '../model/ViewModels';
import { IosTheme } from './components/IosTheme';
import { ComposerAttachmentButton } from './components/ComposerAttachmentButton';
import { ComposerContextChipItem, ComposerContextChips } from './components/ComposerContextChips';
import { ComposerSurface, ComposerTokens } from './components/ComposerSurface';
import { ModelPickerSheet } from './components/ModelPickerSheet';
import {
  ComposerSlashItem,
  ComposerSlashSheet,
  slashInsertionText,
  slashPopoverMode,
  shouldShowSlashPopover,
} from './components/ComposerSlashSheet';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import { VoiceInputButton } from './components/VoiceInputButton';
import { VoiceDraftSnapshot } from '../voice/VoiceInputTypes';
import { RpcClient } from '../rpc/RpcClient';
import {
  DraftLaunchWorkspace,
  DraftWorkspaceRef,
  DraftWorkspaceSelection,
  DraftWorkspaceSnapshot,
  DraftWorkspaceStore,
} from '../state/DraftWorkspaceStore';
import { DraftWorkspaceBar } from './components/DraftWorkspaceBar';
import { DraftWorkspaceBranchSheet } from './components/DraftWorkspaceBranchSheet';

/**
 * The new-task draft. The prompt is only sent when the user submits, so the
 * project and the model can still be changed before the thread exists.
 */
@Component
export struct NewTaskDraft {
  @Prop projectTitle: string = '';
  @Prop environmentLabel: string = '';
  @Prop modelOptions: ModelOptionItem[] = [];
  @Prop selectedModel: ModelSelectionPayload | null = null;
  @Prop selectedModelLabel: string = '';
  /** Skills / slash commands for the Skills panel (from server.getConfig). */
  @Prop slashItems: ComposerSlashItem[] = [];
  @Prop selectedModelProvider: string = '';
  @Prop runtimeMode: string = 'full-access';
  @Prop submitting: boolean = false;
  @Prop @Watch('onInitialDraftTextChanged') initialDraftText: string = '';
  @Prop contextChips: ComposerContextChipItem[] = [];
  @Prop supportsFiles: boolean = true;
  @Prop canBrowseWorkspace: boolean = false;
  @Prop usesLargeControls: boolean = false;
  /** The draft project's checkout path; empty means no project is bound. */
  @Prop @Watch('onWorkspaceContextChanged') projectRoot: string = '';
  /** The persisted draft id, so each draft keeps its own branch choice. */
  @Prop @Watch('onWorkspaceContextChanged') draftId: string = '';
  /** A reconnect swaps the client behind `resolveClient`; this makes the refs reload. */
  @Prop @Watch('onWorkspaceContextChanged') connectionEpoch: number = 0;
  /** A branch/mode restored from persistence when the draft reopens; null starts fresh. */
  @Prop @Watch('onWorkspaceContextChanged') initialWorkspace: DraftWorkspaceSelection | null = null;
  /**
   * Project/server defaults (`defaultThreadEnvMode`, `newWorktreesStartFromOrigin`).
   * They only seed a draft with no explicit choice and no persisted selection, so
   * wiring them late cannot undo what the user already picked.
   */
  @Prop @Watch('onWorkspaceDefaultsChanged') defaultWorkspaceMode: string = 'local';
  @Prop @Watch('onWorkspaceDefaultsChanged') defaultStartFromOrigin: boolean = false;
  /**
   * Whether the parent passes the workspace to launch. Until it does, the
   * checkout label stays static so a worktree choice can never silently become a
   * project-root launch.
   */
  @Prop workspaceLaunchSupported: boolean = false;
  @Prop triageProjectLocked: boolean = false;

  @State draftText: string = '';
  @State failureMessage: string = '';
  @State voiceActive: boolean = false;
  @State voiceBusy: boolean = false;
  @State voiceError: string = '';
  @State editorFocused: boolean = false;
  @StorageProp(THREAD_SYSTEM_FONT_SCALE_KEY) threadSystemFontScale: number = 1;
  /** One sheet host: 'model' or 'branch'; empty while closed. */
  @State activeSheet: string = '';
  @State sheetVisible: boolean = false;
  /** Glass //$ popover above composer (not bindSheet). */
  @State showSlashPopover: boolean = false;
  @State branchSheetError: string = '';
  @State workspaceMode: string = 'local';
  @State workspaceLabel: string = 'Current checkout';
  @State branchLabel: string = '';
  @State workspaceRefs: DraftWorkspaceRef[] = [];
  @State workspaceLoading: boolean = false;
  @State workspaceSwitching: string = '';
  @State workspaceError: string = '';
  @State workspaceIsRepo: boolean = false;
  @State workspaceIsRepoKnown: boolean = false;
  @State workspaceSelectedBranch: string = '';
  @State workspaceStartFromOrigin: boolean = false;
  @State workspaceRefTotal: number = 0;
  @State workspaceHasMore: boolean = false;
  @State workspaceLoadingMore: boolean = false;

  private readonly draftController: TextAreaController = new TextAreaController();
  // -1 until the editor reports a caret; dictation then appends instead of replacing the start.
  private draftSelectionStart: number = -1;
  private draftSelectionEnd: number = -1;
  private pendingVoiceCaret: number = -1;
  private lastSyncedInitialDraft: string = '';
  private lastEmittedDraftText: string = '';
  private workspaceStore: DraftWorkspaceStore | null = null;
  private workspaceHandler: (() => void) | null = null;
  /** Guards against re-applying an unchanged persisted seed on every parent render. */
  private lastWorkspaceSeedKey: string = '';

  /**
   * Resolves the live RPC client instead of capturing it, so a reconnect while
   * the draft stays mounted reaches the same workspace store.
   */
  resolveClient: () => RpcClient | null = (): RpcClient | null => null;

  onSelectProject: () => void = (): void => {};
  /** iOS DraftEnvironmentControl onChooseEnvironment (NewTaskDraftScreen.tsx:775-781). */
  onChooseEnvironment: () => void = (): void => {};
  @Prop canChooseEnvironment: boolean = false;
  onBrowseWorkspace: () => void = (): void => {};
  onSelectModel: (selection: ModelSelectionPayload) => void =
    (_selection: ModelSelectionPayload): void => {};
  onToggleFavoriteModel: (option: ModelOptionItem) => void =
    (_option: ModelOptionItem): void => {};
  onToggleHiddenModel: (option: ModelOptionItem) => void =
    (_option: ModelOptionItem): void => {};
  onRefreshModelCatalog: () => void = (): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onSubmit: (text: string) => Promise<void> = async (_text: string): Promise<void> => {};
  /**
   * The workspace-aware submit. Used instead of `onSubmit` only once the parent
   * declares `workspaceLaunchSupported`; until then the draft keeps the old path.
   */
  onSubmitWithWorkspace: (text: string, workspace: DraftLaunchWorkspace | null) => Promise<void> =
    async (_text: string, _workspace: DraftLaunchWorkspace | null): Promise<void> => {};
  onDismiss: () => void = (): void => {};
  onDraftTextChange: (text: string) => void = (_text: string): void => {};
  /** Reports an explicit workspace choice so the parent can persist it with the draft. */
  onWorkspaceSelectionChange: (selection: DraftWorkspaceSelection) => void =
    (_selection: DraftWorkspaceSelection): void => {};
  onPickMedia: () => Promise<void> = async (): Promise<void> => {};
  onPickFiles: () => Promise<void> = async (): Promise<void> => {};
  onPressContextChip: (chip: ComposerContextChipItem) => void =
    (_chip: ComposerContextChipItem): void => {};
  onRemoveContextChip: (chip: ComposerContextChipItem) => void =
    (_chip: ComposerContextChipItem): void => {};

  aboutToAppear(): void {
    this.lastSyncedInitialDraft = this.initialDraftText;
    if (this.initialDraftText.length > 0 && this.draftText.length === 0) {
      this.draftText = this.initialDraftText;
      this.lastEmittedDraftText = this.initialDraftText;
      this.draftSelectionStart = this.initialDraftText.length;
      this.draftSelectionEnd = this.initialDraftText.length;
    }
    this.workspaceStore = new DraftWorkspaceStore(this.resolveClient);
    this.workspaceHandler = (): void => {
      this.syncWorkspace();
    };
    this.workspaceStore.onChange(this.workspaceHandler);
    this.bindWorkspace();
  }

  aboutToDisappear(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store !== null) {
      if (this.workspaceHandler !== null) {
        store.removeChangeHandler(this.workspaceHandler);
      }
      store.dispose();
      this.workspaceStore = null;
    }
    this.workspaceHandler = null;
  }

  onWorkspaceContextChanged(): void {
    this.bindWorkspace();
  }

  onWorkspaceDefaultsChanged(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store !== null) {
      store.setDefaults(this.defaultWorkspaceMode, this.defaultStartFromOrigin);
    }
  }

  private workspaceSeedKey(): string {
    const restored: DraftWorkspaceSelection | null = this.initialWorkspace;
    if (restored === null) {
      return '';
    }
    return `${this.draftId}|${restored.mode}|${restored.branch}|${restored.worktreePath}|${restored.startFromOrigin ? '1' : '0'}`;
  }

  private bindWorkspace(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store === null) {
      return;
    }
    const restored: DraftWorkspaceSelection | null = this.initialWorkspace;
    const seedKey: string = this.workspaceSeedKey();
    // Defaults land before the seed so a fresh draft starts on the configured mode.
    store.setDefaults(this.defaultWorkspaceMode, this.defaultStartFromOrigin);
    const rebound: boolean = store.bindDraft(this.draftId, this.projectRoot, restored);
    if (restored !== null && seedKey !== this.lastWorkspaceSeedKey) {
      // A draft restored from persistence: apply the saved choice exactly once.
      this.lastWorkspaceSeedKey = seedKey;
      store.restoreSelection(restored);
    } else if (!rebound) {
      // Same draft and project (e.g. a reconnect): only the client behind it changed.
      void store.refresh(false);
    }
  }

  private syncWorkspace(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store === null) {
      return;
    }
    const snapshot: DraftWorkspaceSnapshot = store.snapshot();
    this.workspaceMode = snapshot.mode;
    this.workspaceLabel = snapshot.workspaceLabel;
    this.branchLabel = snapshot.branchLabel;
    this.workspaceRefs = snapshot.refs;
    this.workspaceLoading = snapshot.loading;
    this.workspaceSwitching = snapshot.switchingBranch;
    this.workspaceError = snapshot.error;
    this.workspaceIsRepo = snapshot.isRepo;
    this.workspaceIsRepoKnown = snapshot.isRepoKnown;
    this.workspaceSelectedBranch = snapshot.effectiveBranch;
    this.workspaceStartFromOrigin = snapshot.startFromOrigin;
    this.workspaceRefTotal = snapshot.totalCount;
    this.workspaceHasMore = snapshot.hasMore;
    this.workspaceLoadingMore = snapshot.loadingMore;
  }

  private persistWorkspaceSelection(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store !== null) {
      this.onWorkspaceSelectionChange(store.persistSelection());
    }
  }

  private toggleWorkspaceMode(): void {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store === null) {
      return;
    }
    store.toggleWorkspaceMode();
    this.persistWorkspaceSelection();
  }

  private openBranchSheet(): void {
    this.branchSheetError = '';
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store !== null) {
      // The sheet opens with an empty search field; a stale server query would filter under it.
      store.clearQuery();
    }
    this.activeSheet = 'branch';
    this.sheetVisible = true;
  }

  private async handleSelectBranch(ref: DraftWorkspaceRef): Promise<void> {
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    if (store === null) {
      return;
    }
    this.branchSheetError = '';
    const result = await store.selectBranch(ref);
    if (!result.ok) {
      this.branchSheetError = result.error;
      return;
    }
    this.sheetVisible = false;
    this.persistWorkspaceSelection();
  }

  private sheetError(): string {
    return this.workspaceError.length > 0 ? this.workspaceError : this.branchSheetError;
  }

  onInitialDraftTextChanged(): void {
    if (this.initialDraftText !== this.lastSyncedInitialDraft) {
      this.lastSyncedInitialDraft = this.initialDraftText;
      this.draftText = this.initialDraftText;
      this.lastEmittedDraftText = this.initialDraftText;
      this.draftSelectionStart = this.initialDraftText.length;
      this.draftSelectionEnd = this.initialDraftText.length;
    }
  }

  /** Open Glass command/skill popover from / or $ (iOS parity); + menu stays Photo/Files only. */
  private syncSlashSheetFromDraft(value: string): void {
    const open: boolean = shouldShowSlashPopover(value);
    if (open) {
      this.showSlashPopover = true;
      // Never keep model/branch sheet up while the popover is showing.
      if (this.sheetVisible && this.activeSheet === 'slash') {
        this.sheetVisible = false;
        this.activeSheet = '';
      }
    } else if (this.showSlashPopover) {
      this.showSlashPopover = false;
    }
  }

  private emitDraftTextIfChanged(text: string): void {
    if (text !== this.lastEmittedDraftText) {
      this.lastEmittedDraftText = text;
      this.onDraftTextChange(text);
    }
  }

  private canSubmit(): boolean {
    const hasContent: boolean = this.draftText.trim().length > 0 || this.contextChips.length > 0;
    if (this.submitting || this.voiceBusy || !hasContent) {
      return false;
    }
    // A new worktree needs a base ref; local mode still follows the checkout.
    return this.workspaceMode !== 'worktree' || this.workspaceSelectedBranch.length > 0;
  }

  private effectiveModelSelection(): ModelSelectionPayload | null {
    if (this.selectedModel !== null) {
      return this.selectedModel;
    }
    if (this.selectedModelProvider.length > 0 || this.selectedModelLabel.length > 0) {
      return {
        instanceId: this.selectedModelProvider,
        model: this.selectedModelLabel,
      };
    }
    return null;
  }

  private activeModelOption(): ModelOptionItem | null {
    return resolveCurrentModelOption(this.modelOptions, this.effectiveModelSelection());
  }

  private isShiftHeld(event: KeyEvent): boolean {
    if (event.getModifierKeyState === undefined) {
      return false;
    }
    try {
      return event.getModifierKeyState(['shift']);
    } catch (_caught) {
      return false;
    }
  }

  private handleEditorKeyPreIme(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) {
      return false;
    }
    if (event.keyCode !== KeyCode.KEYCODE_ENTER && event.keyCode !== KeyCode.KEYCODE_NUMPAD_ENTER) {
      return false;
    }
    if (this.isShiftHeld(event) || !this.canSubmit()) {
      return false;
    }
    this.handleSubmit();
    return true;
  }

  private voiceOwnerKey(): string {
    return 'new-task';
  }

  private readVoiceDraft(): VoiceDraftSnapshot | null {
    const fallback: number = this.draftText.length;
    const start: number = Math.min(
      this.draftSelectionStart >= 0 ? this.draftSelectionStart : fallback,
      this.draftText.length,
    );
    const end: number = Math.max(
      start,
      Math.min(this.draftSelectionEnd >= 0 ? this.draftSelectionEnd : fallback, this.draftText.length),
    );
    return {
      ownerKey: this.voiceOwnerKey(),
      text: this.draftText,
      selectionStart: start,
      selectionEnd: end,
    };
  }

  private commitVoiceDraft(text: string, cursor: number): void {
    this.draftText = text;
    this.draftSelectionStart = cursor;
    this.draftSelectionEnd = cursor;
    this.emitDraftTextIfChanged(text);
    // Placed after the hidden editor returns to the row, or the caret clamps early.
    this.pendingVoiceCaret = cursor;
    setTimeout(() => {
      if (this.pendingVoiceCaret >= 0) {
        this.draftController.caretPosition(this.pendingVoiceCaret);
        this.pendingVoiceCaret = -1;
      }
    }, 50);
  }

  private async handleSubmit(): Promise<void> {
    if (!this.canSubmit()) {
      return;
    }
    const text: string = this.draftText;
    const store: DraftWorkspaceStore | null = this.workspaceStore;
    const workspace: DraftLaunchWorkspace | null = store !== null ? store.launchWorkspace() : null;
    this.failureMessage = '';
    try {
      if (this.workspaceLaunchSupported) {
        await this.onSubmitWithWorkspace(text, workspace);
      } else {
        await this.onSubmit(text);
      }
    } catch (caught) {
      // The prompt stays in the composer so the user can retry without retyping.
      this.failureMessage = formatErrorMessage(caught as Object);
    }
  }

  @Builder
  private ModelSheet() {
    ModelPickerSheet({
      modelOptions: this.modelOptions,
      currentSelection: this.effectiveModelSelection(),
      currentRuntimeMode: this.runtimeMode,
      prompt: this.draftText,
      onSelectModel: (selection: object): void => {
        this.onSelectModel(selection as ModelSelectionPayload);
      },
      onUpdateRuntimeMode: (mode: string): void => {
        this.onUpdateRuntimeMode(mode);
      },
      onToggleFavorite: (option: ModelOptionItem): void => {
        this.onToggleFavoriteModel(option);
      },
      onToggleHidden: (option: ModelOptionItem): void => {
        this.onToggleHiddenModel(option);
      },
      onRefreshCatalog: (): void => {
        this.onRefreshModelCatalog();
      },
      onPromptChange: (text: string): void => {
        this.draftText = text;
        this.lastEmittedDraftText = text;
        this.onDraftTextChange(text);
      },
      onClose: (): void => {
        this.sheetVisible = false;
      },
    });
  }

  @Builder
  private BranchSheet() {
    DraftWorkspaceBranchSheet({
      title: this.workspaceMode === 'worktree' ? 'Base branch' : 'Branch',
      mode: this.workspaceMode,
      refs: this.workspaceRefs,
      selectedBranch: this.workspaceSelectedBranch,
      loading: this.workspaceLoading,
      error: this.sheetError(),
      switchingBranch: this.workspaceSwitching,
      startFromOrigin: this.workspaceStartFromOrigin,
      totalCount: this.workspaceRefTotal,
      hasMore: this.workspaceHasMore,
      loadingMore: this.workspaceLoadingMore,
      onSelect: (ref: DraftWorkspaceRef): void => {
        void this.handleSelectBranch(ref);
      },
      onRefresh: (): void => {
        const store: DraftWorkspaceStore | null = this.workspaceStore;
        if (store !== null) {
          this.branchSheetError = '';
          void store.refresh(true);
        }
      },
      onQueryChange: (value: string): void => {
        const store: DraftWorkspaceStore | null = this.workspaceStore;
        if (store !== null) {
          store.setQuery(value);
        }
      },
      onLoadMore: (): void => {
        const store: DraftWorkspaceStore | null = this.workspaceStore;
        if (store !== null) {
          void store.loadMoreRefs();
        }
      },
      onToggleStartFromOrigin: (value: boolean): void => {
        const store: DraftWorkspaceStore | null = this.workspaceStore;
        if (store !== null) {
          store.setStartFromOrigin(value);
          this.persistWorkspaceSelection();
        }
      },
      onClose: (): void => {
        this.sheetVisible = false;
      },
    });
  }

  @Builder
  private SlashPopover() {
    ComposerSlashSheet({
      items: this.slashItems,
      mode: slashPopoverMode(this.draftText),
      draftText: this.draftText,
      onSelect: (item: ComposerSlashItem): void => {
        const insertion: string = slashInsertionText(item);
        const current: string = this.draftText;
        if (current.length === 0 || current === '/' || current.startsWith('/') || current.startsWith('$')) {
          this.draftText = insertion;
        } else {
          this.draftText = `${insertion}${current}`;
        }
        this.emitDraftTextIfChanged(this.draftText);
        this.showSlashPopover = false;
        this.setEditorFocusedAnimated(true);
        this.draftController.caretPosition(this.draftText.length);
      },
    });
  }

  @Builder
  private ActiveSheet() {
    if (this.activeSheet === 'branch') {
      this.BranchSheet();
    } else {
      this.ModelSheet();
    }
  }

  @Builder
  private DraftWorkspaceControls() {
    DraftWorkspaceBar({
      workspaceLabel: this.workspaceLabel,
      branchLabel: this.branchLabel,
      branchLoading: this.workspaceLoading,
      switching: this.workspaceSwitching.length > 0,
      disabled: this.submitting,
      modeToggleEnabled: this.workspaceLaunchSupported,
      onToggleMode: (): void => {
        this.toggleWorkspaceMode();
      },
      onOpenBranchPicker: (): void => {
        this.openBranchSheet();
      },
    });
  }

  @Builder
  private FailureCard() {
    Column({ space: 6 }) {
      Text('Could not start task')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG)
        .width('100%');
      Text('Your prompt was kept in the project draft.')
        .fontSize(13)
        .fontColor(IosTheme.DANGER_FG)
        .width('100%');
      if (this.failureMessage.length > 0) {
        Text(this.failureMessage)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%')
          .copyOption(CopyOptions.LocalDevice);
      }
      Button('Edit task')
        .height(30)
        .fontSize(13)
        .backgroundColor(IosTheme.DANGER_BG)
        .fontColor(IosTheme.DANGER_FG)
        .onClick(() => {
          this.failureMessage = '';
        });
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .width('100%')
    .borderRadius(16)
    .backgroundColor(IosTheme.DANGER_BG);
  }

  @Builder
  private ProjectChip() {
    Row({ space: 6 }) {
      NativeIcon({ name: NativeIcons.FOLDER, glyphSize: 13, color: IosTheme.FOREGROUND_MUTED });
      Text(this.projectTitle.length > 0 ? this.projectTitle : 'No project')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 });
      if (!this.triageProjectLocked) {
        NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
      }
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(15)
    .backgroundColor(IosTheme.COMPOSER_SURFACE_BG)
    .border({ width: 1, color: IosTheme.COMPOSER_BORDER })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onSelectProject();
    });
  }

  @Builder
  private EnvironmentChip() {
    if (this.environmentLabel.length > 0) {
      // iOS DraftEnvironmentControl: "on {label} >" with folder/host affordance.
      Row({ space: 6 }) {
        NativeIcon({ name: NativeIcons.HOST, glyphSize: 13, color: IosTheme.FOREGROUND_MUTED });
        Text(`on ${this.environmentLabel}`)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 180 });
        NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .borderRadius(15)
      .backgroundColor(IosTheme.SUBTLE_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .alignItems(VerticalAlign.Center)
      .accessibilityText(`Environment ${this.environmentLabel}`)
      .onClick((): void => {
        if (this.canChooseEnvironment) {
          this.onChooseEnvironment();
        }
      });
    }
  }

  private isComposerExpanded(): boolean {
    // New-thread draft matches iOS: composer stays on the two-row layout so
    // "Ask anything" is never crushed by the model chip on the same row.
    return true;
  }

  private setEditorFocusedAnimated(focused: boolean): void {
    if (this.editorFocused === focused) {
      return;
    }
    this.getUIContext().animateTo(
      { duration: ComposerTokens.TRANSITION_DURATION_MS, curve: Curve.EaseOut },
      () => {
        this.editorFocused = focused;
      },
    );
  }

  @Builder
  private SendActionButton() {
    Row() {
      if (this.submitting) {
        Row() {
          LoadingProgress()
            .width(this.usesLargeControls ? 18 : 14)
            .height(this.usesLargeControls ? 18 : 14)
            .color(IosTheme.PRIMARY_FOREGROUND);
        }
        .width(this.usesLargeControls ? 44 : 30)
        .height(this.usesLargeControls ? 44 : 30)
        .borderRadius(this.usesLargeControls ? 22 : 15)
        .backgroundColor(IosTheme.PRIMARY)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center);
      } else {
        NativeIcon({
          name: NativeIcons.SEND,
          glyphSize: this.usesLargeControls ? 36 : 30,
          color: this.canSubmit() ? IosTheme.PRIMARY : ComposerTokens.DISABLED_BG,
        });
      }
    }
    .width(this.usesLargeControls ? 56 : 44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .enabled(this.canSubmit())
    .onClick(() => {
      this.handleSubmit();
    });
  }

  @Builder
  private ComposerContent() {
    Column({ space: 2 }) {
      ComposerContextChips({
        chips: this.contextChips,
        canRemove: !this.submitting,
        onPressChip: (chip: ComposerContextChipItem): void => {
          this.onPressContextChip(chip);
        },
        onRemoveChip: (chip: ComposerContextChipItem): void => {
          this.onRemoveContextChip(chip);
        },
      });

      if (this.voiceError.length > 0 && !this.voiceActive) {
        Row({ space: 8 }) {
          Text(this.voiceError)
            .fontSize(12)
            .fontColor(IosTheme.DANGER_FG)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Row() {
            NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 12, color: IosTheme.FOREGROUND_MUTED });
          }
          .padding(4)
          .onClick(() => {
            this.voiceError = '';
          });
        }
        .width('100%')
        .padding({ left: 10, right: 8, top: 4, bottom: 2 })
        .alignItems(VerticalAlign.Center);
      }

      Row({ space: 2 }) {
        if (!this.voiceActive && !this.isComposerExpanded()) {
          ComposerAttachmentButton({
            disabled: this.submitting,
            usesLargeControls: this.usesLargeControls,
            supportsFiles: this.supportsFiles,
            onPickMedia: async (): Promise<void> => {
              await this.onPickMedia();
            },
            onPickFiles: async (): Promise<void> => {
              await this.onPickFiles();
            },
          });
        }

        TextArea({ placeholder: 'Ask anything', text: $$this.draftText, controller: this.draftController })
          .layoutWeight(1)
          .fontSize(threadBodyFontVp(this.threadSystemFontScale))
          .placeholderFont({ size: threadBodyFontVp(this.threadSystemFontScale) })
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 4, right: 4, top: 8, bottom: 8 })
          .constraintSize({ minHeight: 36, maxHeight: 132 })
          .enabled(!this.submitting && !this.voiceBusy)
          .onKeyPreIme((event: KeyEvent): boolean => this.handleEditorKeyPreIme(event))
          .onTextSelectionChange((start: number, end: number) => {
            if (this.voiceActive) {
              return;
            }
            this.draftSelectionStart = start;
            this.draftSelectionEnd = end;
          })
          .onChange((value: string) => {
            this.draftText = value;
            this.emitDraftTextIfChanged(value);
            this.syncSlashSheetFromDraft(value);
          })
          .onFocus(() => {
            this.setEditorFocusedAnimated(true);
          })
          .onBlur(() => {
            this.setEditorFocusedAnimated(false);
          })
          .visibility(this.voiceActive ? Visibility.None : Visibility.Visible);

        if (!this.voiceActive && !this.isComposerExpanded()) {
          ComposerModelControl({
            modelOption: this.activeModelOption(),
            selection: this.effectiveModelSelection(),
            prompt: this.draftText,
            disabled: this.submitting,
            usesLargeControls: this.usesLargeControls,
            compactMode: true,
            onPress: (): void => {
              this.activeSheet = 'model';
              this.sheetVisible = true;
            },
          });
        }

        if (!this.isComposerExpanded() || this.voiceActive) {
          Row() {
            VoiceInputButton({
              ownerKey: this.voiceOwnerKey(),
              disabled: this.submitting,
              usesLargeControls: this.usesLargeControls,
              readDraft: (): VoiceDraftSnapshot | null => this.readVoiceDraft(),
              commitDraft: (text: string, cursor: number): void => {
                this.commitVoiceDraft(text, cursor);
              },
              onActiveChange: (active: boolean): void => {
                this.voiceActive = active;
              },
              onBusyChange: (busy: boolean): void => {
                this.voiceBusy = busy;
              },
              onErrorChange: (error: string): void => {
                this.voiceError = error;
              },
            });
          }
          .layoutWeight(this.voiceActive ? 1 : 0);
        }

        if (!this.voiceActive && !this.isComposerExpanded()) {
          this.SendActionButton();
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.isComposerExpanded() && !this.voiceActive) {
        Row({ space: 2 }) {
          ComposerAttachmentButton({
            disabled: this.submitting,
            usesLargeControls: this.usesLargeControls,
            supportsFiles: this.supportsFiles,
            onPickMedia: async (): Promise<void> => {
              await this.onPickMedia();
            },
            onPickFiles: async (): Promise<void> => {
              await this.onPickFiles();
            },
          });

          Row() {
            ComposerModelControl({
              modelOption: this.activeModelOption(),
              selection: this.effectiveModelSelection(),
              prompt: this.draftText,
              disabled: this.submitting,
              usesLargeControls: this.usesLargeControls,
              // Expanded toolbar matches iOS: provider + model · traits (compactMode false).
              compactMode: false,
              onPress: (): void => {
                this.activeSheet = 'model';
                this.sheetVisible = true;
              },
            });
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.End);

          VoiceInputButton({
            ownerKey: this.voiceOwnerKey(),
            disabled: this.submitting,
            usesLargeControls: this.usesLargeControls,
            readDraft: (): VoiceDraftSnapshot | null => this.readVoiceDraft(),
            commitDraft: (text: string, cursor: number): void => {
              this.commitVoiceDraft(text, cursor);
            },
            onActiveChange: (active: boolean): void => {
              this.voiceActive = active;
            },
            onBusyChange: (busy: boolean): void => {
              this.voiceBusy = busy;
            },
            onErrorChange: (error: string): void => {
              this.voiceError = error;
            },
          });

          this.SendActionButton();
        }
        .width('100%')
        .padding({ top: 2, bottom: 2 })
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%');
  }


  build() {
    Column() {
      Row({ space: 8 }) {
        Row() {
          NativeIcon({ name: NativeIcons.BACK, glyphSize: 18, color: IosTheme.FOREGROUND });
        }
        .width(36)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onDismiss();
        });
        Text(this.triageProjectLocked ? 'Triage' : 'New thread')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Blank();
        if (this.canBrowseWorkspace) {
          Row() {
            NativeIcon({ name: NativeIcons.FOLDER, glyphSize: 18, color: IosTheme.FOREGROUND });
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText('Files')
          .onClick(() => {
            this.onBrowseWorkspace();
          });
        }
      }
      .width('100%')
      .padding({ left: 10, right: 16, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center);

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      Scroll() {
        Column({ space: 12 }) {
          if (this.projectTitle.length > 0) {
            Column({ space: 3 }) {
              Text('What should we build')
                .fontSize(24)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND)
                .textAlign(TextAlign.Center);
              Text() {
                Span('in ');
                Span(this.projectTitle)
                  .decoration({ type: TextDecorationType.Underline, color: IosTheme.FOREGROUND_MUTED })
                  .onClick(() => {
                    this.onSelectProject();
                  });
                Span('?');
              }
              .fontSize(24)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .textAlign(TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          } else {
            Text('What should we work on?')
              .fontSize(24)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .textAlign(TextAlign.Center);
            this.ProjectChip();
          }
          this.EnvironmentChip();

          if (this.failureMessage.length > 0) {
            this.FailureCard();
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 20, right: 20, top: 20, bottom: 12 });
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto);

      if (this.projectRoot.length > 0 && (!this.workspaceIsRepoKnown || this.workspaceIsRepo)) {
        this.DraftWorkspaceControls();
      }

      if (this.showSlashPopover) {
        Column() {
          this.SlashPopover();
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 8 });
      }

      ComposerSurface({ usesLargeControls: this.usesLargeControls }) {
        this.ComposerContent();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindSheet($$this.sheetVisible, this.ActiveSheet(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.sheetVisible = false;
        this.activeSheet = '';
      },
    });
  }
}
