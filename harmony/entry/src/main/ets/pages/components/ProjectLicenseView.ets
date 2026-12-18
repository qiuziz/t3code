import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { IosTheme } from './IosTheme';

const PROJECT_LICENSE_RESOURCE: string = 't3_project_license.txt';

@Component
export struct ProjectLicenseView {
  @Prop chinese: boolean = false;
  @State private license: string = '';

  aboutToAppear(): void {
    try {
      const ability: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const bytes: Uint8Array = ability.resourceManager.getRawFileContentSync(PROJECT_LICENSE_RESOURCE);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: true });
      this.license = decoder.decodeWithStream(bytes, { stream: false });
    } catch (_error) {
      this.license = '';
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Text(this.chinese ? 'T3 Code 项目许可证' : 'T3 Code project license')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND);
        Text(this.license.length > 0 ? this.license :
          (this.chinese ? '无法读取随应用附带的许可证。' : 'The bundled license could not be read.'))
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%');
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(18);
    }
    .width('100%')
    .layoutWeight(1);
  }
}
