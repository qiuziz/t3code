import { IosTheme, MobileThemePalette } from './IosTheme';

/**
 * Local visual tokens for the Composer capsule and backdrop.
 * Defined here to avoid editing IosTheme.ets while aligning with
 * apps/mobile/generated-uniwind-themes.css and ComposerSurface.tsx.
 */
export class ComposerTokens {
  static readonly COLLAPSED_CHROME: number = 60;
  static readonly BOTTOM_GUTTER: number = 6;
  static readonly TRANSITION_DURATION_MS: number = 260;

  static readonly RADIUS_REGULAR: number = 27;
  static readonly RADIUS_LARGE: number = 31;
  static readonly PADDING_V_REGULAR: number = 2;
  static readonly PADDING_V_LARGE: number = 9;

  // Color fields track IosTheme.applyScheme(dark) — never leave them light-only.
  static SURFACE: string = 'rgba(244, 244, 245, 0.94)';
  static GLASS_SURFACE: string = 'rgba(255, 255, 255, 0.74)';
  static BORDER: string = 'rgba(228, 228, 231, 0.8)';
  static SHADOW: string = 'rgba(0, 0, 0, 0.14)';
  static DISABLED_BG: string = 'rgba(39, 39, 42, 0.12)';
  static GROUPED_CARD_BG: string = '#F4F4F5';
  static CHIP_BG: string = '#EFEFF1';
  static SHEET_BG: string = '#FCFCFC';

  static GRADIENT_TOP: string = 'rgba(252, 252, 252, 0.0)';
  static GRADIENT_MID: string = 'rgba(252, 252, 252, 0.60)';
  static GRADIENT_BOTTOM: string = 'rgba(252, 252, 252, 0.90)';

  /** Keep the composer capsule in sync with Appearance (light/dark). */
    static applyPalette(palette: MobileThemePalette): void {
    ComposerTokens.SURFACE = palette.composerSurface;
    ComposerTokens.GLASS_SURFACE = palette.dark ? 'rgba(34, 34, 38, 0.62)' : 'rgba(255, 255, 255, 0.62)';
    ComposerTokens.BORDER = palette.composerBorder;
    ComposerTokens.SHADOW = palette.dark ? 'rgba(0, 0, 0, 0.28)' : 'rgba(0, 0, 0, 0.08)';
    ComposerTokens.DISABLED_BG = palette.dark ? 'rgba(255, 255, 255, 0.16)' : 'rgba(39, 39, 42, 0.12)';
    ComposerTokens.GROUPED_CARD_BG = palette.groupedCard;
    ComposerTokens.CHIP_BG = palette.rowHover;
    ComposerTokens.SHEET_BG = palette.screen;
    ComposerTokens.GRADIENT_TOP = palette.dark ? 'rgba(10, 10, 10, 0.0)' : 'rgba(249, 248, 250, 0.0)';
    ComposerTokens.GRADIENT_MID = palette.dark ? 'rgba(10, 10, 10, 0.32)' : 'rgba(249, 248, 250, 0.34)';
    ComposerTokens.GRADIENT_BOTTOM = palette.dark ? 'rgba(10, 10, 10, 0.76)' : 'rgba(249, 248, 250, 0.78)';
  }

  static applyScheme(dark: boolean): void {
    if (dark) {
      ComposerTokens.SURFACE = '#1C1C1F';
      ComposerTokens.GLASS_SURFACE = 'rgba(28, 28, 31, 0.86)';
      ComposerTokens.BORDER = 'rgba(255, 255, 255, 0.11)';
      ComposerTokens.SHADOW = 'rgba(0, 0, 0, 0.28)';
      ComposerTokens.DISABLED_BG = 'rgba(255, 255, 255, 0.16)';
      ComposerTokens.GROUPED_CARD_BG = '#1A1B1B';
      ComposerTokens.CHIP_BG = '#141414';
      ComposerTokens.SHEET_BG = '#0A0A0A';
      ComposerTokens.GRADIENT_TOP = 'rgba(10, 10, 10, 0.0)';
      ComposerTokens.GRADIENT_MID = 'rgba(10, 10, 10, 0.60)';
      ComposerTokens.GRADIENT_BOTTOM = 'rgba(10, 10, 10, 0.90)';
      return;
    }
    ComposerTokens.SURFACE = 'rgba(255, 255, 255, 0.94)';
    ComposerTokens.GLASS_SURFACE = 'rgba(255, 255, 255, 0.74)';
    ComposerTokens.BORDER = 'rgba(0, 0, 0, 0.08)';
    ComposerTokens.SHADOW = 'rgba(0, 0, 0, 0.08)';
    ComposerTokens.DISABLED_BG = 'rgba(39, 39, 42, 0.12)';
    ComposerTokens.GROUPED_CARD_BG = '#F4F4F5';
    ComposerTokens.CHIP_BG = '#EFEFF1';
    ComposerTokens.SHEET_BG = '#FCFCFC';
    ComposerTokens.GRADIENT_TOP = 'rgba(252, 252, 252, 0.0)';
    ComposerTokens.GRADIENT_MID = 'rgba(252, 252, 252, 0.60)';
    ComposerTokens.GRADIENT_BOTTOM = 'rgba(252, 252, 252, 0.90)';
  }
}

@Component
export struct ComposerSurface {
  @Prop usesLargeControls: boolean = false;
  @Prop bottomInset: number = 6;
  @Prop translucentThreadBackdrop: boolean = false;
  @BuilderParam content: () => void = this.defaultContent;

  @Builder
  private defaultContent() {
  }

  private pillRadius(): number {
    return this.usesLargeControls ? ComposerTokens.RADIUS_LARGE : ComposerTokens.RADIUS_REGULAR;
  }

  private pillPaddingVertical(): number {
    return this.usesLargeControls ? ComposerTokens.PADDING_V_LARGE : ComposerTokens.PADDING_V_REGULAR;
  }

  build() {
    Column() {
      Column() {
        Column() {
          this.content();
        }
        .width('100%')
        .padding({
          left: 6,
          right: 6,
          top: this.pillPaddingVertical(),
          bottom: this.pillPaddingVertical(),
        })
        .borderRadius(this.pillRadius())
        .clip(true);
      }
      .width('100%')
      .borderRadius(this.pillRadius())
      .backgroundColor(ComposerTokens.GLASS_SURFACE)
      .backgroundBlurStyle(BlurStyle.Thin, { colorMode: IosTheme.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT, adaptiveColor: AdaptiveColor.DEFAULT, scale: 1.0 })
      .border({ width: 0.5, color: ComposerTokens.BORDER })
      .shadow({
        radius: 28,
        color: ComposerTokens.SHADOW,
        offsetX: 0,
        offsetY: 10,
      });
    }
    .width('100%')
    .constraintSize({ minHeight: ComposerTokens.COLLAPSED_CHROME })
    .padding({
      left: 12,
      right: 12,
      top: 6,
      bottom: this.bottomInset + ComposerTokens.BOTTOM_GUTTER,
    })
    .linearGradient({
      angle: 180,
      // The thread owns the opaque bottom safety strip; the pill can sample the softened feed.
      colors: this.translucentThreadBackdrop ? [
        [ComposerTokens.GRADIENT_TOP, 0.0],
        [ComposerTokens.GRADIENT_MID, 0.55],
        [ComposerTokens.GRADIENT_BOTTOM, 1.0],
      ] : [
        [ComposerTokens.GRADIENT_TOP, 0.0],
        [IosTheme.SCREEN_BG, 0.3],
        [IosTheme.SCREEN_BG, 1.0],
      ],
    });
  }
}
