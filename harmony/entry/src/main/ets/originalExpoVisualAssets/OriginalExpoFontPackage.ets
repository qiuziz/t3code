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
  getLoadedFonts(): string[] {
    return this.loaded ? [family] : [];
  }
  async loadAsync(name: string, localUri: string): Promise<void> {
    const ctx = this.ctx.uiAbilityContext;
    const cachePath: string = ctx.cacheDir + '/T3OriginalAsset-' + hash + '.ttf';
    // Validate canonical URI equality before opening the internally computed path.
    if (name !== family || fileUri.getUriFromPath(cachePath) !== localUri)
      throw new Error('E_ORIGINAL_FONT_UNSUPPORTED');
    const f = fs.openSync(cachePath, fs.OpenMode.READ_ONLY | fs.OpenMode.NOFOLLOW);
    try {
      const stat = fs.statSync(f.fd);
      const data: ArrayBuffer = new ArrayBuffer(size);
      if (!stat.isFile() || stat.size !== size || fs.readSync(f.fd, data) !== size ||
        !matches(new Uint8Array(data)) || !matches(ctx.resourceManager.getRawFileContentSync(raw)))
        throw new Error('E_ORIGINAL_FONT_INTEGRITY');
    } finally { fs.closeSync(f); }
    if (!this.loaded) {
      // Register against the owning RN Text renderer using the immutable packaged source;
      // never reread a caller URI or mutable cache bytes in the native font registration.
      this.ctx.rnInstance.registerFont(family, $rawfile('t3-original/assets/dcc4d01ec28a04aed19c16fa013979dde1bbbf86f6f499287a612779b0f8fdb2.ttf'));
      this.loaded = true;
    }
  }
  async loadFontFamilyAsync(name: string, faces: FontFace[]): Promise<void> {
    if (faces.length !== 1 || (faces[0].weight !== undefined && faces[0].weight !== 400) ||
      (faces[0].style !== undefined && faces[0].style !== 'normal'))
      throw new Error('E_ORIGINAL_FONT_VARIANTS_UNSUPPORTED');
    await this.loadAsync(name, faces[0].localUri);
  }
}
export class OriginalExpoFontPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('ExpoFontLoader', (ctx: UITurboModuleContext) => new OriginalExpoFontLoader(ctx));
    return factories;
  }
}
