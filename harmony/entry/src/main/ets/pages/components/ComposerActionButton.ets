import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';

export type ComposerActionKind = 'send' | 'stop' | 'resume' | 'queue' | 'steer';
export type ComposerFollowUpBehavior = 'queue' | 'steer';
export type ComposerActionVariant = 'primary' | 'danger';

export interface ComposerActionStateInput {
  draftText: string;
  attachmentCount: number;
  running: boolean;
  canStopThread: boolean;
  canSteerActiveTurn: boolean;
  followUpBehavior: ComposerFollowUpBehavior;
  canResumeQueue: boolean;
  resumingQueue: boolean;
  editingQueuedMessage: boolean;
  deliveryDeferred: boolean;
  canOperateThread: boolean;
  disconnected: boolean;
  sending: boolean;
  stopping: boolean;
}

export interface ComposerActionPresentation {
  kind: ComposerActionKind;
  variant: ComposerActionVariant;
  disabled: boolean;
  iconGlyph: string;
  label: string;
  offersFollowUpChoice: boolean;
  alternateKind: ComposerFollowUpBehavior | null;
}

/**
 * Pure presentation resolver aligned with iOS composerSendPresentation.ts
 * and ThreadComposer.tsx:309-317, 1055-1080.
 */
export function resolveComposerActionState(input: ComposerActionStateInput): ComposerActionPresentation {
  const hasContent: boolean = input.draftText.trim().length > 0 || input.attachmentCount > 0;
  const showStopAction: boolean = !hasContent && input.canStopThread && !input.editingQueuedMessage;
  if (showStopAction) {
    return {
      kind: 'stop',
      variant: 'danger',
      disabled: input.disconnected || input.stopping || !input.canOperateThread,
      iconGlyph: '■',
      label: 'Stop agent',
      offersFollowUpChoice: false,
      alternateKind: null,
    };
  }

  const showResumeAction: boolean = !hasContent && input.canResumeQueue && !input.editingQueuedMessage;
  if (showResumeAction) {
    return {
      kind: 'resume',
      variant: 'primary',
      disabled: input.disconnected || input.resumingQueue || !input.canOperateThread,
      iconGlyph: '▶',
      label: 'Resume thread',
      offersFollowUpChoice: false,
      alternateKind: null,
    };
  }

  const sendDisabled: boolean =
    !hasContent || input.disconnected || input.sending || !input.canOperateThread;

  if (input.editingQueuedMessage) {
    return {
      kind: 'send',
      variant: 'primary',
      disabled: sendDisabled,
      iconGlyph: '✓',
      label: 'Update queued message',
      offersFollowUpChoice: false,
      alternateKind: null,
    };
  }

  if (input.running) {
    const action: ComposerFollowUpBehavior =
      input.canSteerActiveTurn && input.followUpBehavior === 'steer' ? 'steer' : 'queue';
    const alternate: ComposerFollowUpBehavior | null = input.canSteerActiveTurn
      ? (action === 'steer' ? 'queue' : 'steer')
      : null;
    return {
      kind: action,
      variant: 'primary',
      disabled: sendDisabled,
      iconGlyph: action === 'steer' ? '↩' : '≡',
      label: action === 'steer' ? 'Steer' : 'Queue',
      offersFollowUpChoice: input.canSteerActiveTurn,
      alternateKind: alternate,
    };
  }

  return {
    kind: 'send',
    variant: 'primary',
    disabled: sendDisabled,
    iconGlyph: input.deliveryDeferred ? '≡' : '↑',
    label: input.deliveryDeferred ? 'Queue' : 'Send',
    offersFollowUpChoice: false,
    alternateKind: null,
  };
}

@Component
export struct ComposerMicButton {
  @Prop usesLargeControls: boolean = false;

  build() {
    Row() {
      Column({ space: 0 }) {
        Column()
          .width(7)
          .height(11)
          .borderRadius(3.5)
          .border({ width: 1.6, color: IosTheme.FOREGROUND_MUTED });
        Column()
          .width(11)
          .height(5)
          .margin({ top: -3 })
          .border({
            width: { left: 1.6, right: 1.6, bottom: 1.6, top: 0 },
            color: IosTheme.FOREGROUND_MUTED,
          })
          .borderRadius({ bottomLeft: 5.5, bottomRight: 5.5 });
        Column()
          .width(1.6)
          .height(3)
          .backgroundColor(IosTheme.FOREGROUND_MUTED);
      }
      .alignItems(HorizontalAlign.Center)
      .scale({ x: this.usesLargeControls ? 1.15 : 1.0, y: this.usesLargeControls ? 1.15 : 1.0 });
    }
    .width(44)
    .height(44)
    .borderRadius(22)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .enabled(false)
    .opacity(0.38);
  }
}

@Component
export struct ComposerActionButton {
  @Prop usesLargeControls: boolean = false;
  @Prop kind: ComposerActionKind = 'send';
  @Prop variant: ComposerActionVariant = 'primary';
  @Prop disabled: boolean = true;
  @Prop busy: boolean = false;
  @Prop iconGlyph: string = '↑';
  @Prop offersFollowUpChoice: boolean = false;
  @Prop alternateKind: ComposerFollowUpBehavior | null = null;

  onAction: () => void = (): void => {};
  onAlternateAction: (mode: ComposerFollowUpBehavior) => void = (_mode: ComposerFollowUpBehavior): void => {};

  private circleSize(): number {
    return this.usesLargeControls ? 44 : 30;
  }

  private circleBg(): string {
    if (this.variant === 'danger') {
      return IosTheme.DANGER_BG;
    }
    if (this.disabled) {
      return ComposerTokens.DISABLED_BG;
    }
    return IosTheme.PRIMARY;
  }

  private glyphColor(): string {
    if (this.variant === 'danger') {
      return IosTheme.DANGER_FG;
    }
    if (this.disabled) {
      return IosTheme.FOREGROUND;
    }
    return IosTheme.PRIMARY_FOREGROUND;
  }

  private symbolResource(): Resource {
    if (this.iconGlyph === '✓') {
      return $r('sys.symbol.checkmark');
    }
    if (this.kind === 'resume') {
      return $r('sys.symbol.play_fill');
    }
    if (this.kind === 'queue' || this.iconGlyph === '≡') {
      return $r('sys.symbol.line_3_horizontal');
    }
    if (this.kind === 'steer') {
      return $r('sys.symbol.arrow_up_left');
    }
    return $r('sys.symbol.arrow_up');
  }

  @Builder
  private FollowUpContextMenu() {
    Menu() {
      if (this.alternateKind !== null) {
        MenuItem({
          content: this.alternateKind === 'steer' ? 'Steer active turn' : 'Queue after turn',
        })
          .onClick(() => {
            if (this.alternateKind !== null) {
              this.onAlternateAction(this.alternateKind);
            }
          });
      }
    }
  }

  @Builder
  private InnerCircle() {
    Row() {
      if (this.busy && this.kind !== 'stop') {
        LoadingProgress()
          .width(this.usesLargeControls ? 18 : 14)
          .height(this.usesLargeControls ? 18 : 14)
          .color(this.variant === 'danger' ? IosTheme.DANGER_FG : IosTheme.PRIMARY_FOREGROUND);
      } else if (this.kind === 'stop') {
        // The stop control keeps its red square while the interrupt settles.
        Column()
          .width(this.usesLargeControls ? 12 : 10)
          .height(this.usesLargeControls ? 12 : 10)
          .borderRadius(2)
          .backgroundColor(IosTheme.DANGER_FG);
      } else {
        SymbolGlyph(this.symbolResource())
          .fontSize(this.usesLargeControls ? 20 : 14)
          .fontWeight(FontWeight.Bold)
          .fontColor([this.glyphColor()])
          .opacity(this.disabled && this.variant !== 'danger' ? 0.55 : 1.0);
      }
    }
    .width(this.circleSize())
    .height(this.circleSize())
    .borderRadius(this.circleSize() / 2)
    .backgroundColor(this.circleBg())
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center);
  }

  build() {
    if (this.offersFollowUpChoice && !this.disabled && this.alternateKind !== null) {
      Row() {
        this.InnerCircle();
      }
      .width(this.usesLargeControls ? 62 : 44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        if (!this.disabled && !this.busy) {
          this.onAction();
        }
      })
      .bindContextMenu(this.FollowUpContextMenu, ResponseType.LongPress);
    } else {
      Row() {
        this.InnerCircle();
      }
      .width(this.usesLargeControls ? 62 : 44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        if (!this.disabled && !this.busy) {
          this.onAction();
        }
      });
    }
  }
}
