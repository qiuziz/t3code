#pragma once
#include <cmath>
#include <cstdint>
#include <string_view>

namespace t3::harmony {
inline constexpr char kLegacyEnvelopeHost[] = "RNSScreenStack";
inline constexpr char kLegacyEnvelopeScreen[] = "RNSScreen";
inline constexpr char kLegacyEnvelopeHeader[] = "RNSScreenStackHeaderConfig";
inline constexpr char kLegacyEnvelopeHeaderSubview[] = "RNSScreenStackHeaderSubview";

enum class LegacyEnvelopeEvent {
  none, willAppear, appear, willDisappear, disappear, headerBack, headerHeight, finish,
};

inline LegacyEnvelopeEvent envelopeEvent(std::string_view component, std::string_view name) {
  if (component == kLegacyEnvelopeHost)
    return name == "finishTransitioning" ? LegacyEnvelopeEvent::finish : LegacyEnvelopeEvent::none;
  if (component != kLegacyEnvelopeScreen) return LegacyEnvelopeEvent::none;
  if (name == "willAppear") return LegacyEnvelopeEvent::willAppear;
  if (name == "appear") return LegacyEnvelopeEvent::appear;
  if (name == "willDisappear") return LegacyEnvelopeEvent::willDisappear;
  if (name == "disappear") return LegacyEnvelopeEvent::disappear;
  if (name == "headerBackButtonClicked") return LegacyEnvelopeEvent::headerBack;
  if (name == "headerHeightChange") return LegacyEnvelopeEvent::headerHeight;
  return LegacyEnvelopeEvent::none;
}
inline bool validLegacyHeaderHeight(double height) {
  return std::isfinite(height) && height >= 0 && height <= 512;
}
inline bool validLegacyBodyMeasure(double width, double height, double sequence) {
  auto vp = [](double v) { return std::isfinite(v) && v > 0 && v <= 32768; };
  return vp(width) && vp(height) && std::isfinite(sequence) &&
      sequence >= 1 && sequence <= UINT32_MAX && std::floor(sequence) == sequence;
}
}  // namespace t3::harmony
