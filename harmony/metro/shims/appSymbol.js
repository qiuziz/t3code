"use strict";
// Harmony shim for apps/mobile/src/components/ui/AppSymbol.tsx.
// On iOS, "arrow.triangle.branch" (and the other git marks) are drawn with Tabler
// react-native-svg icons. The native RNSVG renderer paints nothing on HarmonyOS, so
// e.g. Settings "Source control & issues" showed a blank icon slot. Route every name
// through the native expo-symbols SymbolView (ArkUI SymbolGlyph via OriginalSymbolMap).
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _expoSymbols = require("expo-symbols");
var _uniwind = require("uniwind");

function AppSymbolView(props) {
  var name = props.name && typeof props.name === "object" ? props.name.ios : props.name;
  return React.createElement(_expoSymbols.SymbolView, Object.assign({}, props, { name: name }));
}

exports.SymbolView = _uniwind.withUniwind(AppSymbolView);
