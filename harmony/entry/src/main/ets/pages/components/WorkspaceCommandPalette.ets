import { KeyCode } from '@kit.InputKit';
import { APP_DISPLAY_LANGUAGE_KEY, AppDisplayLanguage } from '../../model/AppLanguage';
import { IosTheme } from './IosTheme';
import { WORKSPACE_NAVIGATION_PREFS_KEY, WORKSPACE_NAVIGATION_DEFAULTS } from './WorkspaceNavigationPrefs';
import { WorkspaceCommand, workspaceCommands } from './WorkspaceCommands';

@Component
export struct WorkspaceCommandPalette {
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) appLocale: AppDisplayLanguage = 'en';
  @StorageProp(WORKSPACE_NAVIGATION_PREFS_KEY) navigationPrefs: string = WORKSPACE_NAVIGATION_DEFAULTS;
  onDismiss: () => void = (): void => {};
  onSelect: (id: string) => void = (_id: string): void => {};

  private handleFocusedKey(event: KeyEvent): void {
    if (event.type === KeyType.Down && event.keyCode === KeyCode.KEYCODE_ESCAPE) {
      event.stopPropagation();
      this.onDismiss();
    }
  }

  build() {
    Column({ space: 5 }) {
      Row() {
        Text(this.appLocale === 'zh-CN' ? '命令面板' : 'Command palette')
          .fontColor(IosTheme.FOREGROUND)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1);
        Button(this.appLocale === 'zh-CN' ? '关闭' : 'Close')
          .height(44)
          .onClick((): void => { this.onDismiss(); })
          .onKeyEvent((event: KeyEvent): void => { this.handleFocusedKey(event); });
      }
      .width('100%');
      Scroll() {
        Column({ space: 4 }) {
          ForEach(workspaceCommands(this.navigationPrefs), (command: WorkspaceCommand) => {
            Button(this.appLocale === 'zh-CN' ? command.chinese : command.english)
              .width('100%')
              .height(44)
              .onClick((): void => { this.onSelect(command.id); })
              .onKeyEvent((event: KeyEvent): void => { this.handleFocusedKey(event); });
          }, (command: WorkspaceCommand): string => command.id);
        }
        .width('100%');
      }
      .width('100%')
      .constraintSize({ maxHeight: 195 });
    }
    .width('100%')
    .padding(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER_SUBTLE })
    .borderRadius(14);
  }
}
