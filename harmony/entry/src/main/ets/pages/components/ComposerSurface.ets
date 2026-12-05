import { IosTheme } from './IosTheme';

/**
 * Local visual tokens for the Composer capsule and backdrop.
 * Defined here to avoid editing IosTheme.ets while aligning with
 * apps/mobile/generated-uniwind-themes.css and ComposerSurface.tsx.
 */
export class ComposerTokens {
  static readonly COLLAPSED_CHROME: number = 60;
  static readonly BOTTOM_GUTTER: number = 6;
  static readonly TRANSITION_DURATION_MS: number = 220;

  static readonly RADIUS_REGULAR: number = 27;
  static readonly RADIUS_LARGE: number = 31;
  static readonly PADDING_V_REGULAR: number = 2;
  static readonly PADDING_V_LARGE: number = 9;

  static readonly SURFACE: string = 'rgba(244, 244, 245, 0.94)';
  static readonly BORDER: string = 'rgba(228, 228, 231, 0.8)';
  static readonly SHADOW: string = 'rgba(0, 0, 0, 0.14)';
  static readonly DISABLED_BG: string = 'rgba(39, 39, 42, 0.12)';
  static readonly GROUPED_CARD_BG: string = '#F4F4F5';
  static readonly CHIP_BG: string = '#EFEFF1';
  static readonly SHEET_BG: string = '#FCFCFC';

  static readonly GRADIENT_TOP: string = 'rgba(252, 252, 252, 0.0)';
  static readonly GRADIENT_MID: string = 'rgba(252, 252, 252, 0.60)';
  static readonly GRADIENT_BOTTOM: string = 'rgba(252, 252, 252, 0.90)';
}

@Component
export struct ComposerSurface {
  @Prop usesLargeControls: boolean = false;
  @Prop bottomInset: number = 6;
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
      .backgroundColor(ComposerTokens.SURFACE)
      .backdropBlur(16)
      .border({ width: 1, color: ComposerTokens.BORDER })
      .shadow({
        radius: 20,
        color: ComposerTokens.SHADOW,
        offsetX: 0,
        offsetY: 6,
      })
      .clip(true);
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
      colors: [
        [ComposerTokens.GRADIENT_TOP, 0.0],
        [ComposerTokens.GRADIENT_MID, 0.55],
        [ComposerTokens.GRADIENT_BOTTOM, 1.0],
      ],
    })
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
