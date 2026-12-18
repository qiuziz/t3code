#pragma once

#include "RNOH/RNInstance.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <functional>
#include <memory>
#include <optional>

namespace t3::harmony::rngh3 {

// Native-only with a deliberately narrow peer lifetime. Neither side gets a
// new JS method, a raw runtime pointer, or a reusable numeric environment key.
struct OriginalRNGH35ReanimatedPeer {
  std::function<void(int, int)> stateOnMain;
  std::function<void()> revoke;
};
[[nodiscard]] std::optional<OriginalRNGH35ReanimatedPeer> resolveOriginalRNGH35ReanimatedPeer(
    const rnoh::RNInstance::SafeWeak& nativeOwner,
    const std::shared_ptr<rnoh::TaskExecutor>& nativeExecutor);

} // namespace t3::harmony::rngh3
