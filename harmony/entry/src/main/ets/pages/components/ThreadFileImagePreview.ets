import { IosTheme } from './IosTheme';

/**
 * One workspace image in the Files preview. ArkUI's Image owns the fetch, so the signed
 * asset URL stays inside this component: it is a bearer credential for one file and is
 * never logged, toasted, or drawn as text.
 *
 * The page re-mints and hands a new `uri` to retry; a changed uri drops the last failure.
 */
@Component
export struct ThreadFileImagePreview {
  @Prop @Watch('onUriChanged') uri: string = '';
  /** File name, for the accessibility label. */
  @Prop name: string = '';
  /** Re-mints the URL; a new `uri` clears the failure and reloads. */
  onRetry: () => void = (): void => {};

  @State failed: boolean = false;

  onUriChanged(): void {
    this.failed = false;
  }

  build() {
    Stack() {
      Image(this.uri)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .padding(16)
        .draggable(false)
        .accessibilityText(this.name)
        .onError(() => {
          this.failed = true;
        });
      if (this.failed) {
        Column({ space: 8 }) {
          Text('Image unavailable')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .textAlign(TextAlign.Center);
          Text('The image could not be rendered.')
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
