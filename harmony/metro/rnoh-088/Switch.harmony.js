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

  var trackColorForFalse = trackColor && trackColor.false;
  var trackColorForTrue = trackColor && trackColor.true;

  var handleChange = function (event) {
    if (onChange) onChange(event);
    if (onValueChange) onValueChange(event.nativeEvent.value);
  };

  var composedStyle = StyleSheet.compose(
    DEFAULT_SWITCH_STYLE,
    StyleSheet.compose(
      style,
      ios_backgroundColor == null
        ? null
        : { backgroundColor: ios_backgroundColor, borderRadius: 16 },
    ),
  );

  return React.createElement(
    SwitchNativeComponent,
    Object.assign({}, props, {
      disabled: disabled,
      value: value === true,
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
