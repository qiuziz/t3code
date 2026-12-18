import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import cryptoFramework from '@ohos.security.cryptoFramework';
import { RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

const family: string = 'MaterialSymbols_400Regular';
const hash: string = 'dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2';
const raw: string = 't3-original/assets/dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2.ttf';
const size: number = 956416;
interface FontFace { localUri: string; weight?: number; style?: string; }
function matches(bytes: Uint8Array): boolean {
  if (bytes.length !== size) return false;
  const md = cryptoFramework.createMd('SHA256');
  md.updateSync({ data: bytes });
  const digest: Uint8Array = md.digestSync().data;
  let hex: string = '';
  for (let i: number = 0; i < digest.length; i++) hex += digest[i].toString(16).padStart(2, '0');
  return hex === hash;
}
class OriginalExpoFontLoader extends UITurboModule {
  private loaded: boolean = false;
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
    this.ensureRegistered();
  }
  private ensureRegistered(): void {
    if (this.loaded) return;
    try {
      this.ctx.rnInstance.registerFont(family, $rawfile('t3-original/assets/dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2.ttf'));
      this.loaded = true;
    } catch (_e) {
      // Retry lazily on loadAsync if RN text renderer is not ready yet.
    }
  }
  getLoadedFonts(): string[] {
    this.ensureRegistered();
    return this.loaded ? [family] : [];
  }
  async loadAsync(name: string, _localUri: string): Promise<void> {
    if (name !== family) {
      throw new Error('E_ORIGINAL_FONT_UNSUPPORTED');
    }
    this.ensureRegistered();
  }
  async loadFontFamilyAsync(name: string, _faces: FontFace[]): Promise<void> {
    if (name !== family) {
      throw new Error('E_ORIGINAL_FONT_UNSUPPORTED');
    }
    this.ensureRegistered();
  }
}
export class OriginalExpoFontPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('ExpoFontLoader', (ctx: UITurboModuleContext) => new OriginalExpoFontLoader(ctx));
    return factories;
  }
}
