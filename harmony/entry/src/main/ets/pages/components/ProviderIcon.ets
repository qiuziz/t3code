import { IosTheme } from './IosTheme';
import {
  ProviderIconSpec,
  providerIconResource,
  providerIconSpec,
  resolveOfficialAcpRegistryIconUrl,
  resolveProviderIconKey,
} from './ProviderIconAssets';

export { resolveProviderIconKey, providerIconSpec, resolveOfficialAcpRegistryIconUrl } from './ProviderIconAssets';

function hexToUnitRgb(hex: string): number[] {
  const clean: string = hex.replace('#', '').trim();
  let rgb: string = clean;
  if (clean.length === 8) {
    rgb = clean.slice(2);
  }
  if (rgb.length !== 6) {
    return IosTheme.isDark ? [0.96, 0.96, 0.96] : [0.15, 0.15, 0.16];
  }
  const r: number = parseInt(rgb.slice(0, 2), 16) / 255;
  const g: number = parseInt(rgb.slice(2, 4), 16) / 255;
  const b: number = parseInt(rgb.slice(4, 6), 16) / 255;
  return [
    isNaN(r) ? 0.5 : r,
    isNaN(g) ? 0.5 : g,
    isNaN(b) ? 0.5 : b,
  ];
}

/**
 * Official provider glyph (aligned 1:1 with iOS ProviderIcon.tsx).
 * Supports built-in provider PNGs, vector SVG ACP Registry fallback logo,
 * and remote official ACP Registry icon URLs tinted to foreground.
 */
@Component
export struct ProviderIcon {
  @Prop driver: string = '';
  @Prop fallbackHint: string = '';
  @Prop iconUrl: string = '';
  @Prop iconSize: number = 16;
  @State private remoteLoadedUrl: string = '';
  @State private remoteFailedUrl: string = '';

  private spec(): ProviderIconSpec {
    const primaryKey: string = resolveProviderIconKey(this.driver);
    if (primaryKey !== 'default') {
      return providerIconSpec(primaryKey);
    }
    if (this.fallbackHint.length > 0) {
      const hintKey: string = resolveProviderIconKey(this.fallbackHint);
      if (hintKey !== 'default') {
        return providerIconSpec(hintKey);
      }
    }
    return providerIconSpec(this.driver);
  }

  private resolvedRemoteIconUrl(): string {
    if (this.driver.trim() !== 'acpRegistry') {
      return '';
    }
    return resolveOfficialAcpRegistryIconUrl(this.iconUrl);
  }

  /** Premultiplied-safe tint: RGB' = fgColor * A, A' = A (transparent stays 0). */
  private foregroundTintFilter(): ColorFilter {
    const rgb: number[] = hexToUnitRgb(IosTheme.FOREGROUND);
    return new ColorFilter([
      0, 0, 0, rgb[0], 0,
      0, 0, 0, rgb[1], 0,
      0, 0, 0, rgb[2], 0,
      0, 0, 0, 1, 0,
    ]);
  }

  build() {
    if (this.spec().key === 'acpRegistry') {
      Stack({ alignContent: Alignment.Center }) {
        if (this.resolvedRemoteIconUrl().length === 0 || this.remoteLoadedUrl !== this.resolvedRemoteIconUrl()) {
          Image(providerIconResource('acpRegistry'))
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .fillColor(IosTheme.FOREGROUND)
            .draggable(false)
            .accessibilityLevel('no');
        }
        if (this.resolvedRemoteIconUrl().length > 0 && this.remoteFailedUrl !== this.resolvedRemoteIconUrl()) {
          Image(this.resolvedRemoteIconUrl())
            .width(this.iconSize)
            .height(this.iconSize)
            .objectFit(ImageFit.Contain)
            .colorFilter(this.foregroundTintFilter())
            .opacity(this.remoteLoadedUrl === this.resolvedRemoteIconUrl() ? 1 : 0)
            .draggable(false)
            .accessibilityLevel('no')
            .onComplete(() => {
              this.remoteLoadedUrl = this.resolvedRemoteIconUrl();
            })
            .onError(() => {
              this.remoteFailedUrl = this.resolvedRemoteIconUrl();
            });
        }
      }
      .width(this.iconSize)
      .height(this.iconSize);
    } else if (this.spec().tintsIcon) {
      Image(providerIconResource(this.spec().key))
        .width(this.iconSize)
        .height(this.iconSize)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .accessibilityLevel('no')
        .colorFilter(this.foregroundTintFilter());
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
