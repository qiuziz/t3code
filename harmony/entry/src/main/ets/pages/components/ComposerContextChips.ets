import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';

export type ComposerContextChipKind = 'file' | 'attachment' | 'thread' | 'pr' | 'context';

export interface ComposerContextChipItem {
  id: string;
  label: string;
  kind?: ComposerContextChipKind;
  removable?: boolean;
}

@Component
export struct ComposerContextChips {
  @Prop chips: ComposerContextChipItem[] = [];
  /** False while the owning composer is committing a send; a delete must not race it. */
  @Prop canRemove: boolean = true;

  onPressChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};
  onRemoveChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};

  private prefixForKind(kind?: ComposerContextChipKind): string {
    if (kind === 'file') {
      return '@';
    }
    if (kind === 'pr') {
      return '#';
    }
    if (kind === 'attachment') {
      return '•';
    }
    return '';
  }

  build() {
    if (this.chips.length > 0) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(
            this.chips,
            (chip: ComposerContextChipItem) => {
              Row({ space: 4 }) {
                if (this.prefixForKind(chip.kind).length > 0) {
                  Text(this.prefixForKind(chip.kind))
                    .fontSize(11)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(IosTheme.PRIMARY);
                }

                Text(chip.label)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.FOREGROUND)
                  .maxLines(1)
                  .constraintSize({ maxWidth: 180 })
                  .textOverflow({ overflow: TextOverflow.Ellipsis });

                if (chip.removable === true && this.canRemove) {
                  Text('✕')
                    .fontSize(10)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .padding({ left: 2, right: 2 })
                    .onClick(() => {
                      this.onRemoveChip(chip);
                    });
                }
              }
              .height(26)
              .padding({ left: 9, right: 9 })
              .borderRadius(13)
              .backgroundColor(ComposerTokens.CHIP_BG)
              .border({ width: 1, color: IosTheme.BORDER_SUBTLE })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.onPressChip(chip);
              });
            },
            (chip: ComposerContextChipItem): string => `${chip.id}:${chip.label}:${chip.kind ?? ''}`,
          );
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 2 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%');
    }
  }
}
