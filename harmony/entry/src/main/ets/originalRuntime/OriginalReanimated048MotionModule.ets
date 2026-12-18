import accessibility from '@ohos.accessibility';
import deviceInfo from '@ohos.deviceInfo';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

// Before the original RN install returns its boolean, obtain this app's actual
// native accessibility snapshot on the same RN instance's MAIN TurboModule.
// No device setting is written. Null is unsupported/unavailable, not false.
class OriginalReanimated048MotionModule extends UITurboModule {
  static readonly NAME: string = 'ReanimatedModule';
  private consumed: boolean = false;
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }
  readOriginalReducedMotionSnapshot(): boolean | null {
    if (this.consumed) {
      return null;
    }
    this.consumed = true;
    if (deviceInfo.sdkApiVersion < 23 || !canIUse('SystemCapability.BarrierFree.Accessibility.Core')) {
      return null;
    }
    try {
      return accessibility.isAnimationReduceEnabledSync();
    } catch {
      return null;
    }
  }
}

// This factory is installed only along with the real C++ ReanimatedModule
// provider on the isolated original renderer, never in the older App entry.
export function createOriginalReanimated048MotionModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalReanimated048MotionModule(ctx);
}
