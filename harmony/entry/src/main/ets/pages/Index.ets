@Entry
@Component
struct Index {
  @State status: string = 'M0 骨架：等待接入 T3 Server';

  build() {
    Column({ space: 16 }) {
      Text('T3 Code Harmony')
        .fontSize(28)
        .fontWeight(FontWeight.Bold);
      Text('纯血 HarmonyOS 原生客户端（自用）')
        .fontSize(14)
        .fontColor('#666666');
      Divider();
      Text(this.status)
        .fontSize(16)
        .textAlign(TextAlign.Center);
      Button('开始')
        .onClick(() => {
          this.status = '下一步：连接环境并实现首个 RPC';
        });
    }
    .padding(24)
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center);
  }
}
