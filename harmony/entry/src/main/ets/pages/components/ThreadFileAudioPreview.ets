import { BusinessError } from '@kit.BasicServicesKit';
import { media } from '@kit.MediaKit';
import { IosTheme } from './IosTheme';

/** iOS `AudioFilePreview` seek buttons move 15 seconds. */
const SEEK_STEP_MS: number = 15_000;

/** Mirrors iOS `timestamp`: whole minutes and zero-padded seconds, never negative. */
function formatAudioTime(ms: number): string {
  const seconds: number = Number.isFinite(ms) ? Math.max(0, Math.floor(ms / 1000)) : 0;
  const remainder: number = seconds % 60;
  return `${Math.floor(seconds / 60)}:${remainder < 10 ? `0${remainder}` : `${remainder}`}`;
}

/**
 * One workspace audio file in the Files preview, played by the native
 * `media.AVPlayer` (API 9+, crossplatform since 12). ArkUI can stream the same signed,
 * same-origin URL the image and video previews use, so the URI stays inside this
 * component: it is a bearer credential for one file and is never logged or drawn.
 *
 * Playback never starts on its own, mirroring iOS `AudioFilePreview`: pressing Play
 * prepares nothing further and plays; Pause stops at the current position, and -15s/+15s
 * seek within the prepared media. `prepare()` runs as soon as the URI arrives only to
 * learn the duration and make Play immediate.
 *
 * The player is released when this preview unmounts and when the app leaves the
 * foreground; a background release remembers the position and seeks back to it once
 * the foreground rebuilds the player. Every AVPlayer callback checks that it still owns
 * the current instance, so a released or replaced player can never write into the UI.
 */
@Component
export struct ThreadFileAudioPreview {
  @Prop @Watch('onUriChanged') uri: string = '';
  /** Re-mints the URL; a new `uri` clears the failure and reloads. */
  onRetry: () => void = (): void => {};

  @State isLoaded: boolean = false;
  @State isPlaying: boolean = false;
  @State playRequested: boolean = false;
  @State positionMs: number = 0;
  @State durationMs: number = 0;
  @State failed: boolean = false;
  @StorageLink('t3AppForeground') @Watch('onForegroundChanged') appForeground: boolean = true;

  private player: media.AVPlayer | null = null;
  /** Bumped on every load and release; a stale `createAVPlayer`/`prepare` result is dropped. */
  private loadToken: number = 0;
  private disposed: boolean = false;
  /** Position to restore after a background release; negative means there is none. */
  private pendingSeekMs: number = -1;

  aboutToAppear(): void {
    if (this.appForeground) {
      this.load();
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.releasePlayer();
  }

  onUriChanged(): void {
    this.failed = false;
    this.isLoaded = false;
    this.isPlaying = false;
    this.playRequested = false;
    this.positionMs = 0;
    this.durationMs = 0;
    this.pendingSeekMs = -1;
    this.releasePlayer();
    if (this.appForeground) {
      this.load();
    }
  }

  onForegroundChanged(): void {
    if (!this.appForeground) {
      this.pendingSeekMs = this.positionMs;
      this.releasePlayer();
      this.isLoaded = false;
      this.isPlaying = false;
      this.playRequested = false;
      return;
    }
    if (this.uri.length > 0 && this.player === null && !this.failed) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    const target: string = this.uri;
    if (target.length === 0 || this.disposed) {
      return;
    }
    const token: number = ++this.loadToken;
    let player: media.AVPlayer;
    try {
      player = await media.createAVPlayer();
    } catch (_caught) {
      if (token === this.loadToken) {
        this.fail();
      }
      return;
    }
    // A newer load, a release, or unmount happened while the player was being created.
    if (token !== this.loadToken || this.disposed) {
      player.release().catch((): void => {});
      return;
    }
    this.player = player;
    this.bindPlayer(player);
    try {
      // `url` may only be set in the idle state, which is exactly where creation leaves it.
      player.url = target;
    } catch (_caught) {
      if (this.player === player && token === this.loadToken) {
        this.fail();
      }
    }
  }

  private async preparePlayer(player: media.AVPlayer): Promise<void> {
    try {
      await player.prepare();
    } catch (_caught) {
      if (this.player === player) {
        this.fail();
      }
    }
  }

  /** Every callback is owned by one player instance; a stale one returns without touching state. */
  private bindPlayer(player: media.AVPlayer): void {
    player.on('stateChange', (state: media.AVPlayerState, _reason: media.StateChangeReason): void => {
      if (this.player !== player) {
        return;
      }
      this.handleState(player, state);
    });
    player.on('timeUpdate', (timeMs: number): void => {
      if (this.player !== player) {
        return;
      }
      const next: number = Math.max(0, Math.floor(timeMs));
      this.positionMs = this.durationMs > 0 ? Math.min(next, this.durationMs) : next;
    });
    player.on('durationUpdate', (durationMs: number): void => {
      if (this.player !== player) {
        return;
      }
      this.applyDuration(durationMs);
    });
    player.on('error', (_error: BusinessError): void => {
      if (this.player !== player) {
        return;
      }
      this.fail();
    });
  }

  private handleState(player: media.AVPlayer, state: media.AVPlayerState): void {
    if (state === 'initialized') {
      void this.preparePlayer(player);
    } else if (state === 'prepared') {
      this.isLoaded = true;
      this.applyDuration(player.duration);
      if (this.pendingSeekMs >= 0) {
        const target: number = this.durationMs > 0
          ? Math.min(this.pendingSeekMs, this.durationMs)
          : this.pendingSeekMs;
        this.pendingSeekMs = -1;
        this.seekTo(target);
      }
      if (this.playRequested) {
        this.startPlayback();
      }
    } else if (state === 'playing') {
      this.isLoaded = true;
      this.isPlaying = true;
    } else if (state === 'paused') {
      this.isPlaying = false;
    } else if (state === 'completed') {
      this.isPlaying = false;
      this.playRequested = false;
      this.positionMs = this.durationMs;
    } else if (state === 'error') {
      this.fail();
    }
  }

  private applyDuration(durationMs: number): void {
    if (!Number.isFinite(durationMs) || durationMs <= 0) {
      return;
    }
    this.durationMs = Math.floor(durationMs);
    if (this.positionMs > this.durationMs) {
      this.positionMs = this.durationMs;
    }
  }

  private togglePlayback(): void {
    if (this.isPlaying || this.playRequested) {
      this.playRequested = false;
      const player: media.AVPlayer | null = this.player;
      if (player !== null && player.state === 'playing') {
        player.pause().catch((): void => {});
      }
      return;
    }
    this.playRequested = true;
    if (this.isLoaded) {
      this.startPlayback();
    }
  }

  private async startPlayback(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    // Play is allowed in prepared, paused, and completed; restart from the top after the end.
    if (this.durationMs > 0 && this.positionMs >= this.durationMs) {
      this.seekTo(0);
    }
    try {
      await player.play();
      if (this.player !== player) {
        return;
      }
      this.isPlaying = true;
    } catch (_caught) {
      // A rejected play that still reached playing is a duplicate tap, not a failure.
      if (this.player === player && player.state !== 'playing') {
        this.fail();
      }
    }
  }

  private seekTo(ms: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null || !this.isLoaded) {
      return;
    }
    const upper: number = this.durationMs > 0 ? this.durationMs : ms;
    const target: number = Math.max(0, Math.min(ms, upper));
    this.positionMs = target;
    try {
      player.seek(target);
    } catch (_caught) {
      this.fail();
    }
  }

  private seekBy(deltaMs: number): void {
    this.seekTo(this.positionMs + deltaMs);
  }

  private fail(): void {
    this.failed = true;
    this.isLoaded = false;
    this.isPlaying = false;
    this.playRequested = false;
  }

  private releasePlayer(): void {
    this.loadToken++;
    const player: media.AVPlayer | null = this.player;
    this.player = null;
    if (player === null) {
      return;
    }
    try {
      player.off('stateChange');
      player.off('timeUpdate');
      player.off('durationUpdate');
      player.off('error');
    } catch (_caught) {
      // A player that already errored may reject listener removal; release still runs.
    }
    player.release().catch((): void => {});
  }

  private playLabel(): string {
    if (this.isPlaying || this.playRequested) {
      return 'Pause';
    }
    return this.isLoaded ? 'Play' : 'Loading…';
  }

  @Builder
  private ErrorBlock() {
    Column({ space: 12 }) {
      Text('This audio could not be played. Try again or save it to open in another app.')
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .textAlign(TextAlign.Center);
      Button('Try again')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.onRetry();
        });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center);
  }

  build() {
    Column({ space: 20 }) {
      Text(`${formatAudioTime(this.positionMs)} / ${formatAudioTime(this.durationMs)}`)
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND_MUTED);

      Row({ space: 16 }) {
        Button('-15s')
          .height(36)
          .fontSize(14)
          .backgroundColor(Color.Transparent)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.isLoaded)
          .accessibilityText('Back 15 seconds')
          .onClick(() => {
            this.seekBy(-SEEK_STEP_MS);
          });
        Button(this.playLabel())
          .height(36)
          .fontSize(14)
          .constraintSize({ minWidth: 88 })
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.isLoaded || this.playRequested)
          .onClick(() => {
            this.togglePlayback();
          });
        Button('+15s')
          .height(36)
          .fontSize(14)
          .backgroundColor(Color.Transparent)
          .fontColor(IosTheme.FOREGROUND)
          .enabled(this.isLoaded)
          .accessibilityText('Forward 15 seconds')
          .onClick(() => {
            this.seekBy(SEEK_STEP_MS);
          });
      }
      .justifyContent(FlexAlign.Center);

      if (this.failed) {
        this.ErrorBlock();
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }
}
