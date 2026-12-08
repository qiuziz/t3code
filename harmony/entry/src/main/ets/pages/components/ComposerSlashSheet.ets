import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';

/** One row in the Skills / slash panel (iOS Composer command menu parity). */
export interface ComposerSlashItem {
  id: string;
  /** 'command' inserts "/name "; 'skill' inserts "$name ". */
  kind: string;
  name: string;
  label: string;
  description: string;
}

@Component
export struct ComposerSlashSheet {
  @Prop items: ComposerSlashItem[] = [];
  @Prop title: string = 'Skills & commands';

  onSelect: (item: ComposerSlashItem) => void = (_item: ComposerSlashItem): void => {};
  onClose: () => void = (): void => {};

  @State query: string = '';

  private filtered(): ComposerSlashItem[] {
    const needle: string = this.query.trim().toLowerCase();
    if (needle.length === 0) {
      return this.items;
    }
    const out: ComposerSlashItem[] = [];
    for (let i: number = 0; i < this.items.length; i++) {
      const item: ComposerSlashItem = this.items[i];
      const hay: string = `${item.label} ${item.name} ${item.description}`.toLowerCase();
      if (hay.indexOf(needle) >= 0) {
        out.push(item);
      }
    }
    return out;
  }

  build() {
    Column() {
      Row() {
        Text(this.title)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Text('Done')
          .fontSize(16)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 12, right: 4, top: 8, bottom: 8 })
          .onClick(() => {
            this.onClose();
          });
      }
      .width('100%')
      .padding({ left: 16, right: 12, top: 14, bottom: 8 })
      .alignItems(VerticalAlign.Center);

      TextInput({ placeholder: 'Filter skills & commands', text: this.query })
        .height(40)
        .margin({ left: 16, right: 16, bottom: 8 })
        .backgroundColor(IosTheme.CARD_BG)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .fontColor(IosTheme.FOREGROUND)
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .onChange((value: string) => {
          this.query = value;
        });

      if (this.filtered().length === 0) {
        Column({ space: 8 }) {
          Text(this.items.length === 0 ? 'No skills or commands from this provider yet.' : 'No matches.')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
          Text('Provider skills appear after the server catalog syncs.')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        List({ space: 0 }) {
          ForEach(this.filtered(), (item: ComposerSlashItem) => {
            ListItem() {
              Column({ space: 2 }) {
                Text(item.label)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.FOREGROUND)
                  .width('100%');
                if (item.description.length > 0) {
                  Text(item.description)
                    .fontSize(12)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%');
                }
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .width('100%')
              .onClick(() => {
                this.onSelect(item);
              });
            };
          }, (item: ComposerSlashItem): string => item.id);
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .divider({
          strokeWidth: '1px',
          color: IosTheme.BORDER_SUBTLE,
          startMargin: 16,
          endMargin: 16,
        });
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ComposerTokens.SHEET_BG);
  }
}

/** Build the insertion text for a slash-panel row. */
export function slashInsertionText(item: ComposerSlashItem): string {
  if (item.kind === 'skill') {
    return `$${item.name} `;
  }
  return `/${item.name} `;
}
