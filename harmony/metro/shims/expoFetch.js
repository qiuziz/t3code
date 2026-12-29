"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

const whatwg = require("whatwg-fetch");

function getHeader(headers, name) {
  if (!headers) return "";
  const lower = name.toLowerCase();
  if (typeof headers.get === "function") {
    return String(headers.get(name) || headers.get(lower) || "");
  }
  if (Array.isArray(headers)) {
    for (let i = 0; i < headers.length; i++) {
      const pair = headers[i];
      if (pair && typeof pair[0] === "string" && pair[0].toLowerCase() === lower) {
        return String(pair[1] || "");
      }
    }
    return "";
  }
  if (typeof headers === "object") {
    for (const key of Object.keys(headers)) {
      if (key.toLowerCase() === lower) return String(headers[key] || "");
    }
  }
  return "";
}

function isTextualContentType(ct) {
  if (!ct) return true;
  const lower = ct.toLowerCase();
  return (
    lower.includes("json") ||
    lower.includes("x-www-form-urlencoded") ||
    lower.includes("text/") ||
    lower.includes("xml") ||
    lower.includes("javascript")
  );
}

function decodeUtf8(view) {
  const bytes =
    view instanceof Uint8Array
      ? view
      : view instanceof ArrayBuffer
        ? new Uint8Array(view)
        : new Uint8Array(view.buffer, view.byteOffset, view.byteLength);
  if (typeof TextDecoder !== "undefined") {
    return new TextDecoder("utf-8").decode(bytes);
  }
  let out = "";
  let i = 0;
  while (i < bytes.length) {
    const c = bytes[i++];
    if (c < 0x80) {
      out += String.fromCharCode(c);
    } else if (c < 0xe0) {
      out += String.fromCharCode(((c & 0x1f) << 6) | (bytes[i++] & 0x3f));
    } else if (c < 0xf0) {
      out += String.fromCharCode(
        ((c & 0x0f) << 12) | ((bytes[i++] & 0x3f) << 6) | (bytes[i++] & 0x3f),
      );
    } else {
      const cp =
        (((c & 0x07) << 18) |
          ((bytes[i++] & 0x3f) << 12) |
          ((bytes[i++] & 0x3f) << 6) |
          (bytes[i++] & 0x3f)) -
        0x10000;
      out += String.fromCharCode(0xd800 | (cp >> 10), 0xdc00 | (cp & 0x3ff));
    }
  }
  return out;
}

function fetch(input, init) {
  let effectiveInit = init;
  if (
    init &&
    init.body != null &&
    (init.body instanceof ArrayBuffer || ArrayBuffer.isView(init.body)) &&
    isTextualContentType(getHeader(init.headers, "content-type"))
  ) {
    effectiveInit = Object.assign({}, init, { body: decodeUtf8(init.body) });
  }
  return whatwg.fetch(input, effectiveInit);
}

exports.fetch = fetch;
exports.default = fetch;
