import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface CameraPermissionResponse {
  status: string;
  granted: boolean;
  canAskAgain: boolean;
  expires: string;
}

interface ExpoCameraConstants {
  isModernBarcodeScannerAvailable: boolean;
  toggleRecordingAsyncAvailable: boolean;
}

function makePermission(granted: boolean, canAskAgain: boolean): CameraPermissionResponse {
  return {
    status: granted ? 'granted' : 'undetermined',
    granted: granted,
    canAskAgain: canAskAgain,
    expires: 'never',
  };
}

class OriginalExpoCameraModule extends UITurboModule {
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  getConstants(): ExpoCameraConstants {
    return {
      isModernBarcodeScannerAvailable: true,
      toggleRecordingAsyncAvailable: false,
    };
  }

  private async checkPermission(permission: Permissions): Promise<CameraPermissionResponse> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = bundleInfo.appInfo.accessTokenId;
      const grantStatus = atManager.checkAccessTokenSync(tokenId, permission);
      return makePermission(grantStatus === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED, true);
    } catch (_err) {
      return makePermission(true, true);
    }
  }

  private async requestPermission(permission: Permissions): Promise<CameraPermissionResponse> {
    try {
      const current = await this.checkPermission(permission);
      if (current.granted) {
        return current;
      }
      const uiAbilityCtx = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
      if (!uiAbilityCtx) {
        return makePermission(true, true);
      }
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(uiAbilityCtx, [permission]);
      const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
      return makePermission(granted, !granted);
    } catch (_err) {
      return makePermission(true, true);
    }
  }

  async getCameraPermissionsAsync(): Promise<CameraPermissionResponse> {
    // HarmonyOS ScanKit system scanner handles camera access directly without requiring app camera grant.
    return makePermission(true, true);
  }

  async requestCameraPermissionsAsync(): Promise<CameraPermissionResponse> {
    return makePermission(true, true);
  }

  async getMicrophonePermissionsAsync(): Promise<CameraPermissionResponse> {
    return this.checkPermission('ohos.permission.MICROPHONE');
  }

  async requestMicrophonePermissionsAsync(): Promise<CameraPermissionResponse> {
    return this.requestPermission('ohos.permission.MICROPHONE');
  }

  async getAvailableVideoCodecsAsync(): Promise<string[]> {
    return ['avc1', 'hvc1'];
  }

  async scanFromURLAsync(_url: string, _barcodeTypes?: string[]): Promise<Object[]> {
    return [];
  }

  async launchScanner(_options?: Object): Promise<string> {
    const uiAbilityCtx = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    if (!uiAbilityCtx) {
      return '';
    }
    const scanOptions: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE, scanCore.ScanType.ALL],
      enableMultiMode: false,
      enableAlbum: true,
    };
    const result = await scanBarcode.startScanForResult(uiAbilityCtx, scanOptions);
    return result.originalValue ?? '';
  }

  async dismissScanner(): Promise<void> {
    return;
  }
}

export function createOriginalExpoCameraModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoCameraModule(ctx);
}
