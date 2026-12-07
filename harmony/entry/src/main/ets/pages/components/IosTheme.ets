/**
 * Light-mode palette and layout tokens aligned with apps/mobile/generated-uniwind-themes.css
 * and iOS ThreadList / ThreadFeed / ThreadComposer constants.
 */
export class IosTheme {
  static readonly SCREEN_BG: string = '#FCFCFC';
  static readonly CARD_BG: string = '#FFFFFF';
  static readonly SUBTLE_BG: string = '#FAFAFA';
  static readonly ROW_HOVER_BG: string = '#F4F4F5';
  static readonly HEADER_BG: string = '#F7FCFCFC';

  static readonly FOREGROUND: string = '#27272A';
  static readonly FOREGROUND_MUTED: string = '#6F6F79';
  static readonly FOREGROUND_TERTIARY: string = '#71717B';

  static readonly BORDER: string = '#E4E4E7';
  static readonly BORDER_SUBTLE: string = '#CCE4E4E7';
  static readonly SEPARATOR: string = '#8CE4E4E7';

  static readonly PRIMARY: string = '#1B4ED8';
  static readonly PRIMARY_FOREGROUND: string = '#FFFFFF';
  static readonly PRIMARY_DISABLED_BG: string = '#1F27272A';

  static readonly USER_BUBBLE_BG: string = '#EFEFF1';
  static readonly USER_BUBBLE_FG: string = '#27272A';
  /** iOS pink/purple theme user-bubble for Agent/Automation pills. */
  static readonly AGENT_PILL_BG: string = '#F7DEF2';
  static readonly AGENT_PILL_FG: string = '#492C61';
  static readonly AGENT_PILL_FG_MUTED: string = '#492C61C7';

  static readonly COMPOSER_PANEL_BG: string = '#E0FCFCFC';
  static readonly COMPOSER_SURFACE_BG: string = '#F0F4F4F5';
  static readonly COMPOSER_BORDER: string = '#CCE4E4E7';

  static readonly WARNING_BG: string = '#FCF4E8';
  static readonly WARNING_FG: string = '#BB4D00';
  static readonly DANGER_BG: string = '#FCEBEC';
  static readonly DANGER_FG: string = '#C10007';

  static readonly SKY: string = '#0284C7';
  static readonly INDIGO: string = '#4F46E5';
  static readonly FUCHSIA: string = '#C026D3';
  static readonly EMERALD: string = '#047857';
  static readonly AMBER: string = '#b45309';
  static readonly ROW_HOVER: string = '#F4F4F5';

  // Names call sites used before the palette contract; same values, kept for compatibility.
  static readonly STATUS_SKY: string = '#0284C7';
  static readonly STATUS_INDIGO: string = '#4F46E5';
  static readonly STATUS_FUCHSIA: string = '#C026D3';
  static readonly STATUS_EMERALD: string = '#047857';

  // iOS thread-list-v2-row-appearance.ts: px-5 (20) py-2.5 (10), ml-5 divider
  static readonly LIST_HORIZONTAL_PADDING: number = 20;
  static readonly ROW_VERTICAL_PADDING: number = 10;
  static readonly SLIM_ROW_MIN_HEIGHT: number = 44;
  static readonly CARD_ROW_MIN_HEIGHT: number = 72;
  static readonly SIDEBAR_ROW_MIN_HEIGHT: number = 64;
  static readonly PROJECT_ICON_SIZE: number = 22;
  static readonly PROJECT_ICON_GAP: number = 8;

  // Sidebar vs screen row styles (thread-list-v2-row-appearance.ts)
  static readonly SIDEBAR_CARD_RADIUS: number = 12;
  static readonly SIDEBAR_CARD_PADDING_H: number = 12;
  static readonly SIDEBAR_CARD_PADDING_V: number = 10;
  static readonly DRAWER_BG: string = '#fafafa';
  static readonly DRAWER_FG: string = '#27272A';
  static readonly DRAWER_FG_MUTED: string = '#71717b';
  static readonly DRAWER_BORDER: string = '#e4e4e7';
  static readonly THREAD_SELECTED: string = '#ffffff';
  static readonly THREAD_SELECTED_FG: string = '#27272A';
  static readonly THREAD_HOVER: string = '#fcfcfc';

  // ThreadComposer.tsx: COMPOSER_COLLAPSED_CHROME = 60
  static readonly COMPOSER_COLLAPSED_CHROME: number = 60;
}
