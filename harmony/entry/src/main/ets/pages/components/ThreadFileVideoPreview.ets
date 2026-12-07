import { IosTheme } from './IosTheme';

/**
 * One workspace video in the Files preview. ArkUI's Video owns the fetch and the transport
 * controls, so the signed asset URL stays inside this component: it is a bearer credential
 * for one file and is never logged, toasted, or drawn as text.
 *
 * Playback never starts on its own. The player is stopped when the preview closes, when the
 * app leaves the foreground (`t3AppForeground`, set by EntryAbility), and when the page
 * below it goes away.
 *
 * The page re-mints and hands a new `uri` to retry; a changed uri drops the last failure.
 */
@Component
export struct ThreadFileVideoPreview {
  @Prop @Watch('onUriChanged') uri: string = '';
  /** File name, for the accessibility label. */
  @Prop name: string = '';
  /** Re-mints the URL; a new `uri` clears the failure and reloads. */
  onRetry: () => void = (): void => {};

  @State failed: boolean = false;
  @StorageLink('t3AppForeground') @Watch('onForegroundChanged') appForeground: boolean = true;

  private readonly controller: VideoController = new VideoController();

  onUriChanged(): void {
    this.failed = false;
  }

  onForegroundChanged(): void {
    if (!this.appForeground) {
      this.halt();
    }
  }

  aboutToDisappear(): void {
    this.halt();
  }

  /** A controller that never reached the prepared state throws; the player is gone either way. */
  private halt(): void {
    try {
      this.controller.stop();
    } catch (_caught) {
      // Nothing is playing, so there is nothing to stop.
    }
  }

  build() {
    Stack() {
      Video({ src: this.uri, controller: this.controller })
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .autoPlay(false)
        .controls(true)
        .loop(false)
        .accessibilityText(this.name)
        .onError((): void => {
          this.halt();
          this.failed = true;
        });
      if (this.failed) {
        Column({ space: 8 }) {
          Text('Video unavailable')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .textAlign(TextAlign.Center);
          Text('The video could not be played.')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
          Button('Retry')
            .height(34)
            .fontSize(13)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick(() => {
              this.onRetry();
            });
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(24)
        .backgroundColor(IosTheme.SCREEN_BG);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SUBTLE_BG);
  }
}
