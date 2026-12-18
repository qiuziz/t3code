import { webview } from '@kit.ArkWeb';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

export function extractPreviewUrlsFromText(texts: string[]): string[] {
  const seen: Set<string> = new Set<string>();
  const result: string[] = [];
  const pattern: RegExp = /https?:\/\/[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%-]+/g;
  for (let i: number = texts.length - 1; i >= 0; i--) {
    const raw: string = texts[i];
    if (raw.length === 0) {
      continue;
    }
    const matches: RegExpMatchArray | null = raw.match(pattern);
    if (matches === null) {
      continue;
    }
    for (let j: number = 0; j < matches.length; j++) {
      let url: string = matches[j].replace(/[.,);\]>]+$/, '');
      if (url.length < 10 || seen.has(url)) {
        continue;
      }
      seen.add(url);
      result.push(url);
      if (result.length >= 8) {
        return result;
      }
    }
  }
  return result;
}

@Component
export struct ThreadTunnelPreviewModal {
  @Prop candidateUrls: string[] = [];
  @Prop initialUrl: string = '';
  onClose: () => void = (): void => {};

  @State private urlInput: string = '';
  @State private loadedUrl: string = '';
  @State private loading: boolean = false;
  @State private loadError: string = '';
  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const start: string = this.initialUrl.trim().length > 0
      ? this.initialUrl.trim()
      : (this.candidateUrls.length > 0 ? this.candidateUrls[0] : '');
    this.urlInput = start;
    this.loadedUrl = start;
  }

  private openUrl(raw: string): void {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return;
    }
    const normalized: string = (trimmed.startsWith('http://') || trimmed.startsWith('https://'))
      ? trimmed
      : `https://${trimmed}`;
    this.urlInput = normalized;
    this.loadError = '';
    if (this.loadedUrl === normalized) {
      try {
        this.webController.refresh();
      } catch (_e) {
        // ignore if controller not yet attached
      }
      return;
    }
    this.loadedUrl = normalized;
    try {
      this.webController.loadUrl(normalized);
    } catch (_e) {
      // Initial Web({ src }) will load when mounted.
    }
  }

  build() {
    Column({ space: 0 }) {
      Row({ space: 8 }) {
        Text('Browser / Tunnel preview')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(1);
        Row() {
          NativeIcon({ name: NativeIcons.REFRESH, glyphSize: 16, color: IosTheme.FOREGROUND });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          if (this.loadedUrl.length > 0) {
            try {
              this.webController.refresh();
            } catch (_e) {}
          }
        });
        Row() {
          NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 16, color: IosTheme.FOREGROUND });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onClose();
        });
      }
      .width('100%')
      .padding({ left: 16, right: 14, top: 12, bottom: 8 });

      Row({ space: 8 }) {
        TextInput({ placeholder: 'https:// or http://localhost:3000', text: $$this.urlInput })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(IosTheme.CARD_BG)
          .borderRadius(10)
          .border({ width: '1px', color: IosTheme.BORDER })
          .padding({ left: 10, right: 10 })
          .onSubmit(() => {
            this.openUrl(this.urlInput);
          });
        Button('Go')
          .height(38)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .borderRadius(10)
          .onClick(() => {
            this.openUrl(this.urlInput);
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 });

      if (this.candidateUrls.length > 0) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.candidateUrls, (url: string) => {
              Text(url.replace(/^https?:\/\//, ''))
                .fontSize(11)
                .fontColor(this.loadedUrl === url ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
                .maxLines(1)
                .constraintSize({ maxWidth: 220 })
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                .borderRadius(12)
                .backgroundColor(this.loadedUrl === url ? IosTheme.PRIMARY : IosTheme.CARD_BG)
                .border({ width: '1px', color: IosTheme.BORDER })
                .onClick(() => {
                  this.openUrl(url);
                });
            }, (url: string): string => url);
          }
          .padding({ left: 16, right: 16 });
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ bottom: 8 });
      }

      Divider().strokeWidth('1px').color(IosTheme.SEPARATOR);

      if (this.loadedUrl.length === 0) {
        Column({ space: 8 }) {
          NativeIcon({ name: NativeIcons.GLOBE, glyphSize: 28, color: IosTheme.FOREGROUND_TERTIARY });
          Text('Enter a preview or tunnel URL to inspect it here.')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center);
      } else {
        Stack({ alignContent: Alignment.Top }) {
          Web({ src: this.loadedUrl, controller: this.webController })
            .width('100%')
            .height('100%')
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .onPageBegin(() => {
              this.loading = true;
              this.loadError = '';
            })
            .onPageEnd(() => {
              this.loading = false;
            })
            .onErrorReceive((event) => {
              this.loading = false;
              const info: string = event?.error?.getErrorInfo() ?? 'Unable to load preview URL.';
              this.loadError = info;
            });

          if (this.loading) {
            Progress({ value: 50, total: 100, type: ProgressType.Linear })
              .width('100%')
              .height(2)
              .color(IosTheme.PRIMARY);
          }

          if (this.loadError.length > 0) {
            Text(this.loadError)
              .fontSize(12)
              .fontColor(IosTheme.DANGER_FG)
              .backgroundColor(IosTheme.DANGER_BG)
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .width('100%');
          }
        }
        .width('100%')
        .layoutWeight(1);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
