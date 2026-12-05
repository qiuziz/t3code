import { ConnectionPhase } from '../model/ViewModels';

@Component
export struct Connect {
  @Prop serverUrl: string = 'https://t3.qiuz.site';
  @Prop pairingUrl: string = '';
  @Prop phase: ConnectionPhase = 'idle';
  @Prop statusMessage: string = '';
  @Prop errorMessage: string = '';
  @Prop hasSavedCredential: boolean = false;
  @Prop foldLabel: string = '标准屏幕';
  @Prop currentBreakpoint: string = 'sm';
  @Prop wideLayout: boolean = false;

  onServerUrlChange: (value: string) => void = (_value: string): void => {};
  onPairingUrlChange: (value: string) => void = (_value: string): void => {};
  onConnect: () => void = (): void => {};
  onResumeSaved: () => void = (): void => {};

  private isBusy(): boolean {
    return this.phase === 'pairing' || this.phase === 'connecting';
  }

  build() {
    Column() {
      Column({ space: 14 }) {
        Text('T3 Code Harmony')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .width('100%');

        Text('HarmonyOS 原生客户端（配对后自动连接服务端）')
          .fontSize(13)
          .fontColor('#6B7280')
          .width('100%');

        Divider();

        Column({ space: 6 }) {
          Text('Server URL')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#374151')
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
            .fontColor('#374151')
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

        Button(this.isBusy() ? '连接中…' : '连接')
          .width('100%')
          .enabled(!this.isBusy())
          .onClick(() => {
            this.onConnect();
          });

        if (this.hasSavedCredential) {
          Button('使用已保存凭据重连')
            .width('100%')
            .type(ButtonType.Normal)
            .backgroundColor('#EEF2FF')
            .fontColor('#1D4ED8')
            .enabled(!this.isBusy())
            .onClick(() => {
              this.onResumeSaved();
            });
        }

        if (this.statusMessage.length > 0) {
          Text(this.statusMessage)
            .fontSize(13)
            .fontColor('#374151')
            .width('100%');
        }

        if (this.errorMessage.length > 0) {
          Column({ space: 4 }) {
            Text('连接错误')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor('#B91C1C')
              .width('100%');
            Text(this.errorMessage)
              .fontSize(13)
              .fontColor('#991B1B')
              .copyOption(CopyOptions.LocalDevice)
              .width('100%');
          }
          .padding(12)
          .width('100%')
          .borderRadius(10)
          .backgroundColor('#FEF2F2')
          .border({ width: 1, color: '#FECACA' });
        }

        if (!this.wideLayout) {
          Text(`${this.foldLabel} · ${this.currentBreakpoint}`)
            .fontSize(12)
            .fontColor('#9CA3AF')
            .width('100%');
        }
      }
      .padding(24)
      .width('100%')
      .constraintSize({ maxWidth: 480 })
      .borderRadius(this.wideLayout ? 16 : 0)
      .backgroundColor(this.wideLayout ? '#FAFAFB' : Color.Transparent);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center);
  }
}
