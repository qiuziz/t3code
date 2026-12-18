import { bundleManager } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

const ORIGINAL_BUNDLE: string = 'com.qiuz.t3code.mobile';
const ORIGINAL_PUBLIC_SCHEME: string = 't3code';
const ORIGINAL_VIEW_ACTION: string = 'ohos.want.action.viewData';

function readOwnInstalledScheme(own: bundleManager.BundleInfo): string | null {
  const flags: number = bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_HAP_MODULE |
    bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_ABILITY |
    bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_EXTENSION_ABILITY |
    bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_SKILL;
  try {
    // Self metadata only. No URI dispatch, Want retrieval, permissions, or
    // package visibility queries. The original native LinkLease remains the
    // sole authority for any validated internal JS link event.
    const declared = bundleManager.getBundleInfoForSelfSync(flags);
    if (declared.name !== own.name || declared.versionCode !== own.versionCode ||
        declared.versionName !== own.versionName) { return null; }
    const hosts: Set<string> = new Set<string>();
    for (const mod of declared.hapModulesInfo) {
      if (mod.name !== 'entry') { continue; }
      for (const ability of mod.abilitiesInfo) {
        if (ability.name !== 'EntryAbility' || ability.bundleName !== own.name ||
            ability.moduleName !== 'entry' || !ability.exported) { continue; }
        for (const skill of ability.skills) {
          if (!skill.actions.includes(ORIGINAL_VIEW_ACTION)) { continue; }
          for (const uri of skill.uris) {
            if (uri.scheme !== ORIGINAL_PUBLIC_SCHEME) { continue; }
            if (uri.host !== 'pair' && uri.host !== 'threads') { return null; }
            hosts.add(uri.host);
          }
        }
      }
    }
    return hosts.has('pair') && hosts.has('threads') ? ORIGINAL_PUBLIC_SCHEME : null;
  } catch {
    // A missing self-skill witness never creates an Expo scheme.
    return null;
  }
}

class OriginalBundleMetadata {
  readonly bundleName: string;
  readonly versionName: string;
  readonly versionCode: number;
  readonly scheme: string | null;
  constructor(bundleName: string, versionName: string, versionCode: number, scheme: string | null) {
    this.bundleName = bundleName;
    this.versionName = versionName;
    this.versionCode = versionCode;
    this.scheme = scheme;
  }
}

class OriginalExpoPublicMetadataModule extends UITurboModule {
  readOriginalBundleMetadata(): OriginalBundleMetadata | null {
    try {
      const own = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      if (own.name !== ORIGINAL_BUNDLE || own.versionName.length === 0 ||
        !Number.isSafeInteger(own.versionCode) || own.versionCode <= 0) { return null; }
      return new OriginalBundleMetadata(own.name, own.versionName, own.versionCode, readOwnInstalledScheme(own));
    } catch {
      return null;
    }
  }
}

export function createOriginalExpoPublicMetadataModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoPublicMetadataModule(ctx);
}
