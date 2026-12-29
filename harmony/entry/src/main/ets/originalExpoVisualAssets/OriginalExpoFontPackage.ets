import { RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface FontFace {
  localUri: string;
  weight?: number;
  style?: string;
}

interface BundledFontEntry {
  family: string;
  rawfile: Resource;
}

function getBundledFonts(): BundledFontEntry[] {
  return [
    {
      family: 'MaterialSymbols_400Regular',
      rawfile: $rawfile('t3-original/assets/dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2.ttf'),
    },
    {
      family: 'DMSans_400Regular',
      rawfile: $rawfile('t3-original/fonts/DMSans_400Regular.ttf'),
    },
    {
      family: 'DMSans_500Medium',
      rawfile: $rawfile('t3-original/fonts/DMSans_500Medium.ttf'),
    },
    {
      family: 'DMSans_700Bold',
      rawfile: $rawfile('t3-original/fonts/DMSans_700Bold.ttf'),
    },
    {
      family: 'MesloLGS-NF-Regular',
      rawfile: $rawfile('t3-original/fonts/MesloLGS-NF-Regular.ttf'),
    },
    {
      family: 'MesloLGS-NF-Bold',
      rawfile: $rawfile('t3-original/fonts/MesloLGS-NF-Bold.ttf'),
    },
  ];
}

function stripFileScheme(uri: string): string {
  if (!uri) return '';
  if (uri.startsWith('file://')) {
    return uri.slice('file://'.length);
  }
  return uri;
}

class OriginalExpoFontLoader extends UITurboModule {
  private loadedFonts: Set<string> = new Set<string>();
  private bundledInitialized: boolean = false;

  constructor(ctx: UITurboModuleContext) {
    super(ctx);
    this.ensureBundledRegistered();
  }

  private ensureBundledRegistered(): void {
    if (this.bundledInitialized) return;
    const entries = getBundledFonts();
    let anyRegistered = false;
    for (let i = 0; i < entries.length; i++) {
      const entry = entries[i];
      if (this.loadedFonts.has(entry.family)) {
        anyRegistered = true;
        continue;
      }
      try {
        this.ctx.rnInstance.registerFont(entry.family, entry.rawfile);
        this.loadedFonts.add(entry.family);
        anyRegistered = true;
      } catch (_e) {
        // Retry lazily on loadAsync if RN text renderer is not ready yet.
      }
    }
    if (anyRegistered && this.loadedFonts.size >= entries.length) {
      this.bundledInitialized = true;
    }
  }

  private findBundled(name: string): BundledFontEntry | undefined {
    const entries = getBundledFonts();
    for (let i = 0; i < entries.length; i++) {
      if (entries[i].family === name) return entries[i];
    }
    return undefined;
  }

  getLoadedFonts(): string[] {
    this.ensureBundledRegistered();
    const out: string[] = [];
    this.loadedFonts.forEach((f: string) => out.push(f));
    return out;
  }

  async loadAsync(name: string, localUri: string): Promise<void> {
    this.ensureBundledRegistered();
    if (this.loadedFonts.has(name)) {
      return;
    }
    const bundled = this.findBundled(name);
    if (bundled) {
      this.ctx.rnInstance.registerFont(bundled.family, bundled.rawfile);
      this.loadedFonts.add(bundled.family);
      return;
    }
    const path = stripFileScheme(localUri);
    if (path.length > 0) {
      try {
        this.ctx.rnInstance.registerFont(name, path);
        this.loadedFonts.add(name);
        return;
      } catch (_e) {
        // Fall through to mark gracefully so system fallback font renders instead of crashing.
      }
    }
    this.loadedFonts.add(name);
  }

  async loadFontFamilyAsync(name: string, faces: FontFace[]): Promise<void> {
    const firstUri = Array.isArray(faces) && faces.length > 0 && typeof faces[0].localUri === 'string'
      ? faces[0].localUri
      : '';
    await this.loadAsync(name, firstUri);
  }
}

export class OriginalExpoFontPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('ExpoFontLoader', (ctx: UITurboModuleContext) => new OriginalExpoFontLoader(ctx));
    return factories;
  }
}
