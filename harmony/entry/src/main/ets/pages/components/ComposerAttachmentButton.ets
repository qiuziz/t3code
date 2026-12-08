import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

@Component
export struct ComposerAttachmentButton {
  @Prop disabled: boolean = false;
  @Prop usesLargeControls: boolean = false;
  @Prop supportsFiles: boolean = true;

  onPickMedia: () => Promise<void> = async (): Promise<void> => {};
  onPickFiles: () => Promise<void> = async (): Promise<void> => {};
  /** Optional: insert a leading "/" so the draft can pick a skill by name (iOS slash menu). */
  onInsertSkillSlash: () => void = (): void => {};

  private iconSize(): number {
    return this.usesLargeControls ? 22 : 18;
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
    items.push({
      value: 'Skills',
      action: (): void => {
        this.onInsertSkillSlash();
      },
    });
    return items;
  }

  build() {
    if (!this.disabled && this.supportsFiles) {
      Row() {
        NativeIcon({ name: NativeIcons.PLUS, glyphSize: this.iconSize(), color: IosTheme.FOREGROUND });
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .bindMenu(this.buildAttachmentMenu());
    } else {
      Row() {
        NativeIcon({ name: NativeIcons.PLUS, glyphSize: this.iconSize(), color: IosTheme.FOREGROUND });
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
