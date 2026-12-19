#pragma once
#include <string_view>
namespace t3::harmony {
inline constexpr char kV5HeaderConfig[] = "RNSStackHeaderConfigIOS";
inline constexpr char kV5HeaderItem[] = "RNSStackHeaderItemIOS";
inline constexpr char kV5HeaderSpacer[] = "RNSStackHeaderItemSpacerIOS";
inline bool isScopedV5HeaderPress(std::string_view type, std::string_view event) {
  return type == kV5HeaderItem && event == "headerItemPress";
}
inline bool isScopedV5HeaderMenuItemPress(std::string_view type, std::string_view event) {
  return type == kV5HeaderConfig && event == "menuItemPress";
}
inline bool isScopedV5HeaderMenuSelectionChange(std::string_view type, std::string_view event) {
  return type == kV5HeaderConfig && event == "menuSelectionChange";
}
}  // namespace t3::harmony
