import { RNOHPackage } from '@rnoh/react-native-openharmony';
import type { TurboModule, TurboModuleContext } from '@rnoh/react-native-openharmony/ts';
import { RNGestureHandlerModule } from './rnoh/RNGestureHandlerModule';

// Detached provider; keep out of the ordinary and original-preview package lists
// until the real Worklets, RN/Fabric view registrations and actual entry pass.
export class OriginalRNGH35ModulePackage extends RNOHPackage {
  getUITurboModuleFactoryByNameMap(): Map<string, (ctx: TurboModuleContext) => TurboModule | null> {
    return new Map<string, (ctx: TurboModuleContext) => TurboModule | null>().set(
      RNGestureHandlerModule.NAME,
      (ctx: TurboModuleContext): TurboModule => new RNGestureHandlerModule(ctx)
    );
  }
}
