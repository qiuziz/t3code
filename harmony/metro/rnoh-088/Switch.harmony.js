"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

const React = require("react");
const OriginalSwitchModule = require("react-native/Libraries/Components/Switch/Switch");
const OriginalSwitch =
  OriginalSwitchModule && typeof OriginalSwitchModule.default === "function"
    ? OriginalSwitchModule.default
    : OriginalSwitchModule;

// iOS UISwitch has intrinsicContentSize 51x31pt via RCTSwitchShadowNode.
// RNOH SwitchShadowNode is a plain ConcreteViewShadowNode with no measureContent(),
// so without explicit dimensions Yoga lays out <Switch> at 0x0.
const DEFAULT_SWITCH_STYLE = { width: 51, height: 31, minWidth: 51, minHeight: 31 };

function T3HarmonySwitch51x31(props) {
  return React.createElement(
    OriginalSwitch,
    Object.assign({}, props, {
      style: [DEFAULT_SWITCH_STYLE, props && props.style],
    }),
  );
}

T3HarmonySwitch51x31.displayName = "T3HarmonySwitch51x31";

exports.default = T3HarmonySwitch51x31;
