import { IosTheme } from './IosTheme';

@Component
export struct ComposerAttachmentButton {
  @Prop disabled: boolean = false;
  @Prop usesLargeControls: boolean = false;
  @Prop supportsFiles: boolean = true;

  onPickMedia: () => Promise<void> = async (): Promise<void> => {};
  onPickFiles: () => Promise<void> = async (): Promise<void> => {};

  private iconSize(): number {
    return this.usesLargeControls ? 24 : 20;
  }

  private strokeWidth(): number {
    return this.usesLargeControls ? 2.0 : 1.8;
  }

  private buildAttachmentMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: 'Photo Library',
      action: (): void => {
        this.onPickMedia();
      },
    });
    items.push({
      value: 'Choose Files',
      action: (): void => {
        this.onPickFiles();
      },
    });
    return items;
  }

  @Builder
  private PlusGlyph() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(this.iconSize())
        .height(this.strokeWidth())
        .borderRadius(1)
        .backgroundColor(IosTheme.FOREGROUND);
      Column()
        .width(this.strokeWidth())
        .height(this.iconSize())
        .borderRadius(1)
        .backgroundColor(IosTheme.FOREGROUND);
    }
    .width(this.iconSize())
    .height(this.iconSize());
  }

  build() {
    if (!this.disabled && this.supportsFiles) {
      Row() {
        this.PlusGlyph();
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .bindMenu(this.buildAttachmentMenu());
    } else {
      Row() {
        this.PlusGlyph();
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .enabled(!this.disabled)
      .opacity(this.disabled ? 0.5 : 1)
      .onClick(() => {
        if (!this.disabled) {
          this.onPickMedia();
        }
      });
    }
  }
}
