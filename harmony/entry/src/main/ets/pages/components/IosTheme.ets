/**
 * Full 12-variant palette & layout tokens aligned 1:1 with
 * apps/mobile/generated-uniwind-themes.css (T3 Code, T3 Chat, Grove, Ocean, Ember, Iris x Light/Dark).
 *
 * Call `IosTheme.applyTheme(themeId, dark)` when Appearance changes; static fields
 * are mutated so existing `IosTheme.*` call sites pick up the new values on the next `build()`.
 */
export type IosColorScheme = 'light' | 'dark' | 'system';
export type MobileThemeId = 't3-code' | 't3-chat' | 'grove' | 'ocean' | 'ember' | 'iris';

export interface MobileThemePalette {
  id: MobileThemeId;
  dark: boolean;
  screen: string;
  card: string;
  groupedCard: string;
  subtle: string;
  /** --color-secondary / --color-secondary-foreground (Button tone="secondary"). */
  secondary: string;
  secondaryFg: string;
  subtleStrong: string;
  rowHover: string;
  header: string;
  foreground: string;
  foregroundMuted: string;
  foregroundTertiary: string;
  border: string;
  borderSubtle: string;
  separator: string;
  primary: string;
  primaryForeground: string;
  primaryDisabledBg: string;
  userBubble: string;
  userBubbleFg: string;
  agentPillBg: string;
  agentPillFg: string;
  agentPillFgMuted: string;
  composerPanel: string;
  composerSurface: string;
  composerBorder: string;
  glassSurface: string;
  tabSelectedBg: string;
  warningBg: string;
  warningFg: string;
  dangerBg: string;
  dangerFg: string;
  drawerBg: string;
  drawerFg: string;
  drawerFgMuted: string;
  drawerBorder: string;
  threadSelected: string;
  threadSelectedFg: string;
  threadHover: string;
  chevronColor: string;
}

const PALETTES: Record<string, MobileThemePalette> = {
  't3-code:light': {
    id: 't3-code', dark: false,
    screen: '#FCFCFC', card: '#FFFFFF', groupedCard: '#F4F4F5',
    secondary: '#FAFAFA', secondaryFg: '#27272A',
    subtle: '#FAFAFA', subtleStrong: '#F4F4F5', rowHover: '#F4F4F5',
    header: '#F7FCFCFC', foreground: '#27272A', foregroundMuted: '#6F6F79', foregroundTertiary: '#71717B',
    border: '#E4E4E7', borderSubtle: '#CCE4E4E7', separator: '#8CE4E4E7',
    primary: '#1B4ED8', primaryForeground: '#FFFFFF', primaryDisabledBg: '#1F27272A',
    userBubble: '#EFEFF1', userBubbleFg: '#27272A',
    agentPillBg: '#F7DEF2', agentPillFg: '#492C61', agentPillFgMuted: '#C7492C61',
    composerPanel: '#E0FCFCFC', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(255, 255, 255, 0.86)', tabSelectedBg: '#EAEFFC',
    warningBg: '#FCF4E8', warningFg: '#BB4D00', dangerBg: '#FCEBEC', dangerFg: '#C10007',
    drawerBg: '#FAFAFA', drawerFg: '#27272A', drawerFgMuted: '#71717B', drawerBorder: '#E4E4E7',
    threadSelected: '#FFFFFF', threadSelectedFg: '#27272A', threadHover: '#FCFCFC',
    chevronColor: '#8C71717B',
  },
  't3-code:dark': {
    id: 't3-code', dark: true,
    screen: '#0A0A0A', card: '#111111', groupedCard: '#1A1B1B',
    secondary: '#111111', secondaryFg: '#F5F5F5',
    subtle: '#111111', subtleStrong: '#1A1B1B', rowHover: '#141414',
    header: '#F70A0A0A', foreground: '#F5F5F5', foregroundMuted: '#838383', foregroundTertiary: '#818181',
    border: '#191919', borderSubtle: '#B3191919', separator: '#8C191919',
    primary: '#346BF1', primaryForeground: '#FFFFFF', primaryDisabledBg: '#1FF5F5F5',
    userBubble: '#161616', userBubbleFg: '#F5F5F5',
    agentPillBg: '#463753', agentPillFg: '#F5E6F5', agentPillFgMuted: '#C7F5E6F5',
    composerPanel: '#EB0A0A0A', composerSurface: '#1C1C1F', composerBorder: 'rgba(255, 255, 255, 0.11)',
    glassSurface: 'rgba(28, 28, 31, 0.88)', tabSelectedBg: '#1C2438',
    warningBg: '#312108', warningFg: '#FFB900', dangerBg: '#301214', dangerFg: '#FF6467',
    drawerBg: '#000000', drawerFg: '#F1F3F7', drawerFgMuted: '#A3A3A3', drawerBorder: '#141414',
    threadSelected: '#1A1B1B', threadSelectedFg: '#F1F3F7', threadHover: '#131313',
    chevronColor: '#8C818181',
  },
  't3-chat:light': {
    id: 't3-chat', dark: false,
    screen: '#FDF7FD', card: '#FAF3FB', groupedCard: '#F3E6F5',
    secondary: '#F1C4E6', secondaryFg: '#77347C',
    subtle: '#F6E2F5', subtleStrong: '#F1C4E6', rowHover: '#F3E6F5',
    header: '#F7FDF7FD', foreground: '#501854', foregroundMuted: '#8D1255', foregroundTertiary: '#AC1668',
    border: '#EEE1ED', borderSubtle: '#B3EEE1ED', separator: '#8CEEE1ED',
    primary: '#DB2777', primaryForeground: '#FFFFFF', primaryDisabledBg: '#1F501854',
    userBubble: '#F7DEF2', userBubbleFg: '#492C61',
    agentPillBg: '#F7DEF2', agentPillFg: '#492C61', agentPillFgMuted: '#C7492C61',
    composerPanel: '#E0FDF7FD', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(250, 243, 251, 0.88)', tabSelectedBg: '#F7DEF2',
    warningBg: '#FCF0EA', warningFg: '#B05109', dangerBg: '#FDE4F1', dangerFg: '#9D174D',
    drawerBg: '#F2E1F4', drawerFg: '#454554', drawerFgMuted: '#AC1668', drawerBorder: '#ECEAE9',
    threadSelected: '#FAF3FB', threadSelectedFg: '#454554', threadHover: '#F6EAF8',
    chevronColor: '#8CAC1668',
  },
  't3-chat:dark': {
    id: 't3-chat', dark: true,
    screen: '#1F1A24', card: '#29232D', groupedCard: '#29232D',
    secondary: '#362D3D', secondaryFg: '#D4C7E1',
    subtle: '#362D3D', subtleStrong: '#423A45', rowHover: '#2C2631',
    header: '#F71F1A24', foreground: '#F9F8FB', foregroundMuted: '#E7D0DD', foregroundTertiary: '#C9B3C1',
    border: '#3A3140', borderSubtle: '#B33A3140', separator: '#8C3A3140',
    primary: '#F099D8', primaryForeground: '#241523', primaryDisabledBg: '#1FF9F8FB',
    userBubble: '#2B2431', userBubbleFg: '#F2EBFA',
    agentPillBg: '#463753', agentPillFg: '#F5E6F5', agentPillFgMuted: '#C7F5E6F5',
    composerPanel: '#EB1F1A24', composerSurface: 'rgba(41, 35, 45, 0.94)', composerBorder: 'rgba(231, 208, 221, 0.14)',
    glassSurface: 'rgba(41, 35, 45, 0.90)', tabSelectedBg: '#3D273B',
    warningBg: '#412F20', warningFg: '#FBBF24', dangerBg: '#331A2B', dangerFg: '#FBD0E8',
    drawerBg: '#171018', drawerFg: '#F4F4F5', drawerFgMuted: '#E7D0DD', drawerBorder: '#322028',
    threadSelected: '#2C2631', threadSelectedFg: '#F4F4F5', threadHover: '#27212C',
    chevronColor: '#8CE7D0DD',
  },
  'grove:light': {
    id: 'grove', dark: false,
    screen: '#F3F7F4', card: '#F8FBF9', groupedCard: '#E6F0EA',
    secondary: '#E2EDE7', secondaryFg: '#241523',
    subtle: '#E6F0EA', subtleStrong: '#E2EDE7', rowHover: '#E6F0EA',
    header: '#F7F3F7F4', foreground: '#241523', foregroundMuted: '#6D686E', foregroundTertiary: '#746C73',
    border: '#CBD5D1', borderSubtle: '#B3CBD5D1', separator: '#8CCBD5D1',
    primary: '#8F6410', primaryForeground: '#FFFAFF', primaryDisabledBg: '#1F241523',
    userBubble: '#CCE1D7', userBubbleFg: '#241523',
    agentPillBg: '#E2EDE7', agentPillFg: '#241523', agentPillFgMuted: '#C7241523',
    composerPanel: '#E0F3F7F4', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(230, 240, 234, 0.90)', tabSelectedBg: '#DDEBE2',
    warningBg: '#F4F0E1', warningFg: '#B64A00', dangerBg: '#F4E7E5', dangerFg: '#C10007',
    drawerBg: '#E2EDE7', drawerFg: '#241523', drawerFgMuted: '#645F64', drawerBorder: '#CBD3D0',
    threadSelected: '#FFFFFF', threadSelectedFg: '#241523', threadHover: '#EBF3EE',
    chevronColor: '#8C746C73',
  },
  'grove:dark': {
    id: 'grove', dark: true,
    screen: '#1B2821', card: '#21332A', groupedCard: '#253E31',
    secondary: '#2A4B39', secondaryFg: '#FFFAFF',
    subtle: '#253E31', subtleStrong: '#2A4B39', rowHover: '#243A2E',
    header: '#F71B2821', foreground: '#FFFAFF', foregroundMuted: '#ACB2B0', foregroundTertiary: '#919595',
    border: '#415F4F', borderSubtle: '#B3415F4F', separator: '#8C415F4F',
    primary: '#E3B34E', primaryForeground: '#241523', primaryDisabledBg: '#1FFFFAFF',
    userBubble: '#37664D', userBubbleFg: '#FFFAFF',
    agentPillBg: '#2A4B39', agentPillFg: '#FFFAFF', agentPillFgMuted: '#C7FFFAFF',
    composerPanel: '#EB1B2821', composerSurface: 'rgba(37, 62, 49, 0.92)', composerBorder: 'rgba(65, 95, 79, 0.8)',
    glassSurface: 'rgba(37, 62, 49, 0.90)', tabSelectedBg: '#314C3D',
    warningBg: '#3F3A1C', warningFg: '#FFB900', dangerBg: '#3F2C28', dangerFg: '#FF6668',
    drawerBg: '#21362B', drawerFg: '#FFFAFF', drawerFgMuted: '#AAB0AF', drawerBorder: '#415F4F',
    threadSelected: '#2A4B39', threadSelectedFg: '#FFFAFF', threadHover: '#23392D',
    chevronColor: '#8C919595',
  },
  'ocean:light': {
    id: 'ocean', dark: false,
    screen: '#F5F7F8', card: '#FAFCFD', groupedCard: '#E8EFF4',
    secondary: '#E4ECF2', secondaryFg: '#241523',
    subtle: '#E8EFF4', subtleStrong: '#E4ECF2', rowHover: '#E8EFF4',
    header: '#F7F5F7F8', foreground: '#241523', foregroundMuted: '#6F6873', foregroundTertiary: '#746C75',
    border: '#CDD4DC', borderSubtle: '#B3CDD4DC', separator: '#8CCDD4DC',
    primary: '#0A6F75', primaryForeground: '#FFFAFF', primaryDisabledBg: '#1F241523',
    userBubble: '#D0DFEB', userBubbleFg: '#241523',
    agentPillBg: '#E4ECF2', agentPillFg: '#241523', agentPillFgMuted: '#C7241523',
    composerPanel: '#E0F5F7F8', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(232, 239, 244, 0.90)', tabSelectedBg: '#DCE9F0',
    warningBg: '#F6EFE4', warningFg: '#B74B00', dangerBg: '#F5E6E9', dangerFg: '#C10007',
    drawerBg: '#E4ECF2', drawerFg: '#241523', drawerFgMuted: '#655E69', drawerBorder: '#CDD2D9',
    threadSelected: '#FFFFFF', threadSelectedFg: '#241523', threadHover: '#EDF3F7',
    chevronColor: '#8C746C75',
  },
  'ocean:dark': {
    id: 'ocean', dark: true,
    screen: '#17212B', card: '#1D2A37', groupedCard: '#233544',
    secondary: '#293F52', secondaryFg: '#FFFAFF',
    subtle: '#233544', subtleStrong: '#293F52', rowHover: '#213140',
    header: '#F717212B', foreground: '#FFFAFF', foregroundMuted: '#A2A7B0', foregroundTertiary: '#8D8F97',
    border: '#405567', borderSubtle: '#B3405567', separator: '#8C405567',
    primary: '#5BD0D6', primaryForeground: '#241523', primaryDisabledBg: '#1FFFFAFF',
    userBubble: '#375871', userBubbleFg: '#FFFAFF',
    agentPillBg: '#293F52', agentPillFg: '#FFFAFF', agentPillFgMuted: '#C7FFFAFF',
    composerPanel: '#EB17212B', composerSurface: 'rgba(35, 53, 68, 0.92)', composerBorder: 'rgba(64, 85, 103, 0.8)',
    glassSurface: 'rgba(35, 53, 68, 0.90)', tabSelectedBg: '#2B4457',
    warningBg: '#3C3424', warningFg: '#FFB900', dangerBg: '#3C2630', dangerFg: '#FF6467',
    drawerBg: '#1E2D3B', drawerFg: '#FFFAFF', drawerFgMuted: '#A2A5AE', drawerBorder: '#405567',
    threadSelected: '#293F52', threadSelectedFg: '#FFFAFF', threadHover: '#1F2E3C',
    chevronColor: '#8C8D8F97',
  },
  'ember:light': {
    id: 'ember', dark: false,
    screen: '#F9F7F5', card: '#FCFBF9', groupedCard: '#F4EDE9',
    secondary: '#F3EAE5', secondaryFg: '#241523',
    subtle: '#F4EDE9', subtleStrong: '#F3EAE5', rowHover: '#F4EDE9',
    header: '#F7F9F7F5', foreground: '#241523', foregroundMuted: '#73686E', foregroundTertiary: '#766C74',
    border: '#DDD2CE', borderSubtle: '#B3DDD2CE', separator: '#8CDDD2CE',
    primary: '#B23535', primaryForeground: '#FFFAFF', primaryDisabledBg: '#1F241523',
    userBubble: '#EBDAD1', userBubbleFg: '#241523',
    agentPillBg: '#F3EAE5', agentPillFg: '#241523', agentPillFgMuted: '#C7241523',
    composerPanel: '#E0F9F7F5', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(244, 237, 233, 0.90)', tabSelectedBg: '#F2E0DC',
    warningBg: '#F9EFE2', warningFg: '#B84B00', dangerBg: '#F9E7E6', dangerFg: '#C10007',
    drawerBg: '#F3EAE5', drawerFg: '#241523', drawerFgMuted: '#6A5D64', drawerBorder: '#DAD0CE',
    threadSelected: '#FFFFFF', threadSelectedFg: '#241523', threadHover: '#F5EFEA',
    chevronColor: '#8C766C74',
  },
  'ember:dark': {
    id: 'ember', dark: true,
    screen: '#291E1A', card: '#34251F', groupedCard: '#432E23',
    secondary: '#513728', secondaryFg: '#FFFAFF',
    subtle: '#432E23', subtleStrong: '#513728', rowHover: '#3C2A21',
    header: '#F7291E1A', foreground: '#FFFAFF', foregroundMuted: '#AFA5A2', foregroundTertiary: '#968E8F',
    border: '#664C3F', borderSubtle: '#B3664C3F', separator: '#8C664C3F',
    primary: '#F78A7A', primaryForeground: '#241523', primaryDisabledBg: '#1FFFFAFF',
    userBubble: '#704B34', userBubbleFg: '#FFFAFF',
    agentPillBg: '#513728', agentPillFg: '#FFFAFF', agentPillFgMuted: '#C7FFFAFF',
    composerPanel: '#EB291E1A', composerSurface: 'rgba(67, 46, 35, 0.92)', composerBorder: 'rgba(102, 76, 63, 0.8)',
    glassSurface: 'rgba(67, 46, 35, 0.90)', tabSelectedBg: '#583A2C',
    warningBg: '#4B3215', warningFg: '#FFB900', dangerBg: '#4A2321', dangerFg: '#FF6467',
    drawerBg: '#39281F', drawerFg: '#FFFAFF', drawerFgMuted: '#ACA2A1', drawerBorder: '#664C3F',
    threadSelected: '#513728', threadSelectedFg: '#FFFAFF', threadHover: '#38271F',
    chevronColor: '#8C968E8F',
  },
  'iris:light': {
    id: 'iris', dark: false,
    screen: '#F8F7F9', card: '#FCFBFD', groupedCard: '#F0EDF6',
    secondary: '#EDEAF4', secondaryFg: '#241523',
    subtle: '#F0EDF6', subtleStrong: '#EDEAF4', rowHover: '#F0EDF6',
    header: '#F7F8F7F9', foreground: '#241523', foregroundMuted: '#716773', foregroundTertiary: '#766C76',
    border: '#D6D1DE', borderSubtle: '#B3D6D1DE', separator: '#8CD6D1DE',
    primary: '#A82C87', primaryForeground: '#FFFAFF', primaryDisabledBg: '#1F241523',
    userBubble: '#E0D9EE', userBubbleFg: '#241523',
    agentPillBg: '#EDEAF4', agentPillFg: '#241523', agentPillFgMuted: '#C7241523',
    composerPanel: '#E0F8F7F9', composerSurface: 'rgba(255, 255, 255, 0.96)', composerBorder: 'rgba(0, 0, 0, 0.06)',
    glassSurface: 'rgba(240, 237, 246, 0.90)', tabSelectedBg: '#EBDFF1',
    warningBg: '#F8EFE5', warningFg: '#B84B00', dangerBg: '#F8E6EA', dangerFg: '#C10007',
    drawerBg: '#EDEAF4', drawerFg: '#241523', drawerFgMuted: '#685D6A', drawerBorder: '#D5D0DB',
    threadSelected: '#FFFFFF', threadSelectedFg: '#241523', threadHover: '#F3F0F8',
    chevronColor: '#8C766C76',
  },
  'iris:dark': {
    id: 'iris', dark: true,
    screen: '#1D1929', card: '#241F35', groupedCard: '#2D2643',
    secondary: '#362D51', secondaryFg: '#FFFAFF',
    subtle: '#2D2643', subtleStrong: '#362D51', rowHover: '#29233D',
    header: '#F71D1929', foreground: '#FFFAFF', foregroundMuted: '#A19CAB', foregroundTertiary: '#8E8A95',
    border: '#4D4366', borderSubtle: '#B34D4366', separator: '#8C4D4366',
    primary: '#F099D8', primaryForeground: '#241523', primaryDisabledBg: '#1FFFFAFF',
    userBubble: '#4B3D72', userBubbleFg: '#FFFAFF',
    agentPillBg: '#362D51', agentPillFg: '#FFFAFF', agentPillFgMuted: '#C7FFFAFF',
    composerPanel: '#EB1D1929', composerSurface: 'rgba(45, 38, 67, 0.92)', composerBorder: 'rgba(77, 67, 102, 0.8)',
    glassSurface: 'rgba(45, 38, 67, 0.90)', tabSelectedBg: '#41355E',
    warningBg: '#412E23', warningFg: '#FFB900', dangerBg: '#40202E', dangerFg: '#FF6467',
    drawerBg: '#272139', drawerFg: '#FFFAFF', drawerFgMuted: '#9B97A4', drawerBorder: '#4D4366',
    threadSelected: '#362D51', threadSelectedFg: '#FFFAFF', threadHover: '#262038',
    chevronColor: '#8C8E8A95',
  },
};

export function resolveMobileThemePalette(themeId: MobileThemeId, dark: boolean): MobileThemePalette {
  const key: string = `${themeId}:${dark ? 'dark' : 'light'}`;
  return PALETTES[key] ?? PALETTES[dark ? 't3-code:dark' : 't3-code:light'];
}

export class IosTheme {
  static SCREEN_BG: string = '#FCFCFC';
  static CARD_BG: string = '#FFFFFF';
  static SUBTLE_BG: string = '#FAFAFA';
  static SUBTLE_STRONG_BG: string = '#F4F4F5';
  static SECONDARY_BG: string = '#FAFAFA';
  static SECONDARY_FG: string = '#27272A';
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
  static AGENT_PILL_BG: string = '#F7DEF2';
  static AGENT_PILL_FG: string = '#492C61';
  static AGENT_PILL_FG_MUTED: string = '#C7492C61';

  static COMPOSER_PANEL_BG: string = '#E0FCFCFC';
  static COMPOSER_SURFACE_BG: string = 'rgba(244, 244, 245, 0.94)';
  static COMPOSER_BORDER: string = 'rgba(228, 228, 231, 0.8)';
  static TAB_SELECTED_BG: string = '#EAEFFC';

  static WARNING_BG: string = '#FCF4E8';
  static WARNING_FG: string = '#BB4D00';
  static DANGER_BG: string = '#FCEBEC';
  static DANGER_FG: string = '#C10007';

  static SKY: string = '#0284C7';
  static INDIGO: string = '#4F46E5';
  static FUCHSIA: string = '#C026D3';
  static EMERALD: string = '#047857';
  static AMBER: string = '#B45309';
  static ROW_HOVER: string = '#F4F4F5';

  static STATUS_SKY: string = '#0284C7';
  static STATUS_INDIGO: string = '#4F46E5';
  static STATUS_FUCHSIA: string = '#C026D3';
  static STATUS_EMERALD: string = '#047857';

  static readonly LIST_HORIZONTAL_PADDING: number = 20;
  static readonly ROW_VERTICAL_PADDING: number = 10; // iOS py-2.5 (thread-list-v2-row-appearance.ts:7)
  static readonly SLIM_ROW_MIN_HEIGHT: number = 42;
  static readonly CARD_ROW_MIN_HEIGHT: number = 50;
  static readonly SIDEBAR_ROW_MIN_HEIGHT: number = 48;
  static readonly PROJECT_ICON_SIZE: number = 20; // iOS titleTypography.body 16 * 1.25 (thread-list-v2-items.tsx:806)
  static readonly PROJECT_ICON_GAP: number = 8;

  static SIDEBAR_CARD_RADIUS: number = 12;
  static SIDEBAR_CARD_PADDING_H: number = 12;
  static SIDEBAR_CARD_PADDING_V: number = 10;
  static DRAWER_BG: string = '#FAFAFA';
  static DRAWER_FG: string = '#27272A';
  static DRAWER_FG_MUTED: string = '#71717B';
  static DRAWER_BORDER: string = '#E4E4E7';
  static THREAD_SELECTED: string = '#FFFFFF';
  static THREAD_SELECTED_FG: string = '#27272A';
  static THREAD_HOVER: string = '#FCFCFC';

  static readonly COMPOSER_COLLAPSED_CHROME: number = 60;

  static isDark: boolean = false;
  static activeThemeId: MobileThemeId = 't3-code';

  static applyScheme(dark: boolean): void {
    IosTheme.applyTheme('t3-code', dark);
  }

  static applyTheme(themeId: MobileThemeId, dark: boolean): MobileThemePalette {
    const p: MobileThemePalette = resolveMobileThemePalette(themeId, dark);
    IosTheme.isDark = dark;
    IosTheme.activeThemeId = p.id;
    IosTheme.SCREEN_BG = p.screen;
    IosTheme.CARD_BG = p.card;
    IosTheme.SUBTLE_BG = p.subtle;
    IosTheme.SUBTLE_STRONG_BG = p.subtleStrong;
    IosTheme.SECONDARY_BG = p.secondary;
    IosTheme.SECONDARY_FG = p.secondaryFg;
    IosTheme.ROW_HOVER_BG = p.rowHover;
    IosTheme.ROW_HOVER = p.rowHover;
    IosTheme.HEADER_BG = p.header;
    IosTheme.FOREGROUND = p.foreground;
    IosTheme.FOREGROUND_MUTED = p.foregroundMuted;
    IosTheme.FOREGROUND_TERTIARY = p.foregroundTertiary;
    IosTheme.BORDER = p.border;
    IosTheme.BORDER_SUBTLE = p.borderSubtle;
    IosTheme.SEPARATOR = p.separator;
    IosTheme.PRIMARY = p.primary;
    IosTheme.PRIMARY_FOREGROUND = p.primaryForeground;
    IosTheme.PRIMARY_DISABLED_BG = p.primaryDisabledBg;
    IosTheme.USER_BUBBLE_BG = p.userBubble;
    IosTheme.USER_BUBBLE_FG = p.userBubbleFg;
    IosTheme.AGENT_PILL_BG = p.agentPillBg;
    IosTheme.AGENT_PILL_FG = p.agentPillFg;
    IosTheme.AGENT_PILL_FG_MUTED = p.agentPillFgMuted;
    IosTheme.COMPOSER_PANEL_BG = p.composerPanel;
    IosTheme.COMPOSER_SURFACE_BG = p.composerSurface;
    IosTheme.COMPOSER_BORDER = p.composerBorder;
    IosTheme.TAB_SELECTED_BG = p.tabSelectedBg;
    IosTheme.WARNING_BG = p.warningBg;
    IosTheme.WARNING_FG = p.warningFg;
    IosTheme.DANGER_BG = p.dangerBg;
    IosTheme.DANGER_FG = p.dangerFg;
    IosTheme.DRAWER_BG = p.drawerBg;
    IosTheme.DRAWER_FG = p.drawerFg;
    IosTheme.DRAWER_FG_MUTED = p.drawerFgMuted;
    IosTheme.DRAWER_BORDER = p.drawerBorder;
    IosTheme.THREAD_SELECTED = p.threadSelected;
    IosTheme.THREAD_SELECTED_FG = p.threadSelectedFg;
    IosTheme.THREAD_HOVER = p.threadHover;
    if (dark) {
      IosTheme.SKY = '#51A2FF';
      IosTheme.INDIGO = '#818CF8';
      IosTheme.FUCHSIA = '#E879F9';
      IosTheme.EMERALD = '#34D399';
      IosTheme.AMBER = '#FBBF24';
      IosTheme.STATUS_SKY = '#51A2FF';
      IosTheme.STATUS_INDIGO = '#818CF8';
      IosTheme.STATUS_FUCHSIA = '#E879F9';
      IosTheme.STATUS_EMERALD = '#34D399';
    } else {
      IosTheme.SKY = '#0284C7';
      IosTheme.INDIGO = '#4F46E5';
      IosTheme.FUCHSIA = '#C026D3';
      IosTheme.EMERALD = '#047857';
      IosTheme.AMBER = '#B45309';
      IosTheme.STATUS_SKY = '#0284C7';
      IosTheme.STATUS_INDIGO = '#4F46E5';
      IosTheme.STATUS_FUCHSIA = '#C026D3';
      IosTheme.STATUS_EMERALD = '#047857';
    }
    return p;
  }
}
