"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _orig = require("../../../apps/mobile/src/features/settings/components/SettingsSection.tsx");
var _row = require("../../../apps/mobile/src/features/settings/components/SettingsRow.tsx");

exports.SettingsSidebarContext = _orig.SettingsSidebarContext;

function triggerSwitchToArkts() {
  var doRestart = function () {
    try {
      var mod = _rn.TurboModuleRegistry.get("T3HarmonyRendererWorkspace");
      if (mod && typeof mod.restartInArkts === "function") {
        void mod.restartInArkts();
      }
    } catch (_err) {}
  };
  if (_rn.Alert && typeof _rn.Alert.alert === "function") {
    _rn.Alert.alert(
      "Switch to ArkTS",
      "The app will restart in ArkTS native mode.",
      [
        { text: "Cancel", style: "cancel" },
        { text: "Restart", style: "destructive", onPress: doRestart }
      ]
    );
  } else {
    doRestart();
  }
}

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
  var hasSwitch = false;
  for (var i = 0; i < kids.length; i++) {
    var k = kids[i];
    if (k && k.props) {
      if (k.props.target === "SettingsAbout" || k.props.target === "SettingsArchive") {
        isBottomSection = true;
      }
      if (k.props.label === "Switch to ArkTS and restart") {
        hasSwitch = true;
      }
    }
  }

  var renderedChildren = sidebar ? kids : withRowDividers(kids, isDark);
  var mainSection = React.createElement(
    _orig.SettingsSection,
    Object.assign({}, props, { children: renderedChildren })
  );

  if (!isBottomSection || hasSwitch) {
    return mainSection;
  }

  var arktsSection = React.createElement(
    _orig.SettingsSection,
    { key: "__t3_harmony_renderer_section", title: "HarmonyOS Renderer" },
    React.createElement(_row.SettingsRow, {
      key: "__t3_harmony_switch_arkts",
      icon: "arrow.triangle.2.circlepath",
      label: "Switch to ArkTS and restart",
      onPress: triggerSwitchToArkts
    })
  );

  return React.createElement(React.Fragment, null, mainSection, arktsSection);
}

exports.SettingsSection = SettingsSection;
