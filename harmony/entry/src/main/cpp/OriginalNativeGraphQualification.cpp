#include "RNOH/PackageProvider.h"
#include "originalCompactStack/OriginalCompactStackPackage.h"
#include "originalLegacyEnvelope/OriginalLegacyEnvelopePackage.h"
#include "originalWorkspaceHeader/OriginalWorkspaceHeaderPackage.h"
#include "originalWorkspaceSplit/OriginalWorkspaceSplitPackage.h"
#include "originalWorkspaceTabs/OriginalWorkspaceTabsPackage.h"
#include "originalSidebarDock/OriginalSidebarDockPackage.h"
#include "originalSafeArea/OriginalSafeAreaFabricPackage.h"
#include "keyboard/OriginalKeyboardPackage.h"
#include "originalRuntime/OriginalRNGH35ModulePackage.h"
#include "originalRuntime/OriginalWorklets014Package.h"
#include "originalRuntime/OriginalReanimated048Package.h"
#include "originalRuntime/OriginalExpoDevice088.h"
#include "originalRuntime/OriginalExpoClipboard088.h"
#include "originalRuntime/OriginalShare088.h"
#include "originalRuntime/OriginalFileCollation088.h"
#include "originalRuntime/OriginalExpoImagePicker088.h"
#include "originalRuntime/OriginalExpoDocumentPicker088.h"
#include "originalRuntime/OriginalExpoFileSystem088.h"
#include "originalRuntime/OriginalExpoNotifications088.h"
#include "originalRuntime/OriginalExpoHaptics088.h"
#include "originalRuntime/OriginalExpoSecureStore088.h"
#include "originalRuntime/OriginalExpoSharing088.h"
#include "originalRuntime/OriginalExpoNetwork088.h"
#include "originalRuntime/OriginalExpoCamera088.h"
#include "originalRuntime/OriginalExpoGlassAndVoice088.h"
#include "originalRuntime/OriginalExpoAudio088.h"
#include "originalRuntime/OriginalExpoCrypto088.h"
#include "originalRuntime/OriginalT3BridgeModules088.h"
#include "originalRuntime/OriginalSvg088.h"
#include <stdexcept>
#include <utility>

namespace t3::harmony {

namespace original {
rnoh::Package::Shared makeBoundOriginalExpoCore058Package(rnoh::Package::Context context);
} // namespace original

rnoh::Package::Shared makeOriginalPlatformBindingsPackage(rnoh::Package::Context context);
rnoh::Package::Shared makeOriginalExpoLinkingCppPackage(rnoh::Package::Context context);
rnoh::Package::Shared makeOriginalExpoAssetCppPackage(rnoh::Package::Context context);
rnoh::Package::Shared makeOriginalExpoFontCppPackage(rnoh::Package::Context context);

// Link-time qualification only. Deliberately absent from the ordinary
// PackageProvider and every Ability, so no original descriptor registers in
// the published renderer or a 0.86 qualification instance.
std::vector<std::shared_ptr<rnoh::Package>> makeQualifiedOriginalNativeFactories(
    rnoh::Package::Context context,
    original::AcquireOriginalReanimated048Platform acquireReanimated) {
  if (!acquireReanimated) {
    throw std::invalid_argument("original renderer requires the real owner-bound Reanimated platform");
  }
  return {
      makeOriginalPlatformBindingsPackage(context),
      original::makeBoundOriginalExpoCore058Package(context),
      original::makeOriginalExpoDevice088Package(context),
      original::makeOriginalExpoClipboard088Package(context),
      original::makeOriginalShare088Package(context),
      original::makeOriginalFileCollation088Package(context),
      original::makeOriginalExpoImagePicker088Package(context),
      original::makeOriginalExpoDocumentPicker088Package(context),
      original::makeOriginalExpoFileSystem088Package(context),
      original::makeOriginalExpoNotifications088Package(context),
      original::makeOriginalExpoHaptics088Package(context),
      original::makeOriginalExpoSecureStore088Package(context),
      original::makeOriginalExpoSharing088Package(context),
      original::makeOriginalExpoNetwork088Package(context),
      original::makeOriginalExpoCamera088Package(context),
      original::makeOriginalExpoGlassAndVoice088Package(context),
      original::makeOriginalExpoAudio088Package(context),
      original::makeOriginalExpoCrypto088Package(context),
      original::makeOriginalT3BridgeModules088Package(context),
      original::makeOriginalSvg088Package(context),
      makeOriginalCompactStackPackage(context),
      makeOriginalLegacyEnvelopePackage(context),
      makeOriginalWorkspaceHeaderPackage(context),
      makeOriginalWorkspaceSplitPackage(context),
      makeOriginalWorkspaceTabsPackage(context),
      makeOriginalSidebarDockPackage(context),
      makeOriginalSafeAreaFabricPackage(context),
      rnoh::makeOriginalKeyboardPackage(context),
      original::makeOriginalWorklets014Package(context),
      original::makeOriginalReanimated048Package(context, std::move(acquireReanimated)),
      rngh3::makeOriginalRNGH35ModulePackage(context),
      makeOriginalExpoAssetCppPackage(context),
      makeOriginalExpoFontCppPackage(context),
      makeOriginalExpoLinkingCppPackage(context),
  };
}

} // namespace t3::harmony
