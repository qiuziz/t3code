import { ModelSelectionPayload, ModelOptionItem } from './components/ComposerModelControl';
import { formatErrorMessage } from '../model/ViewModels';
import { IosTheme } from './components/IosTheme';
import { ComposerSurface } from './components/ComposerSurface';
import { ModelPickerSheet } from './components/ModelPickerSheet';

/**
 * The new-task draft. The prompt is only sent when the user submits, so the
 * project and the model can still be changed before the thread exists.
 */
@Component
export struct NewTaskDraft {
  @Prop projectTitle: string = '';
  @Prop projectSubtitle: string = '';
  @Prop environmentLabel: string = '';
  @Prop modelOptions: ModelOptionItem[] = [];
  @Prop selectedModel: ModelSelectionPayload | null = null;
  @Prop selectedModelLabel: string = '';
  @Prop selectedModelProvider: string = '';
  @Prop runtimeMode: string = 'full-access';
  @Prop submitting: boolean = false;

  @State draftText: string = '';
  @State modelSheetVisible: boolean = false;
  @State failureMessage: string = '';

  onSelectProject: () => void = (): void => {};
  onSelectModel: (selection: ModelSelectionPayload) => void =
    (_selection: ModelSelectionPayload): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onSubmit: (text: string) => Promise<void> = async (_text: string): Promise<void> => {};
  onDismiss: () => void = (): void => {};

  private canSubmit(): boolean {
    return !this.submitting && this.draftText.trim().length > 0;
  }

  private async handleSubmit(): Promise<void> {
    if (!this.canSubmit()) {
      return;
    }
    const text: string = this.draftText;
    this.failureMessage = '';
    try {
      await this.onSubmit(text);
    } catch (caught) {
      // The prompt stays in the composer so the user can retry without retyping.
      this.failureMessage = formatErrorMessage(caught as Object);
    }
  }

  @Builder
  private ModelSheet() {
    ModelPickerSheet({
      modelOptions: this.modelOptions,
      currentSelection: this.selectedModel,
      currentRuntimeMode: this.runtimeMode,
      onSelectModel: (selection: object): void => {
        this.modelSheetVisible = false;
        this.onSelectModel(selection as ModelSelectionPayload);
      },
      onUpdateRuntimeMode: (mode: string): void => {
        this.onUpdateRuntimeMode(mode);
      },
      onToggleFavorite: (_option: ModelOptionItem): void => {},
      onClose: (): void => {
        this.modelSheetVisible = false;
      },
    });
  }

  @Builder
  private FailureCard() {
    Column({ space: 6 }) {
      Text('Could not start task')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG)
        .width('100%');
      Text('Your prompt was kept in the project draft.')
        .fontSize(13)
        .fontColor(IosTheme.DANGER_FG)
        .width('100%');
      if (this.failureMessage.length > 0) {
        Text(this.failureMessage)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%')
          .copyOption(CopyOptions.LocalDevice);
      }
      Button('Edit task')
        .height(30)
        .fontSize(13)
        .backgroundColor(IosTheme.DANGER_BG)
        .fontColor(IosTheme.DANGER_FG)
        .onClick(() => {
          this.failureMessage = '';
        });
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .width('100%')
    .borderRadius(16)
    .backgroundColor(IosTheme.DANGER_BG);
  }

  @Builder
  private ModelControl() {
    Row({ space: 6 }) {
      Column({ space: 1 }) {
        Text(this.selectedModelLabel.length > 0 ? this.selectedModelLabel : 'Choose model')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.selectedModelLabel.length > 0 ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (this.selectedModelProvider.length > 0) {
          Text(this.selectedModelProvider)
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start);

      Text('▾')
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .borderRadius(18)
    .backgroundColor(IosTheme.COMPOSER_SURFACE_BG)
    .border({ width: 1, color: IosTheme.COMPOSER_BORDER })
    .onClick(() => {
      this.modelSheetVisible = true;
    });
  }

  @Builder
  private ProjectChip() {
    Row({ space: 4 }) {
      Text(this.projectTitle.length > 0 ? this.projectTitle : 'No project')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 });
      Text('▾')
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .padding({ left: 12, right: 10, top: 7, bottom: 7 })
    .borderRadius(15)
    .backgroundColor(IosTheme.COMPOSER_SURFACE_BG)
    .border({ width: 1, color: IosTheme.COMPOSER_BORDER })
    .onClick(() => {
      this.onSelectProject();
    });
  }

  @Builder
  private EnvironmentChip() {
    Row({ space: 4 }) {
      Text(this.environmentLabel)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 });
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .borderRadius(15)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .border({ width: 1, color: IosTheme.BORDER });
  }

  @Builder
  private ComposerContent() {
    Row({ space: 6 }) {
      TextArea({ placeholder: 'Ask anything', text: $$this.draftText })
        .layoutWeight(1)
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .backgroundColor(Color.Transparent)
        .padding({ left: 4, right: 4, top: 8, bottom: 8 })
        .constraintSize({ minHeight: 38, maxHeight: 120 })
        .enabled(!this.submitting)
        .onChange((value: string) => {
          this.draftText = value;
        });

      Row() {
        if (this.submitting) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(IosTheme.PRIMARY_FOREGROUND);
        } else {
          Text('↑')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.canSubmit() ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED);
        }
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .backgroundColor(this.canSubmit() ? IosTheme.PRIMARY : IosTheme.PRIMARY_DISABLED_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .enabled(this.canSubmit())
      .opacity(this.canSubmit() ? 1 : 0.65)
      .onClick(() => {
        this.handleSubmit();
      });
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .alignItems(VerticalAlign.Bottom);
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Text('‹')
          .fontSize(28)
          .fontWeight(FontWeight.Regular)
          .fontColor(IosTheme.FOREGROUND)
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.onDismiss();
          });
        Text('New thread')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Blank();
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 8, bottom: 8 });

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      Scroll() {
        Column({ space: 16 }) {
          Text(`What should we build in ${this.projectTitle.length > 0 ? this.projectTitle : 'this project'}?`)
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%')
            .onClick(() => {
              this.onSelectProject();
            });

          if (this.projectSubtitle.length > 0) {
            Text(this.projectSubtitle)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%');
          }

          Row({ space: 8 }) {
            this.ProjectChip();
            this.EnvironmentChip();
          }
          .width('100%');

          this.ModelControl();

          if (this.failureMessage.length > 0) {
            this.FailureCard();
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 20, bottom: 12 });
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto);

      ComposerSurface({ usesLargeControls: false }) {
        this.ComposerContent();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindSheet($$this.modelSheetVisible, this.ModelSheet(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.modelSheetVisible = false;
      },
    });
  }
}
