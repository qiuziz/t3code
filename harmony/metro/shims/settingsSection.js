"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _orig = require("../../../apps/mobile/src/features/settings/components/SettingsSection.tsx");
var _row = require("../../../apps/mobile/src/features/settings/components/SettingsRow.tsx");

exports.SettingsSidebarContext = _orig.SettingsSidebarContext;

function SettingsSection(props) {
  var kids = React.Children.toArray(props.children);
  var hasAppearance = false;
  var hasSwitch = false;
  for (var i = 0; i < kids.length; i++) {
    var k = kids[i];
    if (k && k.props) {
      if (k.props.target === "SettingsAppearance") hasAppearance = true;
      if (k.props.label === "Switch to ArkTS and restart") hasSwitch = true;
    }
  }
  if (!hasAppearance || hasSwitch) {
    return React.createElement(_orig.SettingsSection, props);
  }
  var next = [];
  for (var j = 0; j < kids.length; j++) {
    var c = kids[j];
    next.push(c);
    if (c && c.props && c.props.target === "SettingsAppearance") {
      next.push(
        React.createElement(_row.SettingsRow, {
          key: "__t3_harmony_switch_arkts",
          icon: "arrow.triangle.2.circlepath",
          label: "Switch to ArkTS and restart",
          onPress: function () {
            try {
              var mod = _rn.TurboModuleRegistry.get("T3HarmonyRendererWorkspace");
              if (mod && typeof mod.restartInArkts === "function") {
                void mod.restartInArkts();
              }
            } catch (_err) {}
          }
        })
      );
    }
  }
  return React.createElement(_orig.SettingsSection, Object.assign({}, props, { children: next }));
}

exports.SettingsSection = SettingsSection;
