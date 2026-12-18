#pragma once
#include <string_view>

namespace t3::harmony {
inline constexpr char kOriginalTabsHost[] = "RNSTabsHostIOS";
inline constexpr char kOriginalTabsScreen[] = "RNSTabsScreenIOS";

enum class WorkspaceTabEvent { none, selected, rejected, prevented, more, willAppear, didAppear, willDisappear, didDisappear };

constexpr WorkspaceTabEvent workspaceTabEventFor(std::string_view component, std::string_view name) {
  if (component == kOriginalTabsHost) {
    if (name == "tabSelected") return WorkspaceTabEvent::selected;
    if (name == "tabSelectionRejected") return WorkspaceTabEvent::rejected;
    if (name == "tabSelectionPrevented") return WorkspaceTabEvent::prevented;
    if (name == "moreTabSelected") return WorkspaceTabEvent::more;
  }
  if (component == kOriginalTabsScreen) {
    if (name == "willAppear") return WorkspaceTabEvent::willAppear;
    if (name == "didAppear") return WorkspaceTabEvent::didAppear;
    if (name == "willDisappear") return WorkspaceTabEvent::willDisappear;
    if (name == "didDisappear") return WorkspaceTabEvent::didDisappear;
  }
  return WorkspaceTabEvent::none;
}

constexpr bool workspaceTabHostEvent(WorkspaceTabEvent e) {
  return e == WorkspaceTabEvent::selected || e == WorkspaceTabEvent::rejected ||
    e == WorkspaceTabEvent::prevented || e == WorkspaceTabEvent::more;
}
}
