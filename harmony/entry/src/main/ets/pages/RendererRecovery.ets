import { currentRendererWindowScope } from '../renderer/RendererWindowScope';
import { IosTheme } from './components/IosTheme';

/** No RN imports or connection owner, even when the RN page cannot load. */
@Entry
@Component
struct RendererRecovery {
  @StorageProp('t3SafeAreaTopVp') topInset: number = 38;
  @StorageProp('t3SafeAreaBottomVp') bottomInset: number = 28;
  @State retryMessage: string = '';

  private async returnToArkts(): Promise<void> {
    const scope = currentRendererWindowScope();
    if (scope === null) {
      this.retryMessage = '请关闭后重新打开应用。';
      return;
    }
    const response = await scope.restart('arkts', (): Promise<boolean> => Promise.resolve(true),
      (): boolean => AppStorage.get<boolean>('t3AppForeground') === true);
    if (response.status !== 'restart-requested') {
      this.retryMessage = '系统未接受重启，请关闭后重新打开应用。';
    }
  }

  build() {
    Column({ space: 16 }) {
      Text('RN 首页未能启动。').fontSize(18).fontColor(IosTheme.FOREGROUND);
      Text('如果你是从通知、链接或分享进入，请切回后重新打开。').fontSize(14).fontColor(IosTheme.FOREGROUND_MUTED);
      Button('重启到 ArkTS').id('t3-full-renderer-stage-recovery')
        .onClick((): void => { void this.returnToArkts(); });
      if (this.retryMessage.length > 0) { Text(this.retryMessage).fontSize(15).fontColor(IosTheme.FOREGROUND); }
    }.width('100%').height('100%').padding({ top: this.topInset, bottom: this.bottomInset })
      .justifyContent(FlexAlign.Center).backgroundColor(IosTheme.SCREEN_BG);
  }
}