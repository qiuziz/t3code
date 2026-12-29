"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

var React = require("react");
var StyleSheetRaw = require("react-native/Libraries/StyleSheet/StyleSheet");
var StyleSheet = StyleSheetRaw && StyleSheetRaw.default ? StyleSheetRaw.default : StyleSheetRaw;
var SwitchNativeRaw = require("react-native/Libraries/Components/Switch/SwitchNativeComponent");
var SwitchNativeComponent =
  SwitchNativeRaw && SwitchNativeRaw.default ? SwitchNativeRaw.default : SwitchNativeRaw;

// iOS UISwitch has intrinsicContentSize 51x31pt via RCTSwitchShadowNode.
// RNOH SwitchShadowNode is a ConcreteViewShadowNode with no measureContent(),
// so without explicit 51x31 dimensions Yoga lays out <Switch> at 0x0.
var DEFAULT_SWITCH_STYLE = {
  width: 51,
  height: 31,
  minWidth: 51,
  minHeight: 31,
  alignSelf: "flex-start",
};

// iOS SET-09 off track is gray; light theme switch-inactive-track #fafafa (generated-uniwind-themes.css:45)
// is painted verbatim by RNOH Toggle, making OFF switches invisible. Map near-white OFF tint to #B8B7BF.
var IOS_OFF_TRACK_GRAY = "#B8B7BF";

function channelToByte(v) {
  return Math.max(0, Math.min(255, Math.round(v)));
}

function parseColorRgb(color) {
  if (typeof color === "number" && isFinite(color)) {
    var u = color >>> 0;
    var a = (u >>> 24) & 255;
    if (a === 0) return null;
    return [(u >>> 16) & 255, (u >>> 8) & 255, u & 255, a / 255];
  }
  if (typeof color !== "string") return null;
  var c = color.trim().toLowerCase();
  var m = /^#([0-9a-f]{3,8})$/.exec(c);
  if (m) {
    var h = m[1];
    if (h.length === 3 || h.length === 4) {
      h = h
        .split("")
        .map(function (ch) {
          return ch + ch;
        })
        .join("");
    }
    if (h.length !== 6 && h.length !== 8) return null;
    var alpha = h.length === 8 ? parseInt(h.slice(6, 8), 16) / 255 : 1;
    return [
      parseInt(h.slice(0, 2), 16),
      parseInt(h.slice(2, 4), 16),
      parseInt(h.slice(4, 6), 16),
      alpha,
    ];
  }
  m = /^rgba?\(([^)]+)\)$/.exec(c);
  if (m) {
    var parts = m[1].split(/[\s,/]+/).filter(Boolean);
    if (parts.length < 3) return null;
    var rgb = parts.slice(0, 3).map(function (p) {
      return p.indexOf("%") >= 0
        ? channelToByte(parseFloat(p) * 2.55)
        : channelToByte(parseFloat(p));
    });
    var al =
      parts.length > 3
        ? parts[3].indexOf("%") >= 0
          ? parseFloat(parts[3]) / 100
          : parseFloat(parts[3])
        : 1;
    return [rgb[0], rgb[1], rgb[2], al];
  }
  return null;
}

function isNearWhiteOffTint(color) {
  var rgba = parseColorRgb(color);
  if (!rgba) return false;
  if (rgba[3] < 0.9) return false;
  return Math.min(rgba[0], rgba[1], rgba[2]) >= 235;
}

function iosLikeOffTrack(color) {
  return isNearWhiteOffTint(color) ? IOS_OFF_TRACK_GRAY : color;
}

var returnsFalse = function () {
  return false;
};
var returnsTrue = function () {
  return true;
};

function T3HarmonySwitch51x31(props) {
  var disabled = props.disabled;
  var ios_backgroundColor = props.ios_backgroundColor;
  var onChange = props.onChange;
  var onValueChange = props.onValueChange;
  var style = props.style;
  var thumbColor = props.thumbColor;
  var trackColor = props.trackColor;
  var value = props.value;

  var isOn = value === true;
  var trackColorForFalse = trackColor && trackColor.false;
  var trackColorForTrue = trackColor && trackColor.true;
  var iosBackground = ios_backgroundColor;
  if (!isOn) {
    trackColorForFalse = iosLikeOffTrack(trackColorForFalse);
    iosBackground = iosLikeOffTrack(iosBackground);
  }

  var handleChange = function (event) {
    if (onChange) onChange(event);
    if (onValueChange) onValueChange(event.nativeEvent.value);
  };

  var composedStyle = StyleSheet.compose(
    DEFAULT_SWITCH_STYLE,
    StyleSheet.compose(
      style,
      iosBackground == null ? null : { backgroundColor: iosBackground, borderRadius: 16 },
    ),
  );

  return React.createElement(
    SwitchNativeComponent,
    Object.assign({}, props, {
      disabled: disabled,
      value: isOn,
      onTintColor: trackColorForTrue,
      tintColor: trackColorForFalse,
      thumbTintColor: thumbColor,
      thumbColor: thumbColor,
      trackColorForTrue: trackColorForTrue,
      trackColorForFalse: trackColorForFalse,
      style: composedStyle,
      accessibilityRole: props.accessibilityRole || "switch",
      onChange: handleChange,
      onResponderTerminationRequest: returnsFalse,
      onStartShouldSetResponder: returnsTrue,
    }),
  );
}

T3HarmonySwitch51x31.displayName = "T3HarmonySwitch51x31";
exports.default = T3HarmonySwitch51x31;
