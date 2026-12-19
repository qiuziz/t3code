"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _orig = require("../../../apps/mobile/src/features/settings/components/SettingsSection.tsx");
var _row = require("../../../apps/mobile/src/features/settings/components/SettingsRow.tsx");

exports.SettingsSidebarContext = _orig.SettingsSidebarContext;

// RNOH 0.88 does not implement AlertManager.alertWithArgs, so RN Alert.alert throws.
// Confirmation is rendered inline with plain SettingsRow / Pressable, no Alert, no Modal.
var CONFIRM_RESET_MS = 5000;

function restartInArkts() {
  try {
    var mod = _rn.TurboModuleRegistry.get("T3HarmonyRendererWorkspace");
    if (mod && typeof mod.restartInArkts === "function") {
      void mod.restartInArkts();
    }
  } catch (_err) {}
}

function SwitchToArktsRow() {
  var state = React.useState(false);
  var confirming = state[0];
  var setConfirming = state[1];
  var timerRef = React.useRef(null);
  var colorScheme = _rn.Appearance && typeof _rn.Appearance.getColorScheme === "function"
    ? _rn.Appearance.getColorScheme()
    : "light";
  var isDark = colorScheme === "dark";

  var clearTimer = function () {
    if (timerRef.current) {
      clearTimeout(timerRef.current);
      timerRef.current = null;
    }
  };

  React.useEffect(function () {
    return clearTimer;
  }, []);

  var arm = function () {
    clearTimer();
    setConfirming(true);
    timerRef.current = setTimeout(function () {
      timerRef.current = null;
      setConfirming(false);
    }, CONFIRM_RESET_MS);
  };

  var cancel = function () {
    clearTimer();
    setConfirming(false);
  };

  var confirm = function () {
    clearTimer();
    setConfirming(false);
    restartInArkts();
  };

  if (!confirming) {
    return React.createElement(_row.SettingsRow, {
      icon: "arrow.triangle.2.circlepath",
      label: "Switch to ArkTS and restart",
      onPress: arm
    });
  }

  var accent = "#D9468F";
  var muted = isDark ? "rgba(235, 235, 245, 0.6)" : "rgba(60, 60, 67, 0.6)";
  var buttonBase = {
    flex: 1,
    minHeight: 44,
    borderRadius: 12,
    alignItems: "center",
    justifyContent: "center",
    paddingHorizontal: 12
  };

  return React.createElement(
    _rn.View,
    { key: "__t3_harmony_switch_arkts_confirm" },
    React.createElement(_row.SettingsRow, {
      icon: "arrow.triangle.2.circlepath",
      label: "Switch to ArkTS and restart",
      value: "Tap again to confirm restart",
      valuePosition: "below",
      onPress: confirm
    }),
    React.createElement(
      _rn.View,
      { style: { flexDirection: "row", gap: 12, paddingHorizontal: 16, paddingBottom: 12 } },
      React.createElement(
        _rn.Pressable,
        {
          accessibilityRole: "button",
          accessibilityLabel: "Confirm restart",
          onPress: confirm,
          style: [buttonBase, { backgroundColor: accent }]
        },
        React.createElement(
          _rn.Text,
          { style: { color: "#FFFFFF", fontSize: 16, fontWeight: "600" } },
          "Confirm restart"
        )
      ),
      React.createElement(
        _rn.Pressable,
        {
          accessibilityRole: "button",
          accessibilityLabel: "Cancel",
          onPress: cancel,
          style: [buttonBase, { backgroundColor: isDark ? "rgba(255, 255, 255, 0.10)" : "rgba(60, 60, 67, 0.08)" }]
        },
        React.createElement(
          _rn.Text,
          { style: { color: muted, fontSize: 16, fontWeight: "500" } },
          "Cancel"
        )
      )
    )
  );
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
    React.createElement(SwitchToArktsRow, { key: "__t3_harmony_switch_arkts" })
  );

  return React.createElement(React.Fragment, null, mainSection, arktsSection);
}

exports.SettingsSection = SettingsSection;
