const widgetStorage = new LocalStorage();

@Entry(widgetStorage)
@Component
struct T3ActivityWidget {
  @LocalStorageProp('agents') agents: string = 'Agent activity unavailable';
  @LocalStorageProp('limits') limits: string = 'Usage limits unavailable';

  build() {
    Column({ space: 8 }) {
      Text('T3 Code').fontSize(18).fontWeight(FontWeight.Bold).fontColor('#FFFFFF')
      Text(this.agents).fontSize(13).maxLines(2).fontColor('#EEEEEE')
      Text(this.limits).fontSize(12).maxLines(2).fontColor('#EEEEEE')
    }
    .width('100%').height('100%').padding(14)
    .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Start)
    .backgroundColor('#25304A')
    .onClick((): void => {
      postCardAction(this, { action: 'router', abilityName: 'EntryAbility', params: {} });
    })
  }
}
