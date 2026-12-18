#pragma once

#include <functional>
#include <stdexcept>
#include <utility>

namespace t3::harmony::original {

enum class ReanimatedCapabilityMode { Unspecified, Native, Unsupported };
enum class ReanimatedOptionalCapability { Sensors, AnimatedKeyboard, CssPseudoSelectors };

inline const char* originalReanimatedUnsupportedMarker(ReanimatedOptionalCapability capability) {
  switch (capability) {
    case ReanimatedOptionalCapability::Sensors: return "T3OriginalReanimatedUnsupported:sensors";
    case ReanimatedOptionalCapability::AnimatedKeyboard: return "T3OriginalReanimatedUnsupported:animated-keyboard";
    case ReanimatedOptionalCapability::CssPseudoSelectors: return "T3OriginalReanimatedUnsupported:css-pseudo-selectors";
  }
  throw std::invalid_argument("Unknown original Reanimated platform capability");
}

template <class... Fs>
bool agreesWithReanimatedCapabilityMode(ReanimatedCapabilityMode mode, const Fs&... functions) {
  static_assert(sizeof...(Fs) > 0);
  switch (mode) {
    case ReanimatedCapabilityMode::Native: return (static_cast<bool>(functions) && ...);
    case ReanimatedCapabilityMode::Unsupported: return (!static_cast<bool>(functions) && ...);
    case ReanimatedCapabilityMode::Unspecified: return false;
  }
  return false;
}

using ReanimatedOptionalCapabilityAudit = std::function<void(ReanimatedOptionalCapability)>;

// Unsupported is a positive declaration of absence, never an automatic fallback
// for an omitted/miswired native function. Any call reports and fails synchronously.
template <class R, class... A>
std::function<R(A...)> bindOriginalReanimatedOptionalCapability(
    ReanimatedCapabilityMode mode, ReanimatedOptionalCapability capability,
    std::function<R(A...)> native, const ReanimatedOptionalCapabilityAudit& audit) {
  if (!agreesWithReanimatedCapabilityMode(mode, native))
    throw std::invalid_argument("Inconsistent original Reanimated platform capability declaration");
  if (mode == ReanimatedCapabilityMode::Native) return native;
  const auto marker = originalReanimatedUnsupportedMarker(capability);
  return [capability, marker, audit](A...) -> R {
    if (audit) {
      try {
        audit(capability);
      } catch (...) {
        // Diagnostic failure must not convert unsupported into success.
      }
    }
    throw std::runtime_error(marker);
  };
}

} // namespace t3::harmony::original
