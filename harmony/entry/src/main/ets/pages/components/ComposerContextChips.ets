import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';
import { FileIcon } from './FileIcon';
import { NativeIcon, NativeIcons } from './NativeIcons';

export type ComposerContextChipKind = 'file' | 'attachment' | 'thread' | 'pr' | 'context';

export interface ComposerContextChipItem {
  id: string;
  label: string;
  kind?: ComposerContextChipKind;
  attachmentMedia?: 'image' | 'video';
  removable?: boolean;
}

@Component
export struct ComposerContextChips {
  @Prop chips: ComposerContextChipItem[] = [];
  /** False while the owning composer is committing a send; a delete must not race it. */
  @Prop canRemove: boolean = true;

  onPressChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};
  onRemoveChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};

  // Exact same bundled semantic glyphs as iOS 2.5.0's contextChipIconSource.
  private semanticGlyph(chip: ComposerContextChipItem): Resource | null {
    if (chip.kind === 'pr') {
      return $r('app.media.t3_composer_chip_pr');
    }
    if (chip.kind === 'thread') {
      return $r('app.media.t3_composer_chip_thread');
    }
    if (chip.kind === 'attachment' && chip.attachmentMedia === 'image') {
      return $r('app.media.t3_composer_chip_image');
    }
    if (chip.kind === 'attachment' && chip.attachmentMedia === 'video') {
      return $r('app.media.t3_composer_chip_video');
    }
    return null;
  }

  private glyphTint(): ColorFilter {
    const color: string = IosTheme.FOREGROUND;
    const fallback: number = IosTheme.isDark ? 0xe5e5e5 : 0x27272a;
    const rgb: number = /^#[0-9a-f]{6}$/i.test(color) ? parseInt(color.substring(1), 16) : fallback;
    // Use the same premultiplied-safe tint convention as ProviderIcon.
    return new ColorFilter([
      0, 0, 0, ((rgb >> 16) & 255) / 255, 0,
      0, 0, 0, ((rgb >> 8) & 255) / 255, 0,
      0, 0, 0, (rgb & 255) / 255, 0,
      0, 0, 0, 1, 0,
    ]);
  }

  build() {
    if (this.chips.length > 0) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(
            this.chips,
            (chip: ComposerContextChipItem) => {
              Row({ space: 4 }) {
                // Preview and removal are sibling hit targets, so kind-specific
                // decoration and deleting a chip cannot open the preview.
                Row({ space: 4 }) {
                  if (this.semanticGlyph(chip) !== null) {
                    Image(this.semanticGlyph(chip)!)
                      .width(13)
                      .height(13)
                      .objectFit(ImageFit.Contain)
                      .colorFilter(this.glyphTint())
                      .draggable(false)
                      .accessibilityLevel('no');
                  } else if (chip.kind === 'file' || chip.kind === 'attachment') {
                    FileIcon({ path: chip.label, iconSize: 13 });
                  }

                  Text(chip.label)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(IosTheme.FOREGROUND)
                    .maxLines(1)
                    .constraintSize({ maxWidth: 180 })
                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                }
                .height('100%')
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.onPressChip(chip);
                });

                if (chip.removable === true && this.canRemove) {
                  Row() {
                    NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
                  }
                  .height('100%')
                  .padding({ left: 3, right: 1 })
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
              .alignItems(VerticalAlign.Center);
            },
            (chip: ComposerContextChipItem): string => `${chip.id}:${chip.label}:${chip.kind ?? ''}:${chip.attachmentMedia ?? ''}`,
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
