"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const noopObj = new Proxy({}, {
  get(_t, p) {
    if (p === "then") return undefined;
    return function () { return undefined; };
  }
});
exports.NitroModules = {
  hasHybridObject() { return false; },
  createHybridObject() { return noopObj; },
  hasNativeState() { return false; },
  box(v) { return v; },
  unbox(v) { return v; },
};
exports.getHostComponent = function getHostComponent() {
  return function NitroNoopView() { return null; };
};
exports.callback = function callback(fn) { return fn; };
