"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _orig = require("../../../apps/mobile/src/features/settings/components/SettingsSection.tsx");
var _row = require("../../../apps/mobile/src/features/settings/components/SettingsRow.tsx");

exports.SettingsSidebarContext = _orig.SettingsSidebarContext;

// RNOH 0.88 does not implement AlertManager.alertWithArgs, so RN Alert.alert throws.
// Confirmation is rendered inline with plain SettingsRow / Pressable, no Alert, no Modal.
// The confirm buttons are rendered ABOVE the row: the row is the last item of the Settings
// list and sits right above the floating bottom tab bar, so anything appended below it lands
// behind the tab bar (0.2.10 QA: Confirm restart y=2427..2570 vs tab bar y=2444..2610).
var CONFIRM_RESET_MS = 9000;
// Room below the HarmonyOS Renderer section so the row can be scrolled clear of the
// floating bottom tab bar (54vp bar + system gesture inset) on compact single-screen layouts.
var BOTTOM_TAB_CLEARANCE = 120;

function resolveRendererWorkspace() {
  var candidates = [];
  try {
    if (_rn.TurboModuleRegistry && typeof _rn.TurboModuleRegistry.get === "function") {
      candidates.push(function () { return _rn.TurboModuleRegistry.get("T3HarmonyRendererWorkspace"); });
    }
  } catch (_e0) {}
  candidates.push(function () { return _rn.NativeModules && _rn.NativeModules.T3HarmonyRendererWorkspace; });
  candidates.push(function () {
    var shared = globalThis.__t3HarmonyOriginalWorkspaceNative;
    return typeof shared === "function" ? shared() : shared;
  });
  candidates.push(function () {
    return typeof globalThis.__turboModuleProxy === "function"
      ? globalThis.__turboModuleProxy("T3HarmonyRendererWorkspace")
      : null;
  });
  for (var i = 0; i < candidates.length; i++) {
    try {
      var mod = candidates[i]();
      if (mod && typeof mod.restartInArkts === "function") return mod;
    } catch (_err) {}
  }
  return null;
}

// Same native call as the 0.2.8 row (cedd64c5eb), which restarted into ArkTS on a single tap.
function restartInArkts() {
  var mod = resolveRendererWorkspace();
  if (!mod) return;
  try {
    void mod.restartInArkts();
  } catch (_err) {}
}

function SwitchToArktsRow() {
  var state = React.useState(false);
  var confirming = state[0];
  var setConfirming = state[1];
  // Ref mirrors the confirm state synchronously so the row press never reads a stale closure.
  var confirmingRef = React.useRef(false);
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

  var setConfirmState = function (next) {
    confirmingRef.current = next;
    setConfirming(next);
  };

  React.useEffect(function () {
    return clearTimer;
  }, []);

  var arm = function () {
    clearTimer();
    setConfirmState(true);
    timerRef.current = setTimeout(function () {
      timerRef.current = null;
      setConfirmState(false);
    }, CONFIRM_RESET_MS);
  };

  var cancel = function () {
    clearTimer();
    setConfirmState(false);
  };

  var confirm = function () {
    clearTimer();
    setConfirmState(false);
    restartInArkts();
  };

  // First tap on the row arms; a second tap on the row itself restarts.
  var onRowPress = function () {
    if (confirmingRef.current) {
      confirm();
    } else {
      arm();
    }
  };

  var row = React.createElement(_row.SettingsRow, {
    key: "__t3_harmony_switch_arkts_row",
    icon: "arrow.triangle.2.circlepath",
    label: "Switch to ArkTS and restart",
    value: confirming ? "Tap again to confirm restart" : undefined,
    valuePosition: confirming ? "below" : undefined,
    onPress: onRowPress
  });

  if (!confirming) {
    return row;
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
    React.createElement(
      _rn.View,
      { style: { flexDirection: "row", gap: 12, paddingHorizontal: 16, paddingTop: 12, paddingBottom: 12 } },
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
    ),
    row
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

  if (sidebar) {
    return React.createElement(React.Fragment, null, mainSection, arktsSection);
  }

  return React.createElement(
    React.Fragment,
    null,
    mainSection,
    arktsSection,
    React.createElement(_rn.View, {
      key: "__t3_harmony_renderer_bottom_clearance",
      pointerEvents: "none",
      style: { height: BOTTOM_TAB_CLEARANCE }
    })
  );
}

exports.SettingsSection = SettingsSection;
