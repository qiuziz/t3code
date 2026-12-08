import { IosTheme } from './IosTheme';
import {
  ProviderIconSpec,
  providerIconResource,
  providerIconSpec,
  resolveProviderIconKey,
} from './ProviderIconAssets';

export { resolveProviderIconKey, providerIconSpec } from './ProviderIconAssets';

/**
 * Official provider glyph (same PNGs as iOS PROVIDER_CHIP_ICONS / ProviderIcon).
 * Monochrome assets are tinted to the current foreground so light/dark both read.
 */
@Component
export struct ProviderIcon {
  @Prop driver: string = '';
  @Prop iconSize: number = 16;

  private spec(): ProviderIconSpec {
    return providerIconSpec(this.driver);
  }

  /** Black-out matrix: keep alpha, force RGB to 0 so white glyphs become foreground black. */
  private blackTintFilter(): ColorFilter {
    return new ColorFilter([
      0, 0, 0, 0, 0,
      0, 0, 0, 0, 0,
      0, 0, 0, 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }

  /** Light-out matrix for dark theme: force RGB to white while keeping alpha. */
  private whiteTintFilter(): ColorFilter {
    return new ColorFilter([
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 0, 255,
      0, 0, 0, 1, 0,
    ]);
  }

  build() {
    if (this.spec().tintsIcon) {
      Image(providerIconResource(this.spec().key))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .accessibilityLevel('no')
        .colorFilter(IosTheme.isDark ? this.whiteTintFilter() : this.blackTintFilter());
    } else {
      Image(providerIconResource(this.spec().key))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .accessibilityLevel('no');
    }
  }
}
