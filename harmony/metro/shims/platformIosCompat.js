"use strict";

const RN = require("react-native");

function getBasePlatform() {
  return RN && RN.Platform
    ? RN.Platform
    : { OS: "harmony", constants: {}, isPad: false, isTV: false };
}

const PlatformIosCompat = {
  OS: "ios",
  get constants() {
    return getBasePlatform().constants;
  },
  get Version() {
    return getBasePlatform().Version;
  },
  get isPad() {
    return getBasePlatform().isPad;
  },
  get isTV() {
    return getBasePlatform().isTV;
  },
  get isVision() {
    return getBasePlatform().isVision;
  },
  get isTesting() {
    return getBasePlatform().isTesting;
  },
  get isDisableAnimations() {
    return getBasePlatform().isDisableAnimations;
  },
  select(spec) {
    if (!spec || typeof spec !== "object") return undefined;
    if ("harmony" in spec) return spec.harmony;
    if ("ios" in spec) return spec.ios;
    if ("native" in spec) return spec.native;
    return spec.default;
  },
};

module.exports = PlatformIosCompat;
