import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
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

function makePermission(granted: boolean, canAskAgain: boolean, status?: string): CameraPermissionResponse {
  const resolvedStatus: string = status ?? (granted ? 'granted' : (canAskAgain ? 'undetermined' : 'denied'));
  return {
    status: resolvedStatus,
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
      const granted: boolean = grantStatus === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      hilog.info(0x0000, 'T3Camera', 'checkPermission %{public}s granted=%{public}s', permission, String(granted));
      return makePermission(granted, true);
    } catch (_err) {
      hilog.warn(0x0000, 'T3Camera', 'checkPermission %{public}s failed', permission);
      return makePermission(false, true, 'undetermined');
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
        hilog.warn(0x0000, 'T3Camera', 'requestPermission %{public}s missing uiAbilityContext', permission);
        return makePermission(false, false, 'denied');
      }
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(uiAbilityCtx, [permission]);
      const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
      // On HarmonyOS, once a user_grant permission is denied, subsequent requestPermissionsFromUser calls
      // do not re-show the system dialog; match iOS by returning denied + canAskAgain=false so JS can
      // offer the Settings prompt (ConnectionsNewRouteScreen.tsx:159-168).
      hilog.info(0x0000, 'T3Camera', 'requestPermission %{public}s granted=%{public}s', permission, String(granted));
      return granted ? makePermission(true, true, 'granted') : makePermission(false, false, 'denied');
    } catch (_err) {
      hilog.warn(0x0000, 'T3Camera', 'requestPermission %{public}s threw', permission);
      return makePermission(false, false, 'denied');
    }
  }

  async getCameraPermissionsAsync(): Promise<CameraPermissionResponse> {
    return this.checkPermission('ohos.permission.CAMERA');
  }

  async requestCameraPermissionsAsync(): Promise<CameraPermissionResponse> {
    return this.requestPermission('ohos.permission.CAMERA');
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
