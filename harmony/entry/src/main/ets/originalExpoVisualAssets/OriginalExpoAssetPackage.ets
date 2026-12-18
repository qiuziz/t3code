import fs from '@ohos.file.fs';
import fileUri from '@ohos.file.fileuri';
import cryptoFramework from '@ohos.security.cryptoFramework';
import { RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';
import { OriginalAssetRecord, ORIGINAL_ASSET_RECORDS } from './OriginalAssetManifest';

function hex(bytes: Uint8Array): string {
  let result: string = '';
  for (let i: number = 0; i < bytes.length; i++) result += bytes[i].toString(16).padStart(2, '0');
  return result;
}
function sourceName(uri: string): string {
  // Never read the caller path. URI supplies only an exact Metro basename.
  if (uri.length > 2048 || uri.includes('%') || uri.includes('?') || uri.includes('#') ||
    uri.includes('\\') || !/^(file:\/\/\/|resource:\/\/RAWFILE\/|asset:\/\/\/)[A-Za-z0-9_.@\/-]+$/.test(uri))
    throw new Error('E_ORIGINAL_ASSET_UNSUPPORTED_URI');
  const tokens: string[] = uri.split('/');
  if (tokens.includes('..') || tokens.includes('.')) throw new Error('E_ORIGINAL_ASSET_UNSUPPORTED_URI');
  return tokens[tokens.length - 1];
}
class OriginalExpoAsset extends UITurboModule {
  async downloadAsync(uri: string, md5Hash: string | null, type: string): Promise<string> {
    const basename: string = sourceName(uri);
    if (md5Hash === null || !/^[a-f0-9]{32}$/.test(md5Hash)) throw new Error('E_ORIGINAL_ASSET_UNPINNED');
    const found: OriginalAssetRecord[] = ORIGINAL_ASSET_RECORDS.filter((item: OriginalAssetRecord) =>
      item.type === type && item.fileName === basename &&
      (item.assetHash === md5Hash || item.md5 === md5Hash));
    if (found.length !== 1) throw new Error('E_ORIGINAL_ASSET_UNPINNED');
    const record: OriginalAssetRecord = found[0];
    const ctx = this.ctx.uiAbilityContext;
    const bytes: Uint8Array = ctx.resourceManager.getRawFileContentSync(record.raw);
    const verifier = cryptoFramework.createMd('SHA256');
    verifier.updateSync({ data: bytes });
    if (bytes.length !== record.bytes || hex(verifier.digestSync().data) !== record.sha256)
      throw new Error('E_ORIGINAL_ASSET_INTEGRITY');
    const dest: string = ctx.cacheDir + '/T3OriginalAsset-' + record.sha256 + '.' + record.type;
    // Do not truncate/follow an existing target. Publish only verified complete bytes.
    const tempDir: string = fs.mkdtempSync(ctx.cacheDir + '/T3OriginalAssetTmp-');
    const intermediate: string = tempDir + '/asset';
    try {
      const descriptor = fs.openSync(intermediate,
        fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.NOFOLLOW);
      try {
        if (fs.writeSync(descriptor.fd, bytes.slice().buffer, { length: bytes.byteLength }) !== bytes.byteLength)
          throw new Error('E_ORIGINAL_ASSET_COPY');
        fs.fsyncSync(descriptor.fd);
      } finally {
        fs.closeSync(descriptor);
      }
      fs.renameSync(intermediate, dest);
    } finally {
      try { if (fs.accessSync(intermediate)) fs.unlinkSync(intermediate); } catch (_error) {}
      fs.rmdirSync(tempDir);
    }
    return fileUri.getUriFromPath(dest);
  }
}
export class OriginalExpoAssetPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('ExpoAsset', (ctx: UITurboModuleContext) => new OriginalExpoAsset(ctx));
    return factories;
  }
}
