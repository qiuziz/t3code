import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';

/** One saved environment as the new-thread Environment picker lists it (iOS EnvironmentPickerRow). */
export interface DraftEnvironmentOption {
  environmentId: string;
  label: string;
  pinned: boolean;
  connected: boolean;
  statusText: string;
}

/**
 * iOS NewTaskEnvironmentPickerRouteScreen (NewTaskContextPickerScreens.tsx:209-262): Pinned section first,
 * then the rest; tapping a row selects it for the draft, the pin toggles its pinned state.
 */
@Component
export struct NewTaskEnvironmentPicker {
  @Prop options: DraftEnvironmentOption[] = [];
  @Prop selectedEnvironmentId: string = '';
  onSelectEnvironment: (environmentId: string) => void = (_environmentId: string): void => {};
  onTogglePinned: (environmentId: string, pinned: boolean) => void = (_environmentId: string, _pinned: boolean): void => {};
  onDismiss: () => void = (): void => {};

  private pinnedOptions(): DraftEnvironmentOption[] {
    return this.options.filter((option: DraftEnvironmentOption): boolean => option.pinned);
  }

  private otherOptions(): DraftEnvironmentOption[] {
    return this.options.filter((option: DraftEnvironmentOption): boolean => !option.pinned);
  }

  @Builder
  private SectionTitle(title: string) {
    Text(title)
      .fontSize(12)
      .fontWeight(FontWeight.Bold)
      .fontColor(IosTheme.FOREGROUND_MUTED)
      .padding({ left: 4, bottom: 6 });
  }

  @Builder
  private EnvironmentRow(option: DraftEnvironmentOption, isLast: boolean) {
    Row({ space: 12 }) {
      Row({ space: 12 }) {
        NativeIcon({ name: NativeIcons.HOST, glyphSize: 20, color: IosTheme.FOREGROUND_MUTED });
        Column({ space: 3 }) {
          Text(option.label)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Row({ space: 6 }) {
            Circle()
              .width(6)
              .height(6)
              .fill(option.connected ? IosTheme.EMERALD : IosTheme.FOREGROUND_TERTIARY);
            Text(option.statusText)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          .alignItems(VerticalAlign.Center);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);
        if (option.environmentId === this.selectedEnvironmentId) {
          NativeIcon({ name: NativeIcons.STATUS_DONE, glyphSize: 16, color: IosTheme.PRIMARY });
        }
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        this.onSelectEnvironment(option.environmentId);
      });
      NativeIcon({
        name: option.pinned ? NativeIcons.PIN : NativeIcons.PIN,
        glyphSize: 16,
        color: option.pinned ? IosTheme.PRIMARY : IosTheme.FOREGROUND_TERTIARY,
      })
        .onClick((): void => {
          this.onTogglePinned(option.environmentId, !option.pinned);
        });
    }
    .width('100%')
    .constraintSize({ minHeight: 64 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .borderWidth(isLast ? 0 : { bottom: 1 })
    .borderColor(IosTheme.BORDER);
  }

  @Builder
  private Section(rows: DraftEnvironmentOption[]) {
    Column() {
      ForEach(rows, (option: DraftEnvironmentOption, index: number) => {
        this.EnvironmentRow(option, index === rows.length - 1);
      }, (option: DraftEnvironmentOption): string => option.environmentId + ':' + (option.pinned ? 'p' : 'u'));
    }
    .width('100%')
    .backgroundColor(IosTheme.CARD_BG)
    .borderRadius(16)
    .clip(true);
  }

  build() {
    // iOS NewTaskEnvironmentPickerRouteScreen (NewTaskContextPickerScreens.tsx:222-261):
    // AppBar + back, list in rounded grouped card (PickerSurface). Wide: keep card readable
    // width (ScreenScrollView maxWidth 720) instead of stretching two rows across the fold.
    Column() {
      Row({ space: 8 }) {
        Row() {
          NativeIcon({ name: NativeIcons.BACK, glyphSize: 18, color: IosTheme.FOREGROUND });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          this.onDismiss();
        });

        Text('Environment')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(1);
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center);

      Scroll() {
        Row() {
          Column({ space: 20 }) {
            if (this.pinnedOptions().length > 0) {
              Column() {
                this.SectionTitle('PINNED');
                this.Section(this.pinnedOptions());
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start);
            }
            if (this.otherOptions().length > 0) {
              Column() {
                if (this.pinnedOptions().length > 0) {
                  this.SectionTitle("OTHER ENVIRONMENTS");
                }
                this.Section(this.otherOptions());
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start);
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: 560 })
          .padding(16);
        }
        .width('100%')
        .justifyContent(FlexAlign.Center);
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
