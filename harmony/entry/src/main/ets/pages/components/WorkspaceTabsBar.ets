import { IosTheme } from './IosTheme';

const SELECTED_COLOR: string = '#A32C91';
const SELECTED_BACKGROUND: string = '#F3E9F3';

@Component
export struct WorkspaceTabsBar {
  @Prop selectedPage: string = '';
  @Prop showCompose: boolean = false;
  @Prop canCompose: boolean = false;
  onSelect: (page: string) => void = (_page: string): void => {};
  onCompose: () => void = (): void => {};

  @Builder
  private Tab(page: string, label: string, glyph: Resource) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      if (page === 'pull-requests') {
        Image(glyph)
          .width(21)
          .height(21)
          .objectFit(ImageFit.Contain)
          .fillColor(this.selectedPage === page ? SELECTED_COLOR : IosTheme.FOREGROUND);
      } else {
        SymbolGlyph(glyph)
          .fontSize(21)
          .fontColor([this.selectedPage === page ? SELECTED_COLOR : IosTheme.FOREGROUND]);
      }
    }
    .height(44)
    .layoutWeight(1)
    .backgroundColor(this.selectedPage === page ? SELECTED_BACKGROUND : Color.Transparent)
    .accessibilityText(label)
    .onClick(() => {
      this.onSelect(page);
    });
  }

  build() {
    Row({ space: 12 }) {
      Row({ space: 2 }) {
        this.Tab('', 'Chats', this.selectedPage === '' ? $r('sys.symbol.message_fill') : $r('sys.symbol.message'));
        this.Tab('pull-requests', 'Pull requests', $r('app.media.pull_request_tab'));
        this.Tab('usage', 'Usage', $r('sys.symbol.histogram'));
        this.Tab('settings', 'Settings', $r('sys.symbol.gearshape'));
      }
      .constraintSize({ maxWidth: 336 })
      .layoutWeight(1)
      .padding(3)
      .borderRadius(28)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER_SUBTLE })
      .shadow({ radius: 10, color: '#12000000', offsetY: 2 });

      if (this.showCompose) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(22)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(50)
        .height(50)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER_SUBTLE })
        .shadow({ radius: 10, color: '#12000000', offsetY: 2 })
        .accessibilityText('New chat')
        .enabled(this.canCompose)
        .opacity(this.canCompose ? 1 : 0.55)
        .onClick(() => {
          this.onCompose();
        });
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 4, bottom: 8 })
    .justifyContent(FlexAlign.Center)
    // Transparent so the pill floats over the list like iOS.
    .backgroundColor(Color.Transparent);
  }
}
