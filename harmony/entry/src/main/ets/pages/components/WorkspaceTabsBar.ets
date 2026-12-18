import { WORKSPACE_NAVIGATION_PREFS_KEY, WORKSPACE_NAVIGATION_DEFAULTS,
  visibleWorkspaceNavigationTabs } from './WorkspaceNavigationPrefs';
import { APP_DISPLAY_LANGUAGE_KEY, AppDisplayLanguage, appText } from '../../model/AppLanguage';
import { IosTheme } from './IosTheme';
import { APPEARANCE_EPOCH_KEY } from './AppearancePrefs';
import { ComposerTokens } from './ComposerSurface';

const LIGHT_SELECTED_COLOR: string = '#A32C91';
const LIGHT_SELECTED_BACKGROUND: string = '#F3E9F3';
const DARK_SELECTED_COLOR: string = '#F0A9E4';
const DARK_SELECTED_BACKGROUND: string = '#342231';

@Component
export struct WorkspaceTabsBar {
  @StorageProp(WORKSPACE_NAVIGATION_PREFS_KEY) navigationPrefs: string = WORKSPACE_NAVIGATION_DEFAULTS;
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) appLocale: AppDisplayLanguage = 'en';
  @StorageProp(APPEARANCE_EPOCH_KEY) appearanceEpoch: number = 0;
  @Prop @Watch('onSelectedPageChange') selectedPage: string = '';
  @State private lastSharedTab: string = 'pulls';

  private onSelectedPageChange(): void {
    if (this.selectedPage === 'issues') {
      this.lastSharedTab = 'issues';
    } else if (this.selectedPage === 'pull-requests') {
      this.lastSharedTab = 'pulls';
    }
  }
  @Prop dark: boolean = false;
  @Prop showCompose: boolean = false;
  @Prop canCompose: boolean = false;
  onSelect: (page: string) => void = (_page: string): void => {};
  onCompose: () => void = (): void => {};

  @Builder
  private Tab(page: string, label: string, glyph: Resource) {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      SymbolGlyph(glyph)
        .fontSize(20)
        .fontColor([this.selectedPage === page ? IosTheme.PRIMARY : IosTheme.FOREGROUND]);
    }
    .id(page === '' ? 't3-workspace-tab-chats' : 't3-workspace-tab-' + page)
    .height(44)
    .layoutWeight(1)
    .backgroundColor(this.selectedPage === page ? IosTheme.TAB_SELECTED_BG : Color.Transparent)
    .accessibilityText(appText(this.appLocale, label))
    .onClick(() => {
      this.onSelect(page);
    });
  }

  build() {
    Row({ space: 12 }) {
      Row({ space: 2 }) {
        ForEach(visibleWorkspaceNavigationTabs(this.navigationPrefs, this.selectedPage, this.lastSharedTab), (tab: string) => {
          if (tab === 'threads') {
            this.Tab('', 'Chats', this.selectedPage === ''
              ? $r('sys.symbol.message_fill') : $r('sys.symbol.message'));
          } else if (tab === 'pulls') {
            this.Tab('pull-requests', 'Pull requests', $r('sys.symbol.arrow_triangle_merge'));
          } else if (tab === 'issues') {
            this.Tab('issues', 'Issues', this.selectedPage === 'issues'
              ? $r('sys.symbol.exclamationmark_circle_fill') : $r('sys.symbol.exclamationmark_circle'));
          } else if (tab === 'usage') {
            this.Tab('usage', 'Usage', $r('sys.symbol.histogram'));
          } else if (tab === 'workflows') {
            this.Tab('workflows', 'Workflows', $r('sys.symbol.clock'));
          }
        }, (tab: string): string => tab);
        this.Tab('settings', 'Settings', $r('sys.symbol.gearshape'));
      }
      .constraintSize({ maxWidth: 364 })
      .layoutWeight(1)
      .padding(3)
      .borderRadius(28)
      .backgroundColor(ComposerTokens.SURFACE)
      .border({ width: 0.5, color: ComposerTokens.BORDER })
      .shadow({ radius: 10, color: '#12000000', offsetY: 2 });

      if (this.showCompose) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(22)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(50)
        .height(50)
        .backgroundColor(ComposerTokens.SURFACE)
        .border({ width: 0.5, color: ComposerTokens.BORDER })
        .shadow({ radius: 10, color: '#12000000', offsetY: 2 })
        .accessibilityText(appText(this.appLocale, 'New chat'))
        .enabled(this.canCompose)
        .opacity(this.canCompose ? 1 : 0.55)
        .onClick(() => {
          this.onCompose();
        });
      }
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 4, bottom: 8 })
    .justifyContent(FlexAlign.Center)
    // Transparent so the pill floats over the list like iOS.
    .backgroundColor(Color.Transparent);
  }
}
