/**
 * Composer dictation control, matching the iOS record / cancel / confirm flow.
 *
 * The owning composer supplies the draft accessors and keeps this component
 * mounted; the parent hides its normal row while `onActiveChange(true)` and
 * blocks submission while `onBusyChange(true)`.
 */

import { IosTheme } from './IosTheme';
import {
  IDLE_VOICE_INPUT_STATE,
  resolveVoiceComposerPresentation,
  VOICE_WAVEFORM_SAMPLE_COUNT,
  VoiceDraftSnapshot,
  VoiceInputState,
} from '../../voice/VoiceInputTypes';
import { voiceInputSession, VoiceInputSnapshot } from '../../voice/VoiceInputSession';

function silentLevels(): number[] {
  const levels: number[] = [];
  for (let index: number = 0; index < VOICE_WAVEFORM_SAMPLE_COUNT; index += 1) {
    levels.push(0);
  }
  return levels;
}

const SILENT_LEVELS: number[] = silentLevels();

@Component
export struct VoiceInputButton {
  @Prop @Watch('handleOwnerKeyChange') ownerKey: string = '';
  @Prop disabled: boolean = false;
  @Prop usesLargeControls: boolean = false;
  @StorageProp('t3AppForeground') @Watch('handleAppForegroundChange')
  appForeground: boolean = true;

  readDraft: () => VoiceDraftSnapshot | null = (): VoiceDraftSnapshot | null => null;
  commitDraft: (text: string, cursor: number) => void = (_text: string, _cursor: number): void => {};
  onActiveChange: (active: boolean) => void = (_active: boolean): void => {};
  onBusyChange: (busy: boolean) => void = (_busy: boolean): void => {};
  onErrorChange: (error: string) => void = (_error: string): void => {};

  @State state: VoiceInputState = IDLE_VOICE_INPUT_STATE;
  @State elapsedSeconds: number = 0;
  @State levels: number[] = SILENT_LEVELS;

  private unsubscribe: (() => void) | null = null;
  private lastOwnerKey: string = '';
  private lastActive: boolean = false;
  private lastBusy: boolean = false;
  private lastError: string = '';

  aboutToAppear(): void {
    this.lastOwnerKey = this.ownerKey;
    this.unsubscribe = voiceInputSession.subscribe((): void => {
      this.sync();
    });
    this.sync();
  }

  aboutToDisappear(): void {
    if (this.unsubscribe !== null) {
      this.unsubscribe();
      this.unsubscribe = null;
    }
    const snapshot: VoiceInputSnapshot = voiceInputSession.snapshot();
    if (snapshot.ownerKey.length > 0 && snapshot.ownerKey === this.lastOwnerKey) {
      voiceInputSession.cancel();
    }
  }

  private sync(): void {
    const snapshot: VoiceInputSnapshot = voiceInputSession.snapshot();
    const owned: boolean = snapshot.ownerKey.length > 0 && snapshot.ownerKey === this.ownerKey;
    this.state = owned ? snapshot.state : IDLE_VOICE_INPUT_STATE;
    this.elapsedSeconds = owned ? snapshot.elapsedSeconds : 0;
    this.levels = owned ? snapshot.levels : SILENT_LEVELS;

    const active: boolean = owned && this.phaseIsActive(this.state.phase);
    if (active !== this.lastActive) {
      this.lastActive = active;
      this.onActiveChange(active);
    }
    const busy: boolean = owned && this.phaseIsBusy(this.state.phase);
    if (busy !== this.lastBusy) {
      this.lastBusy = busy;
      this.onBusyChange(busy);
    }
    const errorText: string = owned && this.state.phase === 'error' ? this.state.error : '';
    if (errorText !== this.lastError) {
      this.lastError = errorText;
      this.onErrorChange(errorText);
    }
  }

  private handleOwnerKeyChange(): void {
    const snapshot: VoiceInputSnapshot = voiceInputSession.snapshot();
    if (snapshot.ownerKey.length > 0 && snapshot.ownerKey === this.lastOwnerKey) {
      voiceInputSession.cancel();
    }
    this.lastOwnerKey = this.ownerKey;
    this.sync();
  }

  private handleAppForegroundChange(): void {
    if (!this.appForeground) {
      voiceInputSession.appMovedToBackground();
    }
  }

  private phaseIsActive(phase: string): boolean {
    return phase === 'preparing' || phase === 'recording' || phase === 'transcribing';
  }

  private phaseIsBusy(phase: string): boolean {
    return this.phaseIsActive(phase);
  }

  private isActive(): boolean {
    return this.phaseIsActive(this.state.phase);
  }

  private hitSize(): number {
    return this.usesLargeControls ? 56 : 44;
  }

  private confirmSize(): number {
    return this.usesLargeControls ? 44 : 30;
  }

  private elapsedLabel(): string {
    const seconds: number = Math.max(0, Math.floor(this.elapsedSeconds));
    const minutes: number = Math.floor(seconds / 60);
    const remainder: number = seconds % 60;
    return `${minutes}:${remainder < 10 ? '0' : ''}${remainder}`;
  }

  private handleMicTap(): void {
    if (this.disabled) {
      return;
    }
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    void voiceInputSession.start(
      {
        ownerKey: this.ownerKey,
        readDraft: this.readDraft,
        commitDraft: this.commitDraft,
      },
      context,
    );
  }

  @Builder
  private MicGlyph() {
    SymbolGlyph($r('sys.symbol.mic'))
      .fontSize(this.usesLargeControls ? 22 : 18)
      .fontColor([IosTheme.FOREGROUND]);
  }

  @Builder
  private Waveform() {
    // Slightly taller bars + tighter gap so levels read while dictating (iOS mic chrome).
    Row({ space: 1.5 }) {
      ForEach(
        this.levels,
        (level: number) => {
          Column()
            .width(2.5)
            .height(3 + level * 14)
            .borderRadius(1.25)
            .backgroundColor(IosTheme.FOREGROUND);
        },
        (level: number, index: number): string => `${index}:${Math.round(level * 20)}`,
      );
    }
    .height(18)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private CancelButton() {
    Row() {
      Text('✕')
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      voiceInputSession.cancel();
    });
  }

  @Builder
  private ConfirmButton() {
    Row() {
      Row() {
        if (this.state.phase === 'recording') {
          Text('✓')
            .fontSize(this.usesLargeControls ? 18 : 15)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.PRIMARY_FOREGROUND);
        } else {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(IosTheme.PRIMARY_FOREGROUND);
        }
      }
      .width(this.confirmSize())
      .height(this.confirmSize())
      .borderRadius(this.confirmSize() / 2)
      .backgroundColor(
        this.state.phase === 'recording' ? IosTheme.PRIMARY : IosTheme.PRIMARY_DISABLED_BG,
      )
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center);
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (this.state.phase === 'recording') {
        void voiceInputSession.stop();
      }
    });
  }

  @Builder
  private ActiveToolbar() {
    Row({ space: 4 }) {
      this.CancelButton();
      if (this.state.phase === 'recording') {
        Row() {
          this.Waveform();
        }
        .layoutWeight(1)
        .height(14)
        .justifyContent(FlexAlign.Start)
        .alignItems(VerticalAlign.Center);

        Text(this.elapsedLabel())
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1);
      } else {
        Text(resolveVoiceComposerPresentation(this.state, this.elapsedSeconds).statusLabel)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .layoutWeight(1);
      }
      this.ConfirmButton();
    }
    .width('100%')
    .height(this.usesLargeControls ? 56 : 44)
    .padding({ left: 4, right: 4 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private IdleButton() {
    Row() {
      this.MicGlyph();
    }
    .width(this.hitSize())
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .opacity(this.disabled ? 0.38 : 1)
    .enabled(!this.disabled)
    .onClick(() => {
      this.handleMicTap();
    });
  }

  build() {
    if (this.isActive()) {
      this.ActiveToolbar();
    } else {
      this.IdleButton();
    }
  }
}
