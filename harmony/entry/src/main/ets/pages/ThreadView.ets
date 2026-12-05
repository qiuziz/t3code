import { ThreadMessage } from '../state/ThreadStore';
import {
  formatErrorMessage,
  formatThreadStatusLabel,
  isThreadActiveStatus,
} from '../model/ViewModels';
import { IosTheme } from './components/IosTheme';
import {
  ComposerActionButton,
  ComposerActionPresentation,
  ComposerFollowUpBehavior,
  ComposerMicButton,
  resolveComposerActionState,
} from './components/ComposerActionButton';
import { ComposerAttachmentButton } from './components/ComposerAttachmentButton';
import {
  ComposerContextChipItem,
  ComposerContextChips,
} from './components/ComposerContextChips';
import {
  ComposerModelControl,
  ModelOptionItem,
  ModelSelectionPayload,
  formatCompactTokenCount,
  resolveCurrentModelOption,
} from './components/ComposerModelControl';
import { ComposerSurface, ComposerTokens } from './components/ComposerSurface';
import { ModelPickerSheet } from './components/ModelPickerSheet';
import { formatWorkedDuration } from './components/ThreadListModel';
import {
  AssistantMessageView,
  FloatingWorkingBar,
  ReasoningBlock,
  SystemMessageView,
  ThreadMessageDataSource,
  UserMessageBubble,
} from './components/ThreadViewComponents';

@Component
export struct ThreadView {
  @Prop @Watch('onThreadChanged') threadId: string = '';
  @Prop threadTitle: string = 'Thread';
  @Prop threadStatus: string = 'idle';
  @Prop @Watch('onMessagesUpdated') messages: ThreadMessage[] = [];
  @Prop loading: boolean = false;
  @Prop canStop: boolean = false;
  @Prop hasMoreHistory: boolean = false;
  @Prop disconnected: boolean = false;
  @Prop errorMessage: string = '';
  @Prop showBackButton: boolean = false;
  /** The project the thread belongs to; shown under the title. */
  @Prop projectLabel: string = '';
  /** The host the thread runs on; shown under the title. */
  @Prop hostLabel: string = '';

  // TODO(W-C): Wire these props from ThreadStore / Index.ets; defaults preserve existing callers.
  @Prop modelOptions: ModelOptionItem[] = [];
  @Prop @Watch('onModelSelectionPropChanged') currentModelSelection: ModelSelectionPayload | null = null;
  @Prop @Watch('onRuntimeModePropChanged') runtimeMode: string = 'approval-required';
  @Prop usesLargeControls: boolean = false;
  @Prop canOperateThread: boolean = true;
  @Prop canSteerActiveTurn: boolean = false;
  @Prop followUpBehavior: ComposerFollowUpBehavior = 'queue';
  @Prop canResumeQueue: boolean = false;
  @Prop queueCount: number = 0;
  @Prop compactBeforeSendTokens: number = 0;
  @Prop keepFullHistory: boolean = false;
  @Prop contextChips: ComposerContextChipItem[] = [];
  @Prop supportsFiles: boolean = true;

  @State draftText: string = '';
  @State sending: boolean = false;
  @State stopping: boolean = false;
  @State resumingQueue: boolean = false;
  @State localError: string = '';
  @State isAtBottom: boolean = true;
  @State showScrollToBottom: boolean = false;
  @State editorFocused: boolean = false;
  @State showModelPicker: boolean = false;
  @State localModelSelection: ModelSelectionPayload | null = null;
  @State localRuntimeMode: string = 'approval-required';
  // Reasoning block ids the user has expanded; kept here so list reloads during
  // streaming do not collapse an open block.
  @State expandedReasoningIds: string[] = [];

  onBack: () => void = (): void => {};
  onCreateThread: () => void = (): void => {};
  onSendMessage: (text: string) => Promise<void> = async (_text: string): Promise<void> => {};
  onSendFollowUp: ((text: string, mode: ComposerFollowUpBehavior) => Promise<void>) | null = null;
  onStopThread: () => Promise<void> = async (): Promise<void> => {};
  onResumeQueue: () => Promise<void> = async (): Promise<void> => {};
  onLoadOlderHistory: () => Promise<void> = async (): Promise<void> => {};
  onReconnect: () => void = (): void => {};
  onSelectModel: (selection: object) => void = (_selection: object): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onToggleFavoriteModel: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onToggleKeepFullHistory: () => void = (): void => {};
  onPickMedia: () => Promise<void> = async (): Promise<void> => {};
  onPickFiles: () => Promise<void> = async (): Promise<void> => {};
  onPressContextChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};
  onRemoveContextChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};

  private readonly scroller: Scroller = new Scroller();
  private readonly messageDataSource: ThreadMessageDataSource = new ThreadMessageDataSource();
  private userScrolledUp: boolean = false;
  // How long the answer that follows each reasoning block took.
  private workedDurations: Map<string, string> = new Map<string, string>();

  /** The project and host name iOS puts under the thread title. */
  private subtitleText(): string {
    const project: string = this.projectLabel.trim();
    const host: string = this.hostLabel.trim();
    if (project.length > 0 && host.length > 0) {
      return `${project} · ${host}`;
    }
    if (project.length > 0) {
      return project;
    }
    if (host.length > 0) {
      return host;
    }
    return formatThreadStatusLabel(this.threadStatus);
  }

  /** The answer after the reasoning block carries the time the turn took. */
  private findWorkedDuration(reasoningIndex: number): string {
    for (let j: number = reasoningIndex + 1; j < this.messages.length; j++) {
      const candidate: ThreadMessage = this.messages[j];
      if (candidate.role === 'user') {
        return '';
      }
      if (candidate.role !== 'assistant') {
        continue;
      }
      const endAt: string = candidate.updatedAt !== undefined ? candidate.updatedAt : candidate.createdAt;
      return formatWorkedDuration(candidate.createdAt, endAt);
    }
    return '';
  }

  private rebuildWorkedDurations(): void {
    const next: Map<string, string> = new Map<string, string>();
    for (let i: number = 0; i < this.messages.length; i++) {
      const current: ThreadMessage = this.messages[i];
      if (current.role !== 'reasoning') {
        continue;
      }
      next.set(current.id, this.findWorkedDuration(i));
    }
    this.workedDurations = next;
  }

  private workedDurationFor(messageId: string): string {
    const found: string | undefined = this.workedDurations.get(messageId);
    return found !== undefined ? found : '';
  }

  private isReasoningExpanded(id: string): boolean {
    return this.expandedReasoningIds.indexOf(id) >= 0;
  }

  private toggleReasoning(id: string): void {
    if (id.length === 0) {
      return;
    }
    const next: string[] = [];
    let removed: boolean = false;
    for (let i: number = 0; i < this.expandedReasoningIds.length; i++) {
      if (this.expandedReasoningIds[i] === id) {
        removed = true;
      } else {
        next.push(this.expandedReasoningIds[i]);
      }
    }
    if (!removed) {
      next.push(id);
    }
    this.expandedReasoningIds = next;
  }

  aboutToAppear(): void {
    this.localModelSelection = this.currentModelSelection;
    this.localRuntimeMode = this.runtimeMode;
    this.rebuildWorkedDurations();
    this.messageDataSource.replaceData(this.messages);
    this.scrollToBottomDeferred();
  }

  onModelSelectionPropChanged(): void {
    this.localModelSelection = this.currentModelSelection;
  }

  onRuntimeModePropChanged(): void {
    this.localRuntimeMode = this.runtimeMode;
  }

  onThreadChanged(): void {
    this.userScrolledUp = false;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    this.localError = '';
    this.expandedReasoningIds = [];
    this.localModelSelection = this.currentModelSelection;
    this.localRuntimeMode = this.runtimeMode;
    this.scrollToBottomDeferred();
  }

  onMessagesUpdated(): void {
    this.rebuildWorkedDurations();
    this.messageDataSource.replaceData(this.messages);
    if (this.messages.length === 0) {
      this.showScrollToBottom = false;
      return;
    }
    if (this.isAtBottom && !this.userScrolledUp) {
      this.scrollToBottomDeferred();
    }
  }

  private scrollToBottomDeferred(): void {
    if (this.messages.length === 0) {
      return;
    }
    this.scrollToBottomNow();
    // Follow up after LazyForEach lays out newly appended/streamed items.
    setTimeout(() => {
      if (this.isAtBottom && !this.userScrolledUp) {
        this.scrollToBottomNow();
      }
    }, 32);
  }

  private scrollToBottomNow(): void {
    try {
      this.scroller.scrollEdge(Edge.Bottom);
    } catch (_caught) {
      // Ignore scroll attempts before the List mounts.
    }
  }

  private handleScrollToBottomAction(): void {
    this.userScrolledUp = false;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    this.scrollToBottomDeferred();
  }

  private async handleSendWithMode(followUpMode?: ComposerFollowUpBehavior): Promise<void> {
    const textToSend: string = this.draftText;
    if (textToSend.trim().length === 0 || this.sending || this.disconnected || !this.canOperateThread) {
      return;
    }
    this.sending = true;
    this.localError = '';
    this.userScrolledUp = false;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    try {
      if (followUpMode !== undefined && this.onSendFollowUp !== null) {
        await this.onSendFollowUp(textToSend, followUpMode);
      } else {
        await this.onSendMessage(textToSend);
      }
      this.draftText = '';
      this.scrollToBottomDeferred();
    } catch (caught) {
      this.localError = formatErrorMessage(caught as Object);
    } finally {
      this.sending = false;
    }
  }

  private async handleStop(): Promise<void> {
    if (this.stopping || this.disconnected || !this.canOperateThread) {
      return;
    }
    this.stopping = true;
    this.localError = '';
    try {
      await this.onStopThread();
    } catch (caught) {
      this.localError = formatErrorMessage(caught as Object);
    } finally {
      this.stopping = false;
    }
  }

  private async handleResumeQueue(): Promise<void> {
    if (this.resumingQueue || this.disconnected || !this.canOperateThread) {
      return;
    }
    this.resumingQueue = true;
    this.localError = '';
    try {
      await this.onResumeQueue();
    } catch (caught) {
      this.localError = formatErrorMessage(caught as Object);
    } finally {
      this.resumingQueue = false;
    }
  }

  private attachmentChipCount(): number {
    let count: number = 0;
    for (let i: number = 0; i < this.contextChips.length; i++) {
      if (this.contextChips[i].kind === 'attachment') {
        count += 1;
      }
    }
    return count;
  }

  private computeActionState(): ComposerActionPresentation {
    const isRunning: boolean = this.canStop || this.stopping || isThreadActiveStatus(this.threadStatus);
    return resolveComposerActionState({
      draftText: this.draftText,
      attachmentCount: this.attachmentChipCount(),
      running: isRunning,
      canStopThread: this.canStop || this.stopping,
      canSteerActiveTurn: this.canSteerActiveTurn,
      followUpBehavior: this.followUpBehavior,
      canResumeQueue: this.canResumeQueue,
      resumingQueue: this.resumingQueue,
      editingQueuedMessage: false,
      deliveryDeferred: this.queueCount > 0,
      canOperateThread: this.canOperateThread,
      disconnected: this.disconnected,
      sending: this.sending,
      stopping: this.stopping,
    });
  }

  private handlePrimaryComposerAction(action: ComposerActionPresentation): void {
    if (action.disabled) {
      return;
    }
    if (action.kind === 'stop') {
      this.handleStop();
    } else if (action.kind === 'resume') {
      this.handleResumeQueue();
    } else if (action.kind === 'queue' || action.kind === 'steer') {
      this.handleSendWithMode(action.kind);
    } else {
      this.handleSendWithMode();
    }
  }

  private isComposerExpanded(): boolean {
    return (
      this.editorFocused ||
      this.showModelPicker ||
      this.draftText.includes('\n') ||
      this.draftText.length > 24
    );
  }

  private activeModelOption(): ModelOptionItem | null {
    return resolveCurrentModelOption(this.modelOptions, this.localModelSelection);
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
  private ModelPickerSheetBuilder() {
    ModelPickerSheet({
      modelOptions: this.modelOptions,
      currentSelection: this.localModelSelection,
      currentRuntimeMode: this.localRuntimeMode,
      onSelectModel: (selection: object): void => {
        this.localModelSelection = selection as ModelSelectionPayload;
        this.onSelectModel(selection);
      },
      onUpdateRuntimeMode: (mode: string): void => {
        this.localRuntimeMode = mode;
        this.onUpdateRuntimeMode(mode);
      },
      onToggleFavorite: (option: ModelOptionItem): void => {
        this.onToggleFavoriteModel(option);
      },
      onClose: (): void => {
        this.showModelPicker = false;
      },
    });
  }

  @Builder
  private CompactHistoryControl() {
    if (this.compactBeforeSendTokens > 0 && this.computeActionState().kind !== 'resume') {
      Row({ space: 4 }) {
        Text('⇄')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(!this.keepFullHistory ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED);
        Text(formatCompactTokenCount(this.compactBeforeSendTokens))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(!this.keepFullHistory ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED);
      }
      .height(34)
      .padding({ left: 8, right: 8 })
      .borderRadius(12)
      .backgroundColor(!this.keepFullHistory ? '#E0E6F7' : Color.Transparent)
      .alignItems(VerticalAlign.Center)
      .enabled(this.canOperateThread && !this.disconnected)
      .opacity(this.canOperateThread && !this.disconnected ? 1 : 0.45)
      .onClick(() => {
        this.onToggleKeepFullHistory();
      });
    }
  }

  @Builder
  private ComposerContent() {
    Column({ space: 2 }) {
      ComposerContextChips({
        chips: this.contextChips,
        onPressChip: (chip: ComposerContextChipItem): void => {
          this.onPressContextChip(chip);
        },
        onRemoveChip: (chip: ComposerContextChipItem): void => {
          this.onRemoveContextChip(chip);
        },
      });

      // One input node for every state: swapping it on focus rebuilt the field and
      // dismissed the keyboard, and a controlled `text` dropped the first keystrokes.
      Row({ space: 2 }) {
        ComposerAttachmentButton({
          disabled: this.disconnected || this.sending || !this.canOperateThread,
          usesLargeControls: this.usesLargeControls,
          supportsFiles: this.supportsFiles,
          onPickMedia: async (): Promise<void> => {
            await this.onPickMedia();
          },
          onPickFiles: async (): Promise<void> => {
            await this.onPickFiles();
          },
        });

        TextArea({ placeholder: 'Ask anything', text: $$this.draftText })
          .layoutWeight(1)
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 4, right: 4, top: 8, bottom: 8 })
          .constraintSize({ minHeight: 36, maxHeight: 132 })
          .enabled(!this.disconnected && !this.sending)
          .onFocus(() => {
            this.setEditorFocusedAnimated(true);
          })
          .onBlur(() => {
            this.setEditorFocusedAnimated(false);
          });

        this.CompactHistoryControl();

        ComposerModelControl({
          modelOption: this.activeModelOption(),
          selection: this.localModelSelection,
          disabled: this.disconnected,
          usesLargeControls: this.usesLargeControls,
          compactMode: true,
          onPress: (): void => {
            this.showModelPicker = true;
          },
        });


        ComposerActionButton({
          usesLargeControls: this.usesLargeControls,
          kind: this.computeActionState().kind,
          variant: this.computeActionState().variant,
          disabled: this.computeActionState().disabled,
          busy: this.sending || this.stopping || this.resumingQueue,
          iconGlyph: this.computeActionState().iconGlyph,
          offersFollowUpChoice: this.computeActionState().offersFollowUpChoice,
          alternateKind: this.computeActionState().alternateKind,
          onAction: (): void => {
            this.handlePrimaryComposerAction(this.computeActionState());
          },
          onAlternateAction: (mode: ComposerFollowUpBehavior): void => {
            this.handleSendWithMode(mode);
          },
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
    }
    .width('100%');
  }

  private combinedError(): string {
    if (this.localError.length > 0 && this.errorMessage.length > 0) {
      return `${this.localError}\n${this.errorMessage}`;
    }
    return this.localError.length > 0 ? this.localError : this.errorMessage;
  }

  private buildMoreMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: 'Scroll to bottom',
      action: (): void => {
        this.handleScrollToBottomAction();
      },
    });
    if (this.hasMoreHistory) {
      items.push({
        value: 'Load older messages',
        action: (): void => {
          this.onLoadOlderHistory();
        },
      });
    }
    if (this.canStop && !this.stopping) {
      items.push({
        value: 'Stop generating',
        action: (): void => {
          this.handleStop();
        },
      });
    }
    if (this.disconnected) {
      items.push({
        value: 'Reconnect',
        action: (): void => {
          this.onReconnect();
        },
      });
    }
    return items;
  }

  private statusColor(): string {
    if (isThreadActiveStatus(this.threadStatus)) {
      return IosTheme.STATUS_SKY;
    }
    if (this.threadStatus === 'failed') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  /** The subtitle carries the status colour only when it has no project or host. */
  private subtitleColor(): string {
    if (this.projectLabel.trim().length > 0 || this.hostLabel.trim().length > 0) {
      return IosTheme.FOREGROUND_MUTED;
    }
    return this.statusColor();
  }

  @Builder
  private SidebarPanelIcon() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width(17)
        .height(13)
        .borderRadius(3)
        .border({ width: 1.3, color: IosTheme.FOREGROUND })
        .offset({ x: 0, y: 0 });
      Column()
        .width(1.2)
        .height(11)
        .backgroundColor(IosTheme.FOREGROUND)
        .offset({ x: 5.5, y: 1 });
      Column()
        .width(3)
        .height(1)
        .backgroundColor(IosTheme.FOREGROUND)
        .offset({ x: 1.5, y: 3 });
      Column()
        .width(3)
        .height(1)
        .backgroundColor(IosTheme.FOREGROUND)
        .offset({ x: 1.5, y: 5.8 });
      Column()
        .width(3)
        .height(1)
        .backgroundColor(IosTheme.FOREGROUND)
        .offset({ x: 1.5, y: 8.6 });
    }
    .width(18)
    .height(14);
  }

  /** A rounded square with a pencil crossing its corner reads as compose. */
  @Builder
  private ComposeIcon() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width(15)
        .height(15)
        .borderRadius(4)
        .border({ width: 1.4, color: IosTheme.FOREGROUND })
        .offset({ x: 1, y: 1 });
      Column()
        .width(1.6)
        .height(9)
        .borderRadius(1)
        .backgroundColor(IosTheme.FOREGROUND)
        .rotate({ angle: 45 })
        .offset({ x: 9, y: 4 });
    }
    .width(18)
    .height(18);
  }

  private readonly gearTeeth: number[] = [0, 60, 120, 180, 240, 300];

  private gearToothX(angle: number): number {
    return Math.sin((angle * Math.PI) / 180) * 10;
  }

  private gearToothY(angle: number): number {
    return -Math.cos((angle * Math.PI) / 180) * 10;
  }

  /** A toothed ring reads as the floating settings button. */
  @Builder
  private GearGlyph() {
    Stack({ alignContent: Alignment.Center }) {
      ForEach(
        this.gearTeeth,
        (angle: number) => {
          Column()
            .width(3.4)
            .height(6)
            .borderRadius(1)
            .backgroundColor('#FFFFFF')
            .offset({ x: this.gearToothX(angle), y: this.gearToothY(angle) })
            .rotate({ angle: angle });
        },
        (angle: number): string => `${angle}`,
      );
      Column()
        .width(20)
        .height(20)
        .borderRadius(10)
        .border({ width: 6, color: '#FFFFFF' });
    }
    .width(24)
    .height(24);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // iOS-style AppBar: sidebar toggle + title/subtitle + compose + More menu
        Row({ space: 8 }) {
          if (this.showBackButton) {
            Row() {
              this.SidebarPanelIcon();
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              // The single column layout uses this button to leave the thread.
              this.onBack();
            });
          }

          Column({ space: 1 }) {
            Text(this.threadTitle.length > 0 ? this.threadTitle : 'Thread')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
            Text(this.subtitleText())
              .fontSize(12)
              .fontColor(this.subtitleColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          Row() {
            this.ComposeIcon();
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onCreateThread();
          });

          Row() {
            Text('···')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .bindMenu(this.buildMoreMenu());
        }
        .padding({ left: 12, right: 14, top: 6, bottom: 6 })
        .width('100%')
        .backgroundColor(IosTheme.SCREEN_BG);

        Divider()
          .strokeWidth('1px')
          .color(IosTheme.BORDER_SUBTLE);

        if (this.disconnected) {
          Row({ space: 8 }) {
            Text('Disconnected. Tap Reconnect to resume live messages')
              .fontSize(12)
              .fontColor(IosTheme.WARNING_FG)
              .layoutWeight(1);
            Button('Reconnect')
              .height(26)
              .fontSize(12)
              .backgroundColor(IosTheme.WARNING_FG)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .onClick(() => {
                this.onReconnect();
              });
          }
          .padding({ left: 16, right: 14, top: 6, bottom: 6 })
          .width('100%')
          .backgroundColor(IosTheme.WARNING_BG)
          .onClick(() => {
            this.onReconnect();
          });
        }

        if (this.combinedError().length > 0) {
          Row({ space: 8 }) {
            Text(this.combinedError())
              .fontSize(12)
              .fontColor(IosTheme.DANGER_FG)
              .copyOption(CopyOptions.LocalDevice)
              .layoutWeight(1);
            if (this.disconnected) {
              Text('Reconnect')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.PRIMARY)
                .onClick(() => {
                  this.onReconnect();
                });
            } else if (this.localError.length > 0) {
              Text('✕')
                .fontSize(12)
                .fontColor(IosTheme.DANGER_FG)
                .padding(4)
                .onClick(() => {
                  this.localError = '';
                });
            }
          }
          .padding({ left: 16, right: 14, top: 6, bottom: 6 })
          .width('100%')
          .backgroundColor(IosTheme.DANGER_BG);
        }

        // Message feed + FloatingWorkingControl overlay
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            if (this.hasMoreHistory) {
              Row() {
                Button('Load older messages')
                  .height(28)
                  .fontSize(12)
                  .backgroundColor(IosTheme.ROW_HOVER_BG)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .onClick(() => {
                    this.onLoadOlderHistory();
                  });
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
              .padding({ top: 8, bottom: 4 });
            }

            if (this.loading && this.messages.length === 0) {
              Column({ space: 8 }) {
                LoadingProgress()
                  .width(24)
                  .height(24)
                  .color(IosTheme.FOREGROUND_MUTED);
                Text('Loading thread…')
                  .fontSize(14)
                  .fontColor(IosTheme.FOREGROUND_MUTED);
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center);
            } else if (this.messages.length === 0) {
              Column({ space: 6 }) {
                Text('No messages yet')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(IosTheme.FOREGROUND);
                Text('Ask anything below to inspect the repo, run commands, or continue the task')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .textAlign(TextAlign.Center);
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .padding(28);
            } else {
              List({ space: 8, scroller: this.scroller }) {
                LazyForEach(
                  this.messageDataSource,
                  (msg: ThreadMessage) => {
                    ListItem() {
                      if (msg.role === 'system') {
                        SystemMessageView({ message: msg });
                      } else if (msg.role === 'user') {
                        UserMessageBubble({ message: msg });
                      } else if (msg.role === 'reasoning') {
                        ReasoningBlock({
                          message: msg,
                          expanded: this.isReasoningExpanded(msg.id),
                          durationText: this.workedDurationFor(msg.id),
                          onToggle: (id: string): void => {
                            this.toggleReasoning(id);
                          },
                        });
                      } else {
                        AssistantMessageView({ message: msg });
                      }
                    };
                  },
                  (msg: ThreadMessage): string => `${msg.id}:${msg.pending ? '1' : '0'}:${this.workedDurationFor(msg.id)}:${msg.text}`,
                );

                // Reserve clearance under the final message for the floating working/scroll bar.
                ListItem() {
                  Column()
                    .width('100%')
                    .height(this.canStop || this.stopping || this.showScrollToBottom ? 48 : 8);
                };
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: 16, right: 16, top: 12, bottom: 4 })
              .backgroundColor(IosTheme.SCREEN_BG)
              .edgeEffect(EdgeEffect.Spring)
              .onScrollFrameBegin((offset: number, state: ScrollState): OnScrollFrameBeginHandlerResult => {
                if (offset < -2 && state !== ScrollState.Idle) {
                  this.userScrolledUp = true;
                }
                return { offsetRemain: offset };
              })
              .onScrollIndex((_start: number, end: number) => {
                if (this.messages.length === 0) {
                  return;
                }
                if (this.userScrolledUp && end < this.messages.length - 1) {
                  this.isAtBottom = false;
                  this.showScrollToBottom = true;
                }
              })
              .onReachEnd(() => {
                this.userScrolledUp = false;
                this.isAtBottom = true;
                this.showScrollToBottom = false;
              })
              .onAreaChange((_oldArea: Area, _newArea: Area) => {
                // Keep the latest message visible above the keyboard when the viewport shrinks.
                if (this.isAtBottom && !this.userScrolledUp && this.messages.length > 0) {
                  this.scrollToBottomNow();
                }
              });
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor(IosTheme.SCREEN_BG);

          FloatingWorkingBar({
            canStop: this.canStop,
            stopping: this.stopping,
            disconnected: this.disconnected,
            showScrollToBottom: this.showScrollToBottom,
            onStop: (): void => {
              this.handleStop();
            },
            onScrollToBottom: (): void => {
              this.handleScrollToBottomAction();
            },
          });
        }
        .width('100%')
        .layoutWeight(1);

      ComposerSurface({
        usesLargeControls: this.usesLargeControls,
      }) {
        this.ComposerContent();
      }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG);

      // The floating settings button sits above the composer, bottom right.
      Row() {
        this.GearGlyph();
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor('#738E8E93')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .margin({ right: 12, bottom: 84 })
      .bindMenu(this.buildMoreMenu());
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindSheet($$this.showModelPicker, this.ModelPickerSheetBuilder(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: ComposerTokens.SHEET_BG,
      onDisappear: (): void => {
        this.showModelPicker = false;
      },
    });
  }
}
