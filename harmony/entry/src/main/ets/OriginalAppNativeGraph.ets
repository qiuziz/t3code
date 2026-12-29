import { OriginalPassthroughViewsPackage } from './originalRuntime/OriginalPassthroughViews';
import type { RNInstance, RNPackageContext } from '@rnoh/react-native-openharmony';
import { window } from '@kit.ArkUI';
import { OriginalCompactStackPackage } from './originalCompactStack/OriginalCompactStackHost';
import { OriginalLegacyEnvelopePackage } from './originalLegacyEnvelope/OriginalLegacyEnvelope';
import { OriginalWorkspaceHeaderPackage } from './originalWorkspaceHeader/OriginalV5NativeHeader';
import { OriginalWorkspaceSplitPackage } from './originalWorkspaceSplit/OriginalWorkspaceSplit';
import { OriginalSidebarDockPackage } from './originalSidebarDock/OriginalSidebarDock';
import { OriginalWorkspaceTabsPackage } from './originalWorkspaceTabs/OriginalWorkspaceTabs';
import {
  OriginalSafeAreaFabricPackage, bindOriginalSafeAreaWindow,
} from './originalSafeArea/fabric/OriginalSafeAreaProvider';
import { bindOriginalWorkspaceVisibility } from './originalWorkspaceTabs/OriginalWorkspaceVisibilityFence';
import { OriginalKeyboardPackage, bindOriginalKeyboardWindow } from './keyboard/OriginalKeyboardPackage';
import { OriginalRNGH35ModulePackage } from './originalRNGH35/OriginalRNGH35ModulePackage';
import { OriginalExpoAssetPackage } from './originalExpoVisualAssets/OriginalExpoAssetPackage';
import { OriginalExpoFontPackage } from './originalExpoVisualAssets/OriginalExpoFontPackage';
import { OriginalExpoLinkingPackage } from './originalRuntime/OriginalExpoLinkingPackage';
import { requireOriginalRendererLaunch } from './OriginalRendererLaunchGate';
import { RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';
import { createOriginalReanimated048MotionModule } from './originalRuntime/OriginalReanimated048MotionModule';
import { createOriginalExpoPublicMetadataModule } from './originalRuntime/OriginalExpoPublicMetadataModule';
import { createOriginalGtLocaleModule } from './originalRuntime/OriginalGtLocaleModule';
import { createOriginalFileCollationModule } from './originalRuntime/OriginalFileCollationModule';
import { createOriginalExpoClipboardModule } from './originalRuntime/OriginalExpoClipboardModule';
import { createOriginalShareModule } from './originalRuntime/OriginalShareModule';
import { createOriginalExpoImagePickerModule } from './originalRuntime/OriginalExpoImagePickerModule';
import { createOriginalExpoDocumentPickerModule } from './originalRuntime/OriginalExpoDocumentPickerModule';
import { createOriginalExpoFileSystemModule } from './originalRuntime/OriginalExpoFileSystemModule';
import { createOriginalExpoNotificationsModule } from './originalRuntime/OriginalExpoNotificationsModule';
import { createOriginalExpoHapticsModule } from './originalRuntime/OriginalExpoHapticsModule';
import { createOriginalExpoSecureStoreModule } from './originalRuntime/OriginalExpoSecureStoreModule';
import { createOriginalExpoSharingModule } from './originalRuntime/OriginalExpoSharingModule';
import { createOriginalExpoNetworkModule } from './originalRuntime/OriginalExpoNetworkModule';
import { createOriginalExpoCameraModule } from './originalRuntime/OriginalExpoCameraModule';
import { createOriginalExpoAudioModule } from './originalRuntime/OriginalExpoAudioModule';
import { createOriginalAlertManagerModule } from './originalRuntime/OriginalAlertManagerModule';
import { createOriginalT3NativeControlsModule } from './originalRuntime/OriginalT3NativeControlsModule';
import { createOriginalT3WebSocketModule } from './originalRuntime/OriginalT3WebSocketModule';
import { createOriginalT3ComposerEditorModule } from './originalRuntime/OriginalT3ComposerEditorModule';
import { createOriginalT3PreviewTunnelModule } from './originalRuntime/OriginalTunnelWebView';
import {
  createOriginalExpoGlassEffectModule,
  createOriginalT3VoiceTranscriptionModule,
} from './originalRuntime/OriginalExpoGlassAndVoiceModule';

class OriginalOwnedRuntimePackage extends RNOHPackage {
  getUITurboModuleFactoryByNameMap(): Map<string, (context: UITurboModuleContext) => UITurboModule | null> {
    return new Map<string, (context: UITurboModuleContext) => UITurboModule | null>([
      ['ReanimatedModule', createOriginalReanimated048MotionModule],
      ['ExponentConstants', createOriginalExpoPublicMetadataModule],
      ['ExpoApplication', createOriginalExpoPublicMetadataModule],
      ['GtReactNative', createOriginalGtLocaleModule],
      ['T3OriginalFileCollation', createOriginalFileCollationModule],
      ['ExpoClipboard', createOriginalExpoClipboardModule],
      ['ShareModule', createOriginalShareModule],
      ['ExponentImagePicker', createOriginalExpoImagePickerModule],
      ['ExpoDocumentPicker', createOriginalExpoDocumentPickerModule],
      ['ExpoFileSystem', createOriginalExpoFileSystemModule],
      ['ExpoNotifications', createOriginalExpoNotificationsModule],
      ['ExpoHaptics', createOriginalExpoHapticsModule],
      ['ExpoSecureStore', createOriginalExpoSecureStoreModule],
      ['ExpoSharing', createOriginalExpoSharingModule],
      ['ExpoNetwork', createOriginalExpoNetworkModule],
      ['ExpoCamera', createOriginalExpoCameraModule],
      ['ExpoGlassEffect', createOriginalExpoGlassEffectModule],
      ['T3VoiceTranscription', createOriginalT3VoiceTranscriptionModule],
      ['ExpoAudio', createOriginalExpoAudioModule],
      ['AlertManager', createOriginalAlertManagerModule],
      ['T3NativeControls', createOriginalT3NativeControlsModule],
      ['T3WebSocket', createOriginalT3WebSocketModule],
      ['T3ComposerEditor', createOriginalT3ComposerEditorModule],
      ['T3PreviewTunnel', createOriginalT3PreviewTunnelModule],
    ]);
  }
}

/** Actual same-ABI source composition, outside every existing entry. */
export function createQualifiedOriginalAppPackages(context: RNPackageContext): RNOHPackage[] {
  requireOriginalRendererLaunch();
  return [
    new OriginalCompactStackPackage(context),
    new OriginalLegacyEnvelopePackage(context),
    new OriginalWorkspaceHeaderPackage(context),
    new OriginalWorkspaceSplitPackage(context),
    new OriginalWorkspaceTabsPackage(context),
    new OriginalSidebarDockPackage(context),
    new OriginalSafeAreaFabricPackage(context),
    new OriginalKeyboardPackage(context),
    new OriginalRNGH35ModulePackage(context),
    new OriginalOwnedRuntimePackage(context),
    new OriginalExpoAssetPackage(context),
    new OriginalExpoFontPackage(context),
    new OriginalExpoLinkingPackage(context),
    new OriginalPassthroughViewsPackage(context),
  ];
}

/** Future original root must have one exact native owner and release its binding. */
export function bindQualifiedOriginalRootWindow(instance: RNInstance, stage: window.WindowStage,
  ownerIsCurrent: () => boolean, onOriginalWorkspaceVisible?: () => void): () => void {
  requireOriginalRendererLaunch();
  const release = bindOriginalSafeAreaWindow(instance, stage, ownerIsCurrent);
  if (!release) { throw new Error('original-root-window-is-unqualified'); }
  const releaseKeyboard = bindOriginalKeyboardWindow(instance, stage, ownerIsCurrent);
  if (!releaseKeyboard) {
    release();
    throw new Error('original-root-keyboard-owner-is-unqualified');
  }
  if (onOriginalWorkspaceVisible === undefined) {
    return (): void => { releaseKeyboard(); release(); };
  }
  const releaseVisibility = bindOriginalWorkspaceVisibility(instance, ownerIsCurrent, onOriginalWorkspaceVisible);
  if (!releaseVisibility) {
    releaseKeyboard();
    release();
    throw new Error('original-root-visibility-owner-is-unqualified');
  }
  return (): void => {
    releaseVisibility();
    releaseKeyboard();
    release();
  };
}
