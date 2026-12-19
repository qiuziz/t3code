"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _orig = require("../../../apps/mobile/src/features/settings/components/SettingsSection.tsx");

exports.SettingsSidebarContext = _orig.SettingsSidebarContext;

// Pure "Harmony shell + RN": no ArkTS renderer switch entry is injected any more.
// Room below the last Settings section so its final row can be scrolled clear of the
// floating bottom tab bar (54vp bar + system gesture inset) on compact single-screen layouts.
var BOTTOM_TAB_CLEARANCE = 96;

function withRowDividers(kids, isDark) {
  if (!Array.isArray(kids) || kids.length <= 1) return kids;
  var dividerColor = isDark ? "rgba(255, 255, 255, 0.14)" : "rgba(60, 60, 67, 0.16)";
  var out = [];
  for (var i = 0; i < kids.length; i++) {
    out.push(kids[i]);
    if (i < kids.length - 1) {
      out.push(
        React.createElement(_rn.View, {
          key: "__t3_harmony_row_sep_" + i,
          style: {
            height: _rn.StyleSheet.hairlineWidth || 0.5,
            marginLeft: 52,
            backgroundColor: dividerColor
          }
        })
      );
    }
  }
  return out;
}

function SettingsSection(props) {
  var sidebar = React.useContext(_orig.SettingsSidebarContext);
  var colorScheme = _rn.Appearance && typeof _rn.Appearance.getColorScheme === "function"
    ? _rn.Appearance.getColorScheme()
    : "light";
  var isDark = colorScheme === "dark";

  var kids = React.Children.toArray(props.children);
  var isBottomSection = false;
  for (var i = 0; i < kids.length; i++) {
    var k = kids[i];
    if (k && k.props && (k.props.target === "SettingsAbout" || k.props.target === "SettingsArchive")) {
      isBottomSection = true;
    }
  }

  var renderedChildren = sidebar ? kids : withRowDividers(kids, isDark);
  var mainSection = React.createElement(
    _orig.SettingsSection,
    Object.assign({}, props, { children: renderedChildren })
  );

  if (!isBottomSection || sidebar) {
    return mainSection;
  }

  return React.createElement(
    React.Fragment,
    null,
    mainSection,
    React.createElement(_rn.View, {
      key: "__t3_harmony_settings_bottom_clearance",
      pointerEvents: "none",
      style: { height: BOTTOM_TAB_CLEARANCE }
    })
  );
}

exports.SettingsSection = SettingsSection;
