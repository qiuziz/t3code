import { pasteboard } from '@kit.BasicServicesKit';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

@Component
export struct ThreadSettingsSheet {
  @Prop threadId: string = '';
  @Prop threadTitle: string = 'Thread';
  @Prop projectLabel: string = '';
  @Prop hostLabel: string = '';
  @Prop threadBranch: string = '';
  @Prop currentRuntimeMode: string = 'approval-required';
  @Prop canShareGuest: boolean = false;
  @Prop canOperate: boolean = true;
  @Prop previewUrlCount: number = 0;

  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onOpenModelPicker: () => void = (): void => {};
  onOpenTunnelPreview: () => void = (): void => {};
  onOpenGuestShare: () => void = (): void => {};
  onArchiveThread: () => void = (): void => {};
  onClose: () => void = (): void => {};

  @State private copiedId: boolean = false;

  private copyThreadId(): void {
    if (this.threadId.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.threadId);
      const sysBoard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      sysBoard.setDataSync(data);
      this.copiedId = true;
    } catch (_err) {
      this.copiedId = false;
    }
  }

  @Builder
  private ModeOption(mode: string, label: string, subtitle: string) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(label)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND);
        Text(subtitle)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (this.currentRuntimeMode === mode) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor([IosTheme.PRIMARY]);
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 11 })
    .enabled(this.canOperate)
    .opacity(this.canOperate ? 1 : 0.5)
    .onClick(() => {
      if (this.canOperate && this.currentRuntimeMode !== mode) {
        this.onUpdateRuntimeMode(mode);
      }
    });
  }

  @Builder
  private InfoRow(label: string, value: string) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      Text(value.length > 0 ? value : '—')
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.End)
        .layoutWeight(1);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 });
  }

  @Builder
  private ActionRow(icon: string, title: string, trailing: string, danger: boolean, onTap: () => void) {
    Row({ space: 10 }) {
      NativeIcon({
        name: icon,
        glyphSize: 16,
        color: danger ? IosTheme.DANGER_FG : IosTheme.FOREGROUND,
      });
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(danger ? IosTheme.DANGER_FG : IosTheme.FOREGROUND)
        .layoutWeight(1);
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      NativeIcon({
        name: NativeIcons.CHEVRON_RIGHT,
        glyphSize: 12,
        color: IosTheme.FOREGROUND_TERTIARY,
      });
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    });
  }

  build() {
    Column({ space: 0 }) {
      Row() {
        Text('Thread settings')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Text('Done')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 8, right: 4, top: 4, bottom: 4 })
          .onClick(() => {
            this.onClose();
          });
      }
      .width('100%')
      .padding({ left: 18, right: 16, top: 14, bottom: 10 });

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 6 }) {
            Text('RUNTIME PERMISSIONS')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .padding({ left: 6 })
              .width('100%');
            Column() {
              this.ModeOption(
                'approval-required',
                'Approval required',
                'Ask before running commands or editing files.',
              );
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              this.ModeOption(
                'full-access',
                'Full access',
                'Allow the agent to run tools without per-step prompts.',
              );
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(14)
            .border({ width: '1px', color: IosTheme.BORDER })
            .clip(true);
          }
          .width('100%');

          Column({ space: 6 }) {
            Text('THREAD ACTIONS')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .padding({ left: 6 })
              .width('100%');
            Column() {
              this.ActionRow(
                NativeIcons.GLOBE,
                'Browser / Tunnel preview',
                this.previewUrlCount > 0 ? `${this.previewUrlCount} detected` : 'Open URL',
                false,
                (): void => {
                  this.onClose();
                  this.onOpenTunnelPreview();
                },
              );
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              this.ActionRow(
                NativeIcons.SETTINGS,
                'Model & reasoning settings',
                '',
                false,
                (): void => {
                  this.onClose();
                  this.onOpenModelPicker();
                },
              );
              if (this.canShareGuest) {
                Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
                this.ActionRow(
                  NativeIcons.LINK,
                  'Share read-only guest link',
                  '24h',
                  false,
                  (): void => {
                    this.onClose();
                    this.onOpenGuestShare();
                  },
                );
              }
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              this.ActionRow(
                NativeIcons.TRASH,
                'Archive thread',
                '',
                true,
                (): void => {
                  this.onClose();
                  this.onArchiveThread();
                },
              );
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(14)
            .border({ width: '1px', color: IosTheme.BORDER })
            .clip(true);
          }
          .width('100%');

          Column({ space: 6 }) {
            Text('DETAILS')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .padding({ left: 6 })
              .width('100%');
            Column() {
              this.InfoRow('Project', this.projectLabel);
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              this.InfoRow('Branch', this.threadBranch);
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              this.InfoRow('Environment', this.hostLabel);
              Divider().strokeWidth('1px').color(IosTheme.SEPARATOR).margin({ left: 14 });
              Row({ space: 10 }) {
                Text('Thread ID')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_MUTED);
                Text(this.copiedId ? 'Copied' : this.threadId)
                  .fontSize(12)
                  .fontColor(this.copiedId ? IosTheme.PRIMARY : IosTheme.FOREGROUND)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .textAlign(TextAlign.End)
                  .layoutWeight(1);
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .onClick(() => {
                this.copyThreadId();
              });
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(14)
            .border({ width: '1px', color: IosTheme.BORDER })
            .clip(true);
          }
          .width('100%');
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 28 });
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
