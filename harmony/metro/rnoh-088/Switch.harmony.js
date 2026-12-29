"use strict";
const React = require("react");
const OriginalSwitchModule = require("react-native/Libraries/Components/Switch/Switch");
const OriginalSwitch = OriginalSwitchModule.default || OriginalSwitchModule;

// iOS UISwitch has intrinsicContentSize 51x31pt via RCTSwitchShadowNode.
// RNOH SwitchShadowNode is a plain ConcreteViewShadowNode with no measureContent(),
// so without explicit dimensions Yoga lays out <Switch> at 0x0.
const DEFAULT_SWITCH_STYLE = { width: 51, height: 31, minWidth: 51, minHeight: 31 };

const HarmonySwitch = React.forwardRef(function HarmonySwitch(props, ref) {
  return React.createElement(
    OriginalSwitch,
    Object.assign({}, props, {
      ref: ref,
      style: [DEFAULT_SWITCH_STYLE, props.style],
    }),
  );
});

HarmonySwitch.displayName = "T3HarmonySwitch51x31";

module.exports = HarmonySwitch;
module.exports.default = HarmonySwitch;
