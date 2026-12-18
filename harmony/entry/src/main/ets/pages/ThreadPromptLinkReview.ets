import { IosTheme } from './components/IosTheme';

@Component
export struct ThreadPromptLinkReview {
  @Prop fromShare: boolean = false;
  @Prop prompt: string = '';
  @Prop threadTitle: string = '';
  onCancel: () => void = (): void => {};
  onUse: () => void = (): void => {};

  build() {
    Column({ space: 12 }) {
      Text(this.fromShare ? 'Review shared text' : 'Review linked prompt')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%');
      Text(this.threadTitle.length > 0 ? this.threadTitle : 'Current conversation')
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
      Text('External text. Review it before adding it to your empty draft. This will not send a message.')
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
      Scroll() {
        Text(this.prompt)
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%')
          .padding(12);
      }
      .layoutWeight(1)
      .width('100%')
      .backgroundColor(IosTheme.CARD_BG)
      .borderRadius(12);
      Row({ space: 8 }) {
        Button('Cancel')
          .layoutWeight(1)
          .onClick((): void => { this.onCancel(); });
        Button('Add to draft')
          .layoutWeight(1)
          .onClick((): void => { this.onUse(); });
      }
      .width('100%');
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}

