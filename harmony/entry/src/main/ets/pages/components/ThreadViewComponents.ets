import { ThreadMessage } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { formatMessageTimestamp } from './ThreadListModel';
import {
  MarkdownBlock,
  MarkdownInlineSpan,
  TableAlign,
  parseInlineSpans,
  parseMarkdownBlocks,
} from './MarkdownParser';

interface MessageExtraFields {
  updatedAt?: string;
  streaming?: boolean;
}

export class ThreadMessageDataSource implements IDataSource {
  private items: ThreadMessage[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): ThreadMessage {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const idx: number = this.listeners.indexOf(listener);
    if (idx >= 0) {
      this.listeners.splice(idx, 1);
    }
  }

  replaceData(nextItems: ThreadMessage[]): void {
    this.items = nextItems.slice();
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}

function resolveAssistantTimestamp(message: ThreadMessage): string {
  const rawObj: object = message as object;
  const extra: MessageExtraFields = rawObj as MessageExtraFields;
  if (typeof extra.updatedAt === 'string' && extra.updatedAt.trim().length > 0) {
    return extra.updatedAt;
  }
  return message.createdAt;
}

function isMessageStreaming(message: ThreadMessage): boolean {
  if (message.pending) {
    return true;
  }
  const rawObj: object = message as object;
  const extra: MessageExtraFields = rawObj as MessageExtraFields;
  return extra.streaming === true;
}

@Component
export struct MarkdownMessageContent {
  @Prop text: string = '';

  @Builder
  private InlineText(content: string, fontSize: number, lineHeight: number, color: string, boldDefault: boolean) {
    Text() {
      ForEach(
        parseInlineSpans(content),
        (span: MarkdownInlineSpan) => {
          Span(span.text)
            .fontFamily(span.isCode ? 'monospace' : 'sans-serif')
            .fontSize(span.isCode ? Math.max(12, fontSize - 1) : fontSize)
            .fontColor(span.isCode ? IosTheme.PRIMARY : color)
            .fontWeight(span.isBold || boldDefault ? FontWeight.Bold : FontWeight.Normal);
        },
        (span: MarkdownInlineSpan, index: number): string => `${index}:${span.isCode ? 'c' : 'n'}:${span.isBold ? 'b' : 'n'}:${span.text}`,
      );
    }
    .lineHeight(lineHeight)
    .copyOption(CopyOptions.LocalDevice)
    .width('100%');
  }

  /** Fixed per-column widths so every row lines up; content wider than the screen scrolls. */
  private computeTableColumnWidths(block: MarkdownBlock): number[] {
    const widths: number[] = [];
    for (let c: number = 0; c < block.headers.length; c++) {
      let maxChars: number = this.displayWidth(block.headers[c]);
      for (let r: number = 0; r < block.rows.length; r++) {
        const row: string[] = block.rows[r];
        if (c < row.length) {
          const w: number = this.displayWidth(row[c]);
          if (w > maxChars) {
            maxChars = w;
          }
        }
      }
      // ~7vp per half-width char at 12sp monospace, plus 12vp padding; floor at 60vp.
      const measured: number = maxChars * 7 + 12;
      widths.push(measured > 60 ? measured : 60);
    }
    return widths;
  }

  /** Counts CJK / full-width characters as two columns for width estimation. */
  private displayWidth(text: string): number {
    let total: number = 0;
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      total += code > 0x2e80 ? 2 : 1;
    }
    return total;
  }

  @Builder
  private TableCell(content: string, width: number, align: TableAlign, isHeader: boolean) {
    Column() {
      this.InlineText(content, 12, 18, IosTheme.FOREGROUND, isHeader);
    }
    .width(width)
    .padding(6)
    .backgroundColor(isHeader ? IosTheme.SUBTLE_BG : IosTheme.CARD_BG)
    .alignItems(align === 'center' ? HorizontalAlign.Center :
      (align === 'right' ? HorizontalAlign.End : HorizontalAlign.Start));
  }

  /** The rendered content of every table row, so a streamed table re-renders itself. */
  private tableRowsKey(block: MarkdownBlock): string {
    if (block.kind !== 'table') {
      return String(block.rows.length);
    }
    const rows: string[] = [];
    for (let i = 0; i < block.rows.length; i++) {
      rows.push(block.rows[i].join('\u0001'));
    }
    return rows.join('\u0002');
  }

  @Builder
  private TableBlock(block: MarkdownBlock, widths: number[]) {
    Scroll() {
      Column({ space: 0 }) {
        Row({ space: 0 }) {
          ForEach(
            block.headers,
            (header: string, colIndex: number) => {
              this.TableCell(header, widths[colIndex], block.aligns[colIndex], true);
            },
            (header: string, colIndex: number): string => `header-${colIndex}-${header}`,
          );
        }
        .width('auto')
        .border({ width: { top: 1, left: 1, right: 1 }, color: IosTheme.BORDER });

        ForEach(
          block.rows,
          (row: string[], rowIndex: number) => {
            Row({ space: 0 }) {
              ForEach(
                row,
                (cell: string, colIndex: number) => {
                  this.TableCell(cell, widths[colIndex], block.aligns[colIndex], false);
                },
                (cell: string, colIndex: number): string => `row${rowIndex}-col${colIndex}-${cell}`,
              );
            }
            .width('auto')
            .border({ width: { left: 1, right: 1, bottom: 1 }, color: IosTheme.BORDER });
          },
          (row: string[], rowIndex: number): string => `row-${rowIndex}-${row.join(',')}`,
        );
      }
      .alignItems(HorizontalAlign.Start);
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%');
  }

  build() {
    Column({ space: 8 }) {
      ForEach(
        parseMarkdownBlocks(this.text),
        (block: MarkdownBlock) => {
          if (block.kind === 'table') {
            this.TableBlock(block, this.computeTableColumnWidths(block));
          } else if (block.kind === 'code') {
            Column() {
              if (block.language.length > 0) {
                Row() {
                  Text(block.language)
                    .fontSize(11)
                    .fontFamily('monospace')
                    .fontColor(IosTheme.FOREGROUND_TERTIARY);
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 6, bottom: 5 })
                .backgroundColor(IosTheme.SUBTLE_BG);

                Divider()
                  .strokeWidth('1px')
                  .color(IosTheme.BORDER);
              }

              Scroll() {
                Text(block.text)
                  .fontFamily('monospace')
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor(IosTheme.FOREGROUND)
                  .copyOption(CopyOptions.LocalDevice)
                  .padding({ left: 12, right: 12, top: 10, bottom: 10 });
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%');
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(10)
            .border({ width: 1, color: IosTheme.BORDER })
            .clip(true);
          } else if (block.kind === 'heading') {
            this.InlineText(
              block.text,
              block.level === 1 ? 19 : (block.level === 2 ? 17 : 15),
              block.level === 1 ? 26 : (block.level === 2 ? 24 : 22),
              IosTheme.FOREGROUND,
              true,
            );
          } else if (block.kind === 'blockquote') {
            Row({ space: 10 }) {
              Column()
                .width(3)
                .backgroundColor(IosTheme.BORDER)
                .borderRadius(2);
              Column() {
                this.InlineText(block.text, 14, 21, IosTheme.FOREGROUND_MUTED, false);
              }
              .layoutWeight(1);
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(IosTheme.SUBTLE_BG)
            .borderRadius(8);
          } else if (block.kind === 'list') {
            Column({ space: 4 }) {
              ForEach(
                block.items,
                (itemText: string) => {
                  this.InlineText(itemText, 15, 22, IosTheme.FOREGROUND, false);
                },
                (itemText: string, index: number): string => `${index}:${itemText}`,
              );
            }
            .width('100%')
            .padding({ left: 4 });
          } else {
            this.InlineText(block.text, 15, 22, IosTheme.FOREGROUND, false);
          }
        },
        (block: MarkdownBlock, index: number): string =>
          `${index}:${block.kind}:${block.language}:${block.text}:${block.items.join('\n')}:` +
          `${block.headers.join(',')}:${this.tableRowsKey(block)}`,
      );
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct UserMessageBubble {
  @Prop message: ThreadMessage | null = null;

  private messageText(): string {
    return this.message !== null ? this.message.text : '';
  }

  private isPending(): boolean {
    return this.message !== null && this.message.pending;
  }

  private timeLabel(): string {
    if (this.message === null || this.message.createdAt.length === 0) {
      return '';
    }
    return formatMessageTimestamp(this.message.createdAt);
  }

  /** Two overlapping sheets read as the copy action under the bubble. */
  @Builder
  private CopyGlyph(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(9)
        .height(11)
        .borderRadius(1.5)
        .border({ width: 1.1, color: color })
        .offset({ x: 2.2, y: -1.8 });
      Column()
        .width(9)
        .height(11)
        .borderRadius(1.5)
        .border({ width: 1.1, color: color })
        .offset({ x: -2.2, y: 1.8 });
    }
    .width(16)
    .height(16);
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        Blank();
        Column() {
          Text(this.messageText())
            .fontSize(15)
            .lineHeight(22)
            .fontColor(IosTheme.USER_BUBBLE_FG)
            .copyOption(CopyOptions.LocalDevice);
        }
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .constraintSize({ maxWidth: '80%' })
        .borderRadius(18)
        .backgroundColor(IosTheme.USER_BUBBLE_BG)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%');

      if (this.isPending() || this.timeLabel().length > 0) {
        Row({ space: 8 }) {
          Blank();
          if (this.isPending()) {
            Text('Sending…')
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          if (this.timeLabel().length > 0) {
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
            this.CopyGlyph(IosTheme.FOREGROUND_MUTED);
          }
        }
        .width('100%')
        .padding({ right: 2 });
      }
    }
    .width('100%')
    .padding({ top: 2, bottom: 4 });
  }
}

@Component
export struct ReasoningBlock {
  @Prop message: ThreadMessage | null = null;
  // Expansion is controlled by the parent so it survives the list's per-update reloads.
  @Prop expanded: boolean = false;
  /** How long the answer that follows took; empty when the stamps are missing. */
  @Prop durationText: string = '';
  onToggle: (id: string) => void = (_id: string): void => {};

  private reasoningText(): string {
    return this.message !== null ? this.message.text : '';
  }

  private messageId(): string {
    return this.message !== null ? this.message.id : '';
  }

  private isStreaming(): boolean {
    return this.message !== null && this.message.pending;
  }

  private statusLabel(): string {
    if (this.isStreaming()) {
      return 'Thinking…';
    }
    if (this.durationText.length > 0) {
      return `Worked for ${this.durationText}`;
    }
    return 'Worked';
  }

  /** A stroked chevron pointing right, like the iOS row. */
  @Builder
  private ChevronGlyph(color: string, size: number) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: 45 })
        .offset({ x: -size * 0.16, y: size * 0.12 });
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: -45 })
        .offset({ x: size * 0.16, y: size * 0.12 });
    }
    .width(size)
    .height(size)
    .rotate({ angle: -90 });
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(this.statusLabel())
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED);
        this.ChevronGlyph(IosTheme.FOREGROUND_MUTED, 12);
      }
      .width('100%')
      .padding({ left: 4, right: 4, top: 4, bottom: 4 })
      .onClick(() => {
        this.onToggle(this.messageId());
      });

      if (this.expanded) {
        Column() {
          Text(this.reasoningText())
            .fontSize(12)
            .lineHeight(18)
            .fontFamily('monospace')
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .copyOption(CopyOptions.LocalDevice);
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderWidth({ left: 2 })
        .borderColor(IosTheme.BORDER)
        .backgroundColor(IosTheme.SUBTLE_BG);
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 2, bottom: 4 })
    .alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct AssistantMessageView {
  @Prop message: ThreadMessage | null = null;

  private displayText(): string {
    if (this.message === null || this.message.text.length === 0) {
      return '…';
    }
    return this.message.text;
  }

  private streaming(): boolean {
    return this.message !== null && isMessageStreaming(this.message);
  }

  private timeLabel(): string {
    if (this.message === null) {
      return '';
    }
    const ts: string = resolveAssistantTimestamp(this.message);
    return ts.length > 0 ? formatMessageTimestamp(ts) : '';
  }

  /** Two overlapping sheets read as the copy action under the answer. */
  @Builder
  private CopyGlyph(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(9)
        .height(11)
        .borderRadius(1.5)
        .border({ width: 1.1, color: color })
        .offset({ x: 2.2, y: -1.8 });
      Column()
        .width(9)
        .height(11)
        .borderRadius(1.5)
        .border({ width: 1.1, color: color })
        .offset({ x: -2.2, y: 1.8 });
    }
    .width(16)
    .height(16);
  }

  /** A stem with two nodes reads as the branch action. */
  @Builder
  private BranchGlyph(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(1.1)
        .height(11)
        .backgroundColor(color)
        .offset({ x: -3, y: 0 });
      Column()
        .width(1.1)
        .height(6)
        .backgroundColor(color)
        .offset({ x: 3, y: -2 });
      Column()
        .width(6)
        .height(1.1)
        .backgroundColor(color)
        .offset({ x: 0, y: -4 });
      Column()
        .width(3.6)
        .height(3.6)
        .borderRadius(2)
        .border({ width: 1.1, color: color })
        .offset({ x: -3, y: -5 });
      Column()
        .width(3.6)
        .height(3.6)
        .borderRadius(2)
        .border({ width: 1.1, color: color })
        .offset({ x: 3, y: -5 });
    }
    .width(16)
    .height(16);
  }

  build() {
    Column({ space: 6 }) {
      MarkdownMessageContent({ text: this.displayText() });

      if (this.streaming() || this.timeLabel().length > 0) {
        Row({ space: 10 }) {
          if (this.streaming()) {
            Row({ space: 4 }) {
              Column()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(IosTheme.STATUS_SKY);
              Text('Generating')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.STATUS_SKY);
            }
            .alignItems(VerticalAlign.Center);
          }
          if (this.timeLabel().length > 0) {
            this.CopyGlyph(IosTheme.FOREGROUND_MUTED);
            this.BranchGlyph(IosTheme.FOREGROUND_MUTED);
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 2, bottom: 10 })
    .alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct SystemMessageView {
  @Prop message: ThreadMessage | null = null;

  private bodyText(): string {
    return this.message !== null ? this.message.text : '';
  }

  build() {
    Column() {
      Text(this.bodyText())
        .fontSize(12)
        .lineHeight(18)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .copyOption(CopyOptions.LocalDevice)
        .textAlign(TextAlign.Center);
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
    .alignItems(HorizontalAlign.Center);
  }
}

@Component
export struct FloatingWorkingBar {
  @Prop canStop: boolean = false;
  @Prop stopping: boolean = false;
  @Prop disconnected: boolean = false;
  @Prop showScrollToBottom: boolean = false;

  onStop: () => void = (): void => {};
  onScrollToBottom: () => void = (): void => {};

  build() {
    if (this.canStop || this.stopping || this.showScrollToBottom) {
      Row({ space: 8 }) {
        if (this.canStop || this.stopping) {
          Row({ space: 0 }) {
            Row({ space: 5 }) {
              LoadingProgress()
                .width(12)
                .height(12)
                .color(IosTheme.FOREGROUND_MUTED);
              Text(this.stopping ? 'Stopping…' : 'Working…')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND);
            }
            .padding({ left: 12, right: 8 });

            Column()
              .width('1px')
              .height(14)
              .backgroundColor(IosTheme.BORDER);

            Row() {
              Text(this.stopping ? 'Stopping' : 'Stop')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.DANGER_FG);
            }
            .height(34)
            .padding({ left: 10, right: 12 })
            .justifyContent(FlexAlign.Center)
            .enabled(!this.stopping && !this.disconnected)
            .opacity(this.stopping || this.disconnected ? 0.5 : 1)
            .onClick(() => {
              this.onStop();
            });
          }
          .height(34)
          .borderRadius(17)
          .backgroundColor('#F2FFFFFF')
          .border({ width: 1, color: IosTheme.BORDER })
          .shadow({ radius: 12, color: '#18000000', offsetX: 0, offsetY: 3 });
        }

        if (this.showScrollToBottom) {
          Row({ space: 4 }) {
            Text('↓')
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('Scroll to bottom')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND);
          }
          .height(34)
          .padding({ left: 10, right: 10 })
          .borderRadius(17)
          .backgroundColor('#F2FFFFFF')
          .border({ width: 1, color: IosTheme.BORDER })
          .shadow({ radius: 12, color: '#18000000', offsetX: 0, offsetY: 3 })
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onScrollToBottom();
          });
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .padding({ left: 16, right: 12, bottom: 10 });
    }
  }
}
