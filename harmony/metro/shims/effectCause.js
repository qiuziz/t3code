"use strict";
const realCause = require("effect/Cause");
function normalizeError(val) {
  if (val instanceof Error && typeof val.message !== "string") {
    const fallback = typeof val._tag === "string" ? val._tag : (typeof val.name === "string" ? val.name : "");
    try {
      Object.defineProperty(val, "message", { value: fallback, configurable: true, writable: true, enumerable: false });
    } catch {}
  }
  return val;
}
const wrapped = Object.create(Object.getPrototypeOf(realCause));
for (const key of Object.keys(realCause)) {
  const desc = Object.getOwnPropertyDescriptor(realCause, key);
  if (key === "squash") {
    wrapped.squash = function squash(cause) { return normalizeError(realCause.squash(cause)); };
  } else if (desc) {
    Object.defineProperty(wrapped, key, desc);
  }
}
if (typeof wrapped.squash !== "function") {
  wrapped.squash = function squash(cause) { return normalizeError(realCause.squash(cause)); };
}
module.exports = wrapped;
