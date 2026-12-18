#pragma once
#include <string_view>

namespace t3::harmony {
inline constexpr char kStackHostName[] = "RNSStackHost";
inline constexpr char kStackScreenName[] = "RNSStackScreen";

enum class CompactEvent {
  none, willAppear, didAppear, willDisappear, didDisappear, dismiss, nativeDismissPrevented,
};

// The ArkTS wire event names are not on* or top*. Only this screen type
// owns the six event emitters; the host has no direct events.
constexpr CompactEvent compactEventFor(std::string_view component, std::string_view name) {
  if (component != kStackScreenName) return CompactEvent::none;
  if (name == "willAppear") return CompactEvent::willAppear;
  if (name == "didAppear") return CompactEvent::didAppear;
  if (name == "willDisappear") return CompactEvent::willDisappear;
  if (name == "didDisappear") return CompactEvent::didDisappear;
  if (name == "dismiss") return CompactEvent::dismiss;
  if (name == "nativeDismissPrevented") return CompactEvent::nativeDismissPrevented;
  return CompactEvent::none;
}
}
