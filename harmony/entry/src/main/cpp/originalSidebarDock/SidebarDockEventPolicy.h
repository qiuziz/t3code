#pragma once
#include <string_view>

namespace t3::harmony {
inline constexpr char kSidebarView[] = "ViewManagerAdapter_T3NativeControls_SidebarTabBar";
enum class SidebarEvent { none, select, compose };

inline SidebarEvent sidebarEvent(std::string_view nativeName, std::string_view event) {
  if (nativeName != kSidebarView) return SidebarEvent::none;
  if (event == "selectionChange") return SidebarEvent::select;
  if (event == "compose") return SidebarEvent::compose;
  return SidebarEvent::none;
}
inline bool validSidebarTab(std::string_view value) {
  return value == "threads" || value == "pullRequests" || value == "issues" ||
      value == "workflows" || value == "usage" || value == "settings";
}
}  // namespace t3::harmony
