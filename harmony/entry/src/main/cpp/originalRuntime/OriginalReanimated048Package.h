#pragma once

#include "RNOH/Package.h"
#include "OriginalReanimated048OptionalCapabilities.h"
#include <reanimated/Tools/PlatformDepMethodsHolder.h>
#include <optional>
#include <functional>
#include <memory>

namespace t3::harmony::original {

// Native-only factory, invoked after the original .14 owner is proven and
// before original 4.8 mutates the UI/RN runtimes. Missing mandatory
// capabilities or unspecified extensions fail; unsupported extensions must
// be declared consistently and fail on any actual use.
struct OriginalReanimated048PlatformBindings {
  // Only these original Reanimated extension endpoints can explicitly be
  // unsupported. The app's real KeyboardController and RNGH are separate.
  ReanimatedCapabilityMode sensors = ReanimatedCapabilityMode::Unspecified;
  ReanimatedCapabilityMode animatedKeyboard = ReanimatedCapabilityMode::Unspecified;
  ReanimatedCapabilityMode cssPseudoSelectors = ReanimatedCapabilityMode::Unspecified;
  reanimated::IsSensorAvailableFunction isSensorAvailable;
  reanimated::RegisterSensorFunction registerSensor;
  reanimated::UnregisterSensorFunction unregisterSensor;
  reanimated::SetGestureStateFunction setGestureState;
  reanimated::KeyboardEventSubscribeFunction subscribeKeyboard;
  reanimated::KeyboardEventUnsubscribeFunction unsubscribeKeyboard;
  reanimated::PlatformAttachPseudoSelectorFunction attachPseudo;
  reanimated::PlatformDetachPseudoSelectorFunction detachPseudo;
  reanimated::ObtainMountedViewPropsFunction mountedViewProps;
  std::function<void()> deactivate;
};
using AcquireOriginalReanimated048Platform =
    std::function<std::optional<OriginalReanimated048PlatformBindings>(
        const rnoh::RNInstance::SafeWeak&,
        const std::shared_ptr<rnoh::TaskExecutor>&,
        const std::shared_ptr<facebook::react::Scheduler>&)>;

// This package has exactly the original ReanimatedModule leaf. The caller
// must supply real same-owner capabilities and choose this package only for
// the original app. Empty capability factory is a hard registration error.
[[nodiscard]] std::shared_ptr<rnoh::Package> makeOriginalReanimated048Package(
    rnoh::Package::Context ctx, AcquireOriginalReanimated048Platform acquire);

} // namespace t3::harmony::original
