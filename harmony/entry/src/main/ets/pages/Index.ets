import { display } from '@kit.ArkUI';
import { T3ConnectionPhase, T3ServerConnection } from '../net/T3ServerConnection';

@Entry
@Component
struct Index {
  @State status: string = '输入 T3 Server URL 后点「开始」';
  @State serverUrl: string = 'https://t3.qiuz.site';
  @State phase: T3ConnectionPhase = 'idle';
  @State lastError: string = '';
  @State lastWsUrl: string = '';
  @State currentBreakpoint: string = 'sm';
  @State isFoldableDevice: boolean = false;
  @State foldStatusLabel: string = '标准屏幕';
  private connection: T3ServerConnection | null = null;
  private readonly onFoldStatusChange: (foldStatus: display.FoldStatus) => void =
    (foldStatus: display.FoldStatus): void => {
      this.foldStatusLabel = this.formatFoldStatus(foldStatus);
    };

  aboutToAppear(): void {
    this.syncFoldState();
  }

  aboutToDisappear(): void {
    this.connection?.disconnect();
    if (this.isFoldableDevice && canIUse('SystemCapability.Window.SessionManager')) {
      try {
        display.off('foldStatusChange', this.onFoldStatusChange);
      } catch (_err) {
        // Ignore listener teardown failures on unsupported devices.
      }
    }
  }

  private syncFoldState(): void {
    if (!canIUse('SystemCapability.Window.SessionManager')) {
      return;
    }
    try {
      const foldable = display.isFoldable();
      this.isFoldableDevice = foldable;
      if (foldable) {
        this.foldStatusLabel = this.formatFoldStatus(display.getFoldStatus());
        display.on('foldStatusChange', this.onFoldStatusChange);
      } else {
        this.foldStatusLabel = '标准屏幕';
      }
    } catch (_err) {
      this.isFoldableDevice = false;
      this.foldStatusLabel = '标准屏幕';
    }
  }

  private formatFoldStatus(foldStatus: display.FoldStatus): string {
    switch (foldStatus) {
      case display.FoldStatus.FOLD_STATUS_EXPANDED:
        return '折叠屏展开态';
      case display.FoldStatus.FOLD_STATUS_FOLDED:
        return '折叠屏折叠态';
      case display.FoldStatus.FOLD_STATUS_HALF_FOLDED:
        return '半折叠悬停态';
      default:
        return '折叠屏未知态';
    }
  }

  private isWideLayout(): boolean {
    return this.currentBreakpoint === 'md' ||
      this.currentBreakpoint === 'lg' ||
      this.currentBreakpoint === 'xl' ||
      this.currentBreakpoint === 'xxl';
  }

  private ensureConnection(): T3ServerConnection {
    if (this.connection === null) {
      this.connection = new T3ServerConnection((snapshot) => {
        this.phase = snapshot.phase;
        this.lastWsUrl = snapshot.wsUrl;
        this.lastError = snapshot.errorMessage;
        if (snapshot.phase === 'connecting') {
          this.status = `连接中…\n${snapshot.wsUrl}`;
        } else if (snapshot.phase === 'connected') {
          this.status = `已建立 WebSocket\n${snapshot.wsUrl}\n（完整 RPC 认证后续接入）`;
        } else if (snapshot.phase === 'failed') {
          this.status = `连接失败\n${snapshot.errorMessage}`;
        }
      });
    }
    return this.connection;
  }

  build() {
    Scroll() {
      Column() {
        GridRow({
          columns: 12,
          gutter: { x: 24, y: 16 },
          breakpoints: {
            value: ['320vp', '600vp', '840vp'],
            reference: BreakpointsReference.WindowSize
          }
        }) {
          GridCol({
            span: { xs: 12, sm: 12, md: 6, lg: 5 },
            offset: { xs: 0, sm: 0, md: 0, lg: 1 }
          }) {
            Column() {
              Column({ space: 16 }) {
                Text('T3 Code Harmony')
                  .fontSize(28)
                  .fontWeight(FontWeight.Bold)
                  .width('100%');
                Text('纯血 HarmonyOS 原生客户端（自用）')
                  .fontSize(14)
                  .fontColor('#666666')
                  .width('100%');
                Divider();
                TextInput({ placeholder: 'https://your-server:port', text: this.serverUrl })
                  .width('100%')
                  .onChange((value: string) => {
                    this.serverUrl = value;
                  });
                Text(this.status)
                  .fontSize(15)
                  .textAlign(TextAlign.Start)
                  .width('100%');
                if (this.lastWsUrl.length > 0) {
                  Text(`WS: ${this.lastWsUrl}`)
                    .fontSize(12)
                    .fontColor('#888888')
                    .width('100%');
                }
                Button('开始')
                  .width('100%')
                  .onClick(() => {
                    this.lastError = '';
                    this.ensureConnection().connect(this.serverUrl);
                  });
                if (!this.isWideLayout() && this.isFoldableDevice) {
                  Text(`${this.foldStatusLabel} · ${this.currentBreakpoint}`)
                    .fontSize(12)
                    .fontColor('#888888')
                    .width('100%');
                }
              }
              .padding(24)
              .width('100%')
              .constraintSize({ maxWidth: 480 })
              .borderRadius(this.isWideLayout() ? 16 : 0)
              .backgroundColor(this.isWideLayout() ? '#FAFAFB' : Color.Transparent);
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center);
          }

          if (this.isWideLayout()) {
            GridCol({
              span: { xs: 12, sm: 12, md: 6, lg: 5 }
            }) {
              Column({ space: 12 }) {
                Text('折叠屏 / 宽屏工作区')
                  .fontSize(18)
                  .fontWeight(FontWeight.Medium);
                Text('左侧为连接面板；在折叠展开、平板与 2in1 宽屏下自动切换为双栏布局并保留舒适留白，窄屏保持单栏居中。')
                  .fontSize(14)
                  .fontColor('#666666');
                Divider();
                Text(`布局断点: ${this.currentBreakpoint}`)
                  .fontSize(14);
                Text(`屏幕形态: ${this.foldStatusLabel}`)
                  .fontSize(14);
                Text(`连接状态: ${this.phase}`)
                  .fontSize(14);
              }
              .padding(24)
              .width('100%')
              .borderRadius(16)
              .backgroundColor('#F5F6F8')
              .alignItems(HorizontalAlign.Start);
            }
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 1040 })
        .alignItems(ItemAlign.Center)
        .onBreakpointChange((breakpoint: string): void => {
          this.currentBreakpoint = breakpoint;
        });
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({
        left: this.isWideLayout() ? 32 : 16,
        right: this.isWideLayout() ? 32 : 16,
        top: 24,
        bottom: 24
      });
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Auto);
  }
}
