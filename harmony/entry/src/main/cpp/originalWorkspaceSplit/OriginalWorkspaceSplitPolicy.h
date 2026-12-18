#pragma once
#include <string_view>
#include <cmath>
#include <limits>

namespace t3::harmony {
inline constexpr char kOriginalSplitHost[] = "RNSSplitHost";
inline constexpr char kOriginalSplitScreen[] = "RNSSplitScreen";

enum class SplitEvent { none, collapse, displayWillChange, expand, inspectorHide, willAppear, didAppear, willDisappear, didDisappear };
constexpr SplitEvent splitEventFor(std::string_view component, std::string_view event) {
  if (component == kOriginalSplitHost) {
    if (event == "collapse") return SplitEvent::collapse;
    if (event == "displayModeWillChange") return SplitEvent::displayWillChange;
    if (event == "expand") return SplitEvent::expand;
    if (event == "inspectorHide") return SplitEvent::inspectorHide;
  }
  if (component == kOriginalSplitScreen) {
    if (event == "willAppear") return SplitEvent::willAppear;
    if (event == "didAppear") return SplitEvent::didAppear;
    if (event == "willDisappear") return SplitEvent::willDisappear;
    if (event == "didDisappear") return SplitEvent::didDisappear;
  }
  return SplitEvent::none;
}

constexpr bool supportedSplitDisplayMode(std::string_view value) {
  return value == "secondaryOnly" || value == "oneBesideSecondary" || value == "oneOverSecondary";
}

inline bool validNativeColumnMeasure(double width, double height, double sequence) {
  return std::isfinite(width) && std::isfinite(height) &&
      width > 0 && height > 0 &&
      width <= std::numeric_limits<float>::max() && height <= std::numeric_limits<float>::max() &&
      std::isfinite(sequence) && sequence > 0 && sequence <= 2147483647.0 && std::floor(sequence) == sequence;
}
}
