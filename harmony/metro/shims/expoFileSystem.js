/* oxlint-disable react/no-this-in-sfc -- ES5 constructor functions with prototype methods */
// Extracted clean Harmony source module (compiled by Metro)
"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
Object.defineProperty(exports, "default", {
  enumerable: true,
  get: function () {
    return _default;
  },
});
function getNativeFs() {
  try {
    var rn = require("react-native");
    return rn && rn.TurboModuleRegistry ? rn.TurboModuleRegistry.get("ExpoFileSystem") : null;
  } catch (_e) {
    return null;
  }
}
function joinUri(args) {
  var parts = [];
  for (var i = 0; i < args.length; i++) {
    var a = args[i];
    if (a == null) continue;
    var s = typeof a === "string" ? a : typeof a.uri === "string" ? a.uri : String(a);
    if (!s) continue;
    if (parts.length === 0) parts.push(s.replace(/\/+$/, ""));
    else parts.push(s.replace(/^\/+|\/+$/g, ""));
  }
  return parts.join("/");
}
function parentUriOf(uri) {
  var s = String(uri || "").replace(/\/+$/, "");
  var idx = s.lastIndexOf("/");
  return idx > 7 ? s.slice(0, idx) : "";
}
function decodeBase64ToBytes(b64) {
  var bin = typeof global.atob === "function" ? global.atob(b64) : "";
  var out = new Uint8Array(bin.length);
  for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
function encodeBytesToBase64(bytes) {
  var chars = [];
  for (var i = 0; i < bytes.length; i++) chars.push(String.fromCharCode(bytes[i]));
  return typeof global.btoa === "function" ? global.btoa(chars.join("")) : "";
}
function HarmonyFile() {
  this.uri = joinUri(arguments);
}
Object.defineProperties(HarmonyFile.prototype, {
  exists: {
    get: function () {
      var n = getNativeFs();
      return n ? !!n.existsSync(this.uri) : false;
    },
  },
  size: {
    get: function () {
      var n = getNativeFs();
      if (!n) return null;
      var s = n.sizeSync(this.uri);
      return s >= 0 ? s : null;
    },
  },
});
HarmonyFile.prototype.validatePath = function () {
  if (typeof this.uri !== "string" || this.uri.length === 0) {
    throw new Error("Invalid file URI");
  }
};
HarmonyFile.prototype.create = function (options) {
  var n = getNativeFs();
  if (!n) throw new Error("ExpoFileSystem unavailable");
  if (options && options.intermediates) {
    var parent = parentUriOf(this.uri);
    if (parent) n.mkdirSync(parent, true);
  }
  if ((options && options.overwrite) || !n.existsSync(this.uri)) {
    if (!n.writeSync(this.uri, "", "utf8")) {
      throw new Error("Failed to create file " + this.uri);
    }
  }
};
HarmonyFile.prototype.write = function (content, options) {
  var n = getNativeFs();
  if (!n) throw new Error("ExpoFileSystem unavailable");
  var payload;
  var encoding = options && options.encoding === "base64" ? "base64" : "utf8";
  if (typeof content === "string") {
    payload = content;
  } else if (content instanceof Uint8Array) {
    payload = encodeBytesToBase64(content);
    encoding = "base64";
  } else if (ArrayBuffer.isView(content)) {
    payload = encodeBytesToBase64(
      new Uint8Array(content.buffer, content.byteOffset, content.byteLength),
    );
    encoding = "base64";
  } else if (content instanceof ArrayBuffer) {
    payload = encodeBytesToBase64(new Uint8Array(content));
    encoding = "base64";
  } else {
    payload = String(content == null ? "" : content);
  }
  if (!n.writeSync(this.uri, payload, encoding)) {
    throw new Error("Failed to write file " + this.uri);
  }
};
HarmonyFile.prototype.writeSync = HarmonyFile.prototype.write;
HarmonyFile.prototype.copy = function (destination) {
  var n = getNativeFs();
  var destUri =
    typeof destination === "string"
      ? destination
      : destination && destination.uri
        ? destination.uri
        : "";
  if (!n || !n.copySync(this.uri, destUri)) throw new Error("Failed to copy file to " + destUri);
};
HarmonyFile.prototype.copySync = HarmonyFile.prototype.copy;
HarmonyFile.prototype.moveSync = function (destination, options) {
  var n = getNativeFs();
  var destUri =
    typeof destination === "string"
      ? destination
      : destination && destination.uri
        ? destination.uri
        : "";
  if (!n || !destUri || !n.moveSync(this.uri, destUri, !!(options && options.overwrite))) {
    throw new Error("Failed to move file to " + destUri);
  }
  this.uri = destUri;
};
HarmonyFile.prototype.move = HarmonyFile.prototype.moveSync;
HarmonyFile.prototype.rename = function (newName) {
  var parent = parentUriOf(this.uri);
  var destUri = joinUri([parent, newName]);
  this.moveSync(destUri, { overwrite: true });
};
HarmonyFile.prototype.delete = function () {
  var n = getNativeFs();
  if (n) n.deleteSync(this.uri);
};
HarmonyFile.prototype.base64Sync = function () {
  var n = getNativeFs();
  if (!n) throw new Error("ExpoFileSystem unavailable");
  return n.readSync(this.uri, "base64");
};
HarmonyFile.prototype.textSync = function () {
  var n = getNativeFs();
  if (!n) throw new Error("ExpoFileSystem unavailable");
  return n.readSync(this.uri, "utf8");
};
HarmonyFile.prototype.bytesSync = function () {
  return decodeBase64ToBytes(this.base64Sync());
};
HarmonyFile.prototype.base64 = function () {
  var n = getNativeFs();
  if (!n) return Promise.reject(new Error("ExpoFileSystem unavailable"));
  return n.readAsStringAsync(this.uri, "base64");
};
HarmonyFile.prototype.text = function () {
  var n = getNativeFs();
  if (!n) return Promise.reject(new Error("ExpoFileSystem unavailable"));
  return n.readAsStringAsync(this.uri, "utf8");
};
HarmonyFile.prototype.bytes = function () {
  return this.base64().then(function (b64) {
    return decodeBase64ToBytes(b64);
  });
};
HarmonyFile.prototype.info = function () {
  var n = getNativeFs();
  return n
    ? n.getInfoAsync(this.uri)
    : Promise.resolve({ exists: false, isDirectory: false, size: 0, uri: this.uri });
};
HarmonyFile.prototype.canPreview = function () {
  return Promise.resolve(false);
};
HarmonyFile.prototype.preview = function () {
  return Promise.reject(new Error("E_T3_HARMONY_PREVIEW_UNAVAILABLE"));
};
function HarmonyDirectory() {
  this.uri = joinUri(arguments);
}
Object.defineProperties(HarmonyDirectory.prototype, {
  exists: {
    get: function () {
      var n = getNativeFs();
      return n ? !!n.existsSync(this.uri) : false;
    },
  },
});
HarmonyDirectory.prototype.validatePath = function () {
  if (typeof this.uri !== "string" || this.uri.length === 0) {
    throw new Error("Invalid directory URI");
  }
};
HarmonyDirectory.prototype.create = function (options) {
  var n = getNativeFs();
  if (!n) throw new Error("ExpoFileSystem unavailable");
  if (options && options.idempotent && n.existsSync(this.uri)) {
    return;
  }
  if (!n.mkdirSync(this.uri, !!(options && options.intermediates))) {
    throw new Error("Failed to create directory " + this.uri);
  }
};
HarmonyDirectory.prototype.listAsRecords = function () {
  var n = getNativeFs();
  if (!n) return [];
  try {
    var parsed = JSON.parse(n.listSync(this.uri) || "[]");
    return Array.isArray(parsed) ? parsed : [];
  } catch (_e) {
    return [];
  }
};
HarmonyDirectory.prototype.createFile = function (name) {
  var f = new HarmonyFile(this.uri, name);
  f.create({ intermediates: true, overwrite: false });
  return f;
};
HarmonyDirectory.prototype.createDirectory = function (name) {
  var d = new HarmonyDirectory(this.uri, name);
  d.create({ intermediates: true, idempotent: true });
  return d;
};
HarmonyDirectory.prototype.moveSync = function (destination, options) {
  var n = getNativeFs();
  var destUri =
    typeof destination === "string"
      ? destination
      : destination && destination.uri
        ? destination.uri
        : "";
  if (!n || !destUri || !n.moveSync(this.uri, destUri, !!(options && options.overwrite))) {
    throw new Error("Failed to move directory to " + destUri);
  }
  this.uri = destUri;
};
HarmonyDirectory.prototype.move = HarmonyDirectory.prototype.moveSync;
HarmonyDirectory.prototype.rename = function (newName) {
  var parent = parentUriOf(this.uri);
  var destUri = joinUri([parent, newName]);
  this.moveSync(destUri, { overwrite: true });
};
HarmonyDirectory.prototype.delete = function () {
  var n = getNativeFs();
  if (n) n.deleteSync(this.uri);
};
function NoTask() {
  throw new Error("E_T3_HARMONY_FS_TASK_UNAVAILABLE");
}
var _default = Object.freeze({
  FileSystemFile: HarmonyFile,
  FileSystemDirectory: HarmonyDirectory,
  FileSystemUploadTask: NoTask,
  FileSystemDownloadTask: NoTask,
  FileSystemWatcher: NoTask,
  get cacheDirectory() {
    var n = getNativeFs();
    return n ? n.getConstants().cacheDirectory : "";
  },
  get documentDirectory() {
    var n = getNativeFs();
    return n ? n.getConstants().documentDirectory : "";
  },
  get bundleDirectory() {
    return "";
  },
  get appleSharedContainers() {
    return {};
  },
  get totalDiskSpace() {
    return 0;
  },
  get availableDiskSpace() {
    return 0;
  },
  info: function (uri) {
    var n = getNativeFs();
    return n
      ? { exists: !!n.existsSync(uri), isDirectory: !!n.isDirectorySync(uri) }
      : { exists: false, isDirectory: false };
  },
  addListener: function () {
    return { remove: function () {} };
  },
  cancelDownloadAsync: function () {
    return Promise.resolve();
  },
  downloadFileAsync: function () {
    return Promise.reject(new Error("E_T3_HARMONY_DOWNLOAD_UNAVAILABLE"));
  },
  pickDirectoryAsync: function () {
    return Promise.reject(new Error("E_T3_HARMONY_PICK_DIR_UNAVAILABLE"));
  },
  pickFileAsync: function () {
    return Promise.reject(new Error("E_T3_HARMONY_PICK_FILE_UNAVAILABLE"));
  },
  canPreview: function () {
    return Promise.resolve(false);
  },
  preview: function () {
    return Promise.resolve();
  },
});
