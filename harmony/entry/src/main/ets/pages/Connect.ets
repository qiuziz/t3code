import { ConnectionPhase } from '../model/ViewModels';
import { IosTheme } from './components/IosTheme';

@Component
export struct Connect {
  @Prop serverUrl: string = 'https://t3.qiuz.site';
  @Prop pairingUrl: string = '';
  @Prop phase: ConnectionPhase = 'idle';
  @Prop statusMessage: string = '';
  @Prop errorMessage: string = '';
  /** True while a paired session exists behind this screen; Cancel returns to it. */
  @Prop canCancel: boolean = false;
  @Prop wideLayout: boolean = false;

  onServerUrlChange: (value: string) => void = (_value: string): void => {};
  onPairingUrlChange: (value: string) => void = (_value: string): void => {};
  onConnect: () => void = (): void => {};
  onCancel: () => void = (): void => {};

  private isBusy(): boolean {
    return this.phase === 'pairing' || this.phase === 'connecting';
  }

  build() {
    Column() {
      Column({ space: 14 }) {
        Text('T3 Code Harmony')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%');

        Text('Native HarmonyOS client — pair once, then connect automatically')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');

        Divider();

        Column({ space: 6 }) {
          Text('Server URL')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%');
          TextInput({ placeholder: 'https://t3.qiuz.site', text: this.serverUrl })
            .width('100%')
            .enabled(!this.isBusy())
            .onChange((value: string) => {
              this.onServerUrlChange(value);
            });
        }
        .width('100%');

        Column({ space: 6 }) {
          Text('Pairing URL')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
          // Uncontrolled on purpose: re-applying `text` on every keystroke drops the
          // first characters of a pasted URL because the @Prop lags the input event.
          TextInput({ placeholder: 'https://t3.qiuz.site/pair#token=XXXX' })
            .width('100%')
            .enabled(!this.isBusy())
            .onChange((value: string) => {
              this.onPairingUrlChange(value);
            });
        }
        .width('100%');

        Button(this.isBusy() ? 'Connecting…' : 'Connect')
          .width('100%')
          .enabled(!this.isBusy())
          .onClick(() => {
            this.onConnect();
          });

        if (this.canCancel) {
          Button('Cancel')
            .width('100%')
            .type(ButtonType.Normal)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .enabled(!this.isBusy())
            .onClick(() => {
              this.onCancel();
            });
        }

        if (this.statusMessage.length > 0) {
          Text(this.statusMessage)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
        }

        if (this.errorMessage.length > 0) {
          Column({ space: 4 }) {
            Text('Connection error')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.DANGER_FG)
              .width('100%');
            Text(this.errorMessage)
              .fontSize(13)
              .fontColor(IosTheme.DANGER_FG)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%');
          }
          .padding(12)
          .width('100%')
          .borderRadius(10)
          .backgroundColor(IosTheme.DANGER_BG)
          .border({ width: 1, color: IosTheme.DANGER_FG });
        }

      }
      .padding(24)
      .width('100%')
      .constraintSize({ maxWidth: 480 })
      .borderRadius(this.wideLayout ? 16 : 0)
      .backgroundColor(this.wideLayout ? IosTheme.SUBTLE_BG : Color.Transparent);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center);
  }
}
