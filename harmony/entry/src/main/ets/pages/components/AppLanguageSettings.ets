import { common } from '@kit.AbilityKit';
import { APP_DISPLAY_LANGUAGE_KEY, APP_LANGUAGE_KEY, AppDisplayLanguage, AppLanguageChoice,
  appLanguageChoiceLabel, appText } from '../../model/AppLanguage';
import { AppLanguageStore } from '../../state/AppLanguageStore';
import { IosTheme } from './IosTheme';
import { SettingsTheme } from './SettingsComponents';

@Component
export struct AppLanguageSettings {
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) locale: AppDisplayLanguage = 'en';
  @StorageProp(APP_LANGUAGE_KEY) choice: AppLanguageChoice = 'system';
  @State saving: boolean = false;
  @State saveError: boolean = false;

  private async selectLanguage(choice: AppLanguageChoice): Promise<void> {
    if (this.saving || choice === this.choice) {
      return;
    }
    this.saving = true;
    this.saveError = false;
    try {
      await AppLanguageStore.save(getContext(this) as common.Context, choice);
    } catch (_) {
      this.saveError = true;
    } finally {
      this.saving = false;
    }
  }

  @Builder
  private Choice(choice: AppLanguageChoice) {
    Button(appLanguageChoiceLabel(choice, this.locale), { type: ButtonType.Capsule, stateEffect: true })
      .fontSize(13)
      .fontColor(this.choice === choice ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
      .backgroundColor(this.choice === choice ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
      .layoutWeight(1)
      .constraintSize({ minHeight: 40 })
      .accessibilitySelected(this.choice === choice)
      .enabled(!this.saving)
      .onClick((): void => {
        void this.selectLanguage(choice);
      });
  }

  build() {
    Column({ space: 8 }) {
      Text(appText(this.locale, 'Language'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND);
      Text(appText(this.locale, 'Language applies to the app interface.'))
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      Row({ space: 6 }) {
        this.Choice('system');
        this.Choice('zh-CN');
        this.Choice('en');
      }
      .width('100%');
      if (this.saveError) {
        Text(appText(this.locale, 'Could not save language. Try again.'))
          .fontSize(12)
          .fontColor(IosTheme.DANGER_FG);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
    .borderRadius(SettingsTheme.CARD_RADIUS);
  }
}
