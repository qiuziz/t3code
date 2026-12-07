/**
 * Palette and layout tokens aligned with apps/mobile/generated-uniwind-themes.css
 * and iOS ThreadList / ThreadFeed / ThreadComposer constants.
 *
 * Call `IosTheme.applyScheme(dark)` when Appearance changes; static fields are
 * mutated so existing `IosTheme.SCREEN_BG` call sites pick up the new values on
 * the next `build()`.
 */
export type IosColorScheme = 'light' | 'dark' | 'system';

export class IosTheme {
  static SCREEN_BG: string = '#FCFCFC';
  static CARD_BG: string = '#FFFFFF';
  static SUBTLE_BG: string = '#FAFAFA';
  static ROW_HOVER_BG: string = '#F4F4F5';
  static HEADER_BG: string = '#F7FCFCFC';

  static FOREGROUND: string = '#27272A';
  static FOREGROUND_MUTED: string = '#6F6F79';
  static FOREGROUND_TERTIARY: string = '#71717B';

  static BORDER: string = '#E4E4E7';
  static BORDER_SUBTLE: string = '#CCE4E4E7';
  static SEPARATOR: string = '#8CE4E4E7';

  static PRIMARY: string = '#1B4ED8';
  static PRIMARY_FOREGROUND: string = '#FFFFFF';
  static PRIMARY_DISABLED_BG: string = '#1F27272A';

  static USER_BUBBLE_BG: string = '#EFEFF1';
  static USER_BUBBLE_FG: string = '#27272A';
  /** iOS pink/purple theme user-bubble for Agent/Automation pills. */
  static AGENT_PILL_BG: string = '#F7DEF2';
  static AGENT_PILL_FG: string = '#492C61';
  static AGENT_PILL_FG_MUTED: string = '#492C61C7';

  static COMPOSER_PANEL_BG: string = '#E0FCFCFC';
  static COMPOSER_SURFACE_BG: string = '#F0F4F4F5';
  static COMPOSER_BORDER: string = '#CCE4E4E7';

  static WARNING_BG: string = '#FCF4E8';
  static WARNING_FG: string = '#BB4D00';
  static DANGER_BG: string = '#FCEBEC';
  static DANGER_FG: string = '#C10007';

  static SKY: string = '#0284C7';
  static INDIGO: string = '#4F46E5';
  static FUCHSIA: string = '#C026D3';
  static EMERALD: string = '#047857';
  static AMBER: string = '#b45309';
  static ROW_HOVER: string = '#F4F4F5';

  static STATUS_SKY: string = '#0284C7';
  static STATUS_INDIGO: string = '#4F46E5';
  static STATUS_FUCHSIA: string = '#C026D3';
  static STATUS_EMERALD: string = '#047857';

  static readonly LIST_HORIZONTAL_PADDING: number = 20;
  static readonly ROW_VERTICAL_PADDING: number = 10;
  static readonly SLIM_ROW_MIN_HEIGHT: number = 44;
  static readonly CARD_ROW_MIN_HEIGHT: number = 72;
  static readonly SIDEBAR_ROW_MIN_HEIGHT: number = 64;
  static readonly PROJECT_ICON_SIZE: number = 22;
  static readonly PROJECT_ICON_GAP: number = 8;

  static SIDEBAR_CARD_RADIUS: number = 12;
  static SIDEBAR_CARD_PADDING_H: number = 12;
  static SIDEBAR_CARD_PADDING_V: number = 10;
  static DRAWER_BG: string = '#fafafa';
  static DRAWER_FG: string = '#27272A';
  static DRAWER_FG_MUTED: string = '#71717b';
  static DRAWER_BORDER: string = '#e4e4e7';
  static THREAD_SELECTED: string = '#ffffff';
  static THREAD_SELECTED_FG: string = '#27272A';
  static THREAD_HOVER: string = '#fcfcfc';

  static readonly COMPOSER_COLLAPSED_CHROME: number = 60;

  static isDark: boolean = false;

  /** Apply light or dark tokens from generated-uniwind-themes.css variants. */
  static applyScheme(dark: boolean): void {
    IosTheme.isDark = dark;
    if (dark) {
      IosTheme.SCREEN_BG = '#0A0A0A';
      IosTheme.CARD_BG = '#111111';
      IosTheme.SUBTLE_BG = '#111111';
      IosTheme.ROW_HOVER_BG = '#141414';
      IosTheme.HEADER_BG = '#F70A0A0A';
      IosTheme.FOREGROUND = '#F5F5F5';
      IosTheme.FOREGROUND_MUTED = '#838383';
      IosTheme.FOREGROUND_TERTIARY = '#818181';
      IosTheme.BORDER = '#191919';
      IosTheme.BORDER_SUBTLE = '#B3191919';
      IosTheme.SEPARATOR = '#8C191919';
      IosTheme.PRIMARY = '#346BF1';
      IosTheme.PRIMARY_FOREGROUND = '#FFFFFF';
      IosTheme.PRIMARY_DISABLED_BG = '#1FF5F5F5';
      IosTheme.USER_BUBBLE_BG = '#161616';
      IosTheme.USER_BUBBLE_FG = '#F5F5F5';
      IosTheme.AGENT_PILL_BG = '#463753';
      IosTheme.AGENT_PILL_FG = '#F5E6F5';
      IosTheme.AGENT_PILL_FG_MUTED = '#C7F5E6F5';
      IosTheme.COMPOSER_PANEL_BG = '#EB0A0A0A';
      IosTheme.COMPOSER_SURFACE_BG = '#E61A1B1B';
      IosTheme.COMPOSER_BORDER = '#CC191919';
      IosTheme.WARNING_BG = '#312108';
      IosTheme.WARNING_FG = '#FFB900';
      IosTheme.DANGER_BG = '#301214';
      IosTheme.DANGER_FG = '#FF6467';
      IosTheme.SKY = '#51A2FF';
      IosTheme.INDIGO = '#818CF8';
      IosTheme.FUCHSIA = '#E879F9';
      IosTheme.EMERALD = '#34D399';
      IosTheme.AMBER = '#FBBF24';
      IosTheme.ROW_HOVER = '#141414';
      IosTheme.STATUS_SKY = '#51A2FF';
      IosTheme.STATUS_INDIGO = '#818CF8';
      IosTheme.STATUS_FUCHSIA = '#E879F9';
      IosTheme.STATUS_EMERALD = '#34D399';
      IosTheme.DRAWER_BG = '#000000';
      IosTheme.DRAWER_FG = '#F5F5F5';
      IosTheme.DRAWER_FG_MUTED = '#818181';
      IosTheme.DRAWER_BORDER = '#191919';
      IosTheme.THREAD_SELECTED = '#1A1B1B';
      IosTheme.THREAD_SELECTED_FG = '#F1F3F7';
      IosTheme.THREAD_HOVER = '#131313';
      return;
    }
    IosTheme.SCREEN_BG = '#FCFCFC';
    IosTheme.CARD_BG = '#FFFFFF';
    IosTheme.SUBTLE_BG = '#FAFAFA';
    IosTheme.ROW_HOVER_BG = '#F4F4F5';
    IosTheme.HEADER_BG = '#F7FCFCFC';
    IosTheme.FOREGROUND = '#27272A';
    IosTheme.FOREGROUND_MUTED = '#6F6F79';
    IosTheme.FOREGROUND_TERTIARY = '#71717B';
    IosTheme.BORDER = '#E4E4E7';
    IosTheme.BORDER_SUBTLE = '#CCE4E4E7';
    IosTheme.SEPARATOR = '#8CE4E4E7';
    IosTheme.PRIMARY = '#1B4ED8';
    IosTheme.PRIMARY_FOREGROUND = '#FFFFFF';
    IosTheme.PRIMARY_DISABLED_BG = '#1F27272A';
    IosTheme.USER_BUBBLE_BG = '#EFEFF1';
    IosTheme.USER_BUBBLE_FG = '#27272A';
    IosTheme.AGENT_PILL_BG = '#F7DEF2';
    IosTheme.AGENT_PILL_FG = '#492C61';
    IosTheme.AGENT_PILL_FG_MUTED = '#492C61C7';
    IosTheme.COMPOSER_PANEL_BG = '#E0FCFCFC';
    IosTheme.COMPOSER_SURFACE_BG = '#F0F4F4F5';
    IosTheme.COMPOSER_BORDER = '#CCE4E4E7';
    IosTheme.WARNING_BG = '#FCF4E8';
    IosTheme.WARNING_FG = '#BB4D00';
    IosTheme.DANGER_BG = '#FCEBEC';
    IosTheme.DANGER_FG = '#C10007';
    IosTheme.SKY = '#0284C7';
    IosTheme.INDIGO = '#4F46E5';
    IosTheme.FUCHSIA = '#C026D3';
    IosTheme.EMERALD = '#047857';
    IosTheme.AMBER = '#b45309';
    IosTheme.ROW_HOVER = '#F4F4F5';
    IosTheme.STATUS_SKY = '#0284C7';
    IosTheme.STATUS_INDIGO = '#4F46E5';
    IosTheme.STATUS_FUCHSIA = '#C026D3';
    IosTheme.STATUS_EMERALD = '#047857';
    IosTheme.DRAWER_BG = '#fafafa';
    IosTheme.DRAWER_FG = '#27272A';
    IosTheme.DRAWER_FG_MUTED = '#71717b';
    IosTheme.DRAWER_BORDER = '#e4e4e7';
    IosTheme.THREAD_SELECTED = '#ffffff';
    IosTheme.THREAD_SELECTED_FG = '#27272A';
    IosTheme.THREAD_HOVER = '#fcfcfc';
  }
}
