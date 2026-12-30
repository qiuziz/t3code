#include "OriginalT3BridgeModules088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TurboModule.h"
#include <memory>
#include <string>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;

constexpr const char* kComposerViewPrototypeJs = R"JS(
(function() {
  function dispatchCmd(self, command, args) {
    try {
      var ref = self && typeof self.getNativeRef === "function" ? self.getNativeRef() : null;
      var fabric = globalThis.nativeFabricUIManager;
      if (fabric && typeof fabric.dispatchCommand === "function" && ref) {
        var internal = ref._internalInstanceHandle || ref.__internalInstanceHandle;
        if (internal && internal.stateNode && internal.stateNode.node) {
          fabric.dispatchCommand(internal.stateNode.node, command, args || []);
          return Promise.resolve();
        }
      }
      var tag = self && (self.nativeTag || (ref && ref._nativeTag));
      var uiMgr = globalThis.__turboModuleProxy && globalThis.__turboModuleProxy("UIManager");
      if (uiMgr && typeof uiMgr.dispatchViewManagerCommand === "function" && typeof tag === "number") {
        uiMgr.dispatchViewManagerCommand(tag, command, args || []);
      }
    } catch (_e) {}
    return Promise.resolve();
  }
  return {
    T3ComposerEditor: {
      focus: function() { return dispatchCmd(this, "focus", []); },
      blur: function() { return dispatchCmd(this, "blur", []); },
      setSelection: function(start, end) {
        return dispatchCmd(this, "setSelection", [Number(start) || 0, Number(end) || 0]);
      },
      readState: function() {
        try {
          var ref = this && typeof this.getNativeRef === "function" ? this.getNativeRef() : null;
          var tag = this && (typeof this.nativeTag === "number" ? this.nativeTag : (ref && typeof ref._nativeTag === "number" ? ref._nativeTag : null));
          var mod = globalThis.__turboModuleProxy && globalThis.__turboModuleProxy("T3ComposerEditor");
          if (typeof tag === "number" && mod && typeof mod.readState === "function") {
            return mod.readState(tag);
          }
        } catch (_e) {}
        return Promise.resolve({
          value: "",
          selection: { start: 0, end: 0 },
          eventCount: 0,
          pasteEventCount: 0
        });
      }
    }
  };
})
)JS";

jsi::Value makeResolvedPromise(jsi::Runtime& rt, jsi::Value value) {
  auto promiseCtor = rt.global().getPropertyAsObject(rt, "Promise");
  auto resolveFn = promiseCtor.getPropertyAsFunction(rt, "resolve");
  return resolveFn.callWithThis(rt, promiseCtor, std::move(value));
}

class OriginalT3ComposerEditorModule final : public rnoh::ArkTSTurboModule {
 public:
  explicit OriginalT3ComposerEditorModule(rnoh::ArkTSTurboModule::Context context)
      : ArkTSTurboModule(std::move(context), "T3ComposerEditor") {
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(writeContextClipboard, 2));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(readState, 1));
  }

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (propName.utf8(rt) == "ViewPrototypes") {
      if (!protoCache_ || protoRt_ != &rt) {
        auto fn = rt.evaluateJavaScript(
                        std::make_shared<jsi::StringBuffer>(kComposerViewPrototypeJs),
                        "OriginalT3ComposerEditorProto.js")
                      .asObject(rt)
                      .asFunction(rt);
        protoCache_ = std::make_shared<jsi::Object>(fn.call(rt).asObject(rt));
        protoRt_ = &rt;
      }
      return jsi::Value(rt, *protoCache_);
    }
    return ArkTSTurboModule::get(rt, propName);
  }

 private:
  jsi::Runtime* protoRt_ = nullptr;
  std::shared_ptr<jsi::Object> protoCache_;
};

class OriginalT3NativeControlsModule final : public rnoh::ArkTSTurboModule {
 public:
  explicit OriginalT3NativeControlsModule(rnoh::ArkTSTurboModule::Context context)
      : ArkTSTurboModule(std::move(context), "T3NativeControls") {
    methodMap_.insert(ARK_METHOD_METADATA(is24HourFormat, 0));
    methodMap_.insert(ARK_METHOD_METADATA(isFilePreviewFinished, 1));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(presentVideo, 4));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(presentFile, 5));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(presentFiles, 5));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(updateFile, 3));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(dismissFile, 1));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(shareFileFromSource, 3));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(saveImageToLibrary, 3));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(saveToMediaLibrary, 3));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(hasInstalledWidget, 1));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(compressText, 1));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(decompressText, 1));
    // NATIVE-31 DPoP. iOS T3NativeControlsModule.swift:69-77: generateDpopKey returns 97 bytes,
    // dpopKeyMatches(privateKey, publicKey) returns Bool, signDpop(privateKey, signingInput) returns raw r||s.
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(generateDpopKey, 0));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(dpopKeyMatches, 2));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(signDpop, 2));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(isProtectedDataAvailable, 0));
    methodMap_.insert(ARK_ASYNC_METHOD_METADATA(applyShowcaseOrientation, 1));
    methodMap_.insert(ARK_METHOD_METADATA(getInterfaceOrientation, 0));
  }

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (propName.utf8(rt) == "ViewPrototypes") {
      jsi::Object vp(rt);
      vp.setProperty(rt, "T3NativeControls_LayoutMetrics", jsi::Object(rt));
      vp.setProperty(rt, "T3NativeControls_PresentationSource", jsi::Object(rt));
      vp.setProperty(rt, "T3NativeControls_SegmentedControl", jsi::Object(rt));
      vp.setProperty(rt, "T3NativeControls_FrostedCutout", jsi::Object(rt));
      return vp;
    }
    return ArkTSTurboModule::get(rt, propName);
  }
};

class OriginalT3WebSocketModule final : public rnoh::ArkTSTurboModule {
 public:
  explicit OriginalT3WebSocketModule(rnoh::ArkTSTurboModule::Context context)
      : ArkTSTurboModule(std::move(context), "T3WebSocket") {
    methodMap_.insert(ARK_METHOD_METADATA(connect, 2));
    methodMap_.insert(ARK_METHOD_METADATA(sendText, 2));
    methodMap_.insert(ARK_METHOD_METADATA(sendBinary, 2));
    methodMap_.insert(ARK_METHOD_METADATA(close, 3));
  }
};

class OriginalEmptyExpoModule final : public rnoh::TurboModule {
 public:
  OriginalEmptyExpoModule(rnoh::ArkTSTurboModule::Context context, const std::string& name)
      : TurboModule(std::move(context), name) {}

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (propName.utf8(rt) == "ViewPrototypes") return jsi::Object(rt);
    return TurboModule::get(rt, propName);
  }
};

constexpr const char* kReviewDiffViewPrototypeJs = R"JS(
(function() {
  function dispatchCmd(self, command, args) {
    try {
      var ref = self && typeof self.getNativeRef === "function" ? self.getNativeRef() : null;
      var fabric = globalThis.nativeFabricUIManager;
      if (fabric && typeof fabric.dispatchCommand === "function" && ref) {
        var internal = ref._internalInstanceHandle || ref.__internalInstanceHandle;
        if (internal && internal.stateNode && internal.stateNode.node) {
          fabric.dispatchCommand(internal.stateNode.node, command, args || []);
          return true;
        }
      }
      var tag = self && (self.nativeTag || (ref && ref._nativeTag));
      var uiMgr = globalThis.__turboModuleProxy && globalThis.__turboModuleProxy("UIManager");
      if (uiMgr && typeof uiMgr.dispatchViewManagerCommand === "function" && typeof tag === "number") {
        uiMgr.dispatchViewManagerCommand(tag, command, args || []);
        return true;
      }
    } catch (_e) {}
    return false;
  }
  return {
    T3ReviewDiffSurface: {
      setRowsJson: function(rowsJson, contentResetKey) {
        dispatchCmd(this, "setRowsJson", [String(rowsJson || ""), String(contentResetKey || "")]);
        return Promise.resolve();
      },
      setTokensJson: function(tokensJson) {
        dispatchCmd(this, "setTokensJson", [String(tokensJson || "")]);
        return Promise.resolve();
      },
      setTokensPatchJson: function(tokensPatchJson) {
        dispatchCmd(this, "setTokensPatchJson", [String(tokensPatchJson || "")]);
        return Promise.resolve(true);
      },
      scrollToFile: function(fileId, animated) {
        dispatchCmd(this, "scrollToFile", [String(fileId || ""), animated !== false]);
        return Promise.resolve();
      },
      scrollToTop: function(animated) {
        dispatchCmd(this, "scrollToTop", [animated !== false]);
        return Promise.resolve();
      }
    }
  };
})
)JS";

class OriginalT3ReviewDiffSurfaceModule final : public rnoh::TurboModule {
 public:
  explicit OriginalT3ReviewDiffSurfaceModule(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(std::move(context), "T3ReviewDiffSurface") {}

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (propName.utf8(rt) == "ViewPrototypes") {
      if (!protoCache_ || protoRt_ != &rt) {
        auto fn = rt.evaluateJavaScript(
                        std::make_shared<jsi::StringBuffer>(kReviewDiffViewPrototypeJs),
                        "OriginalT3ReviewDiffSurfaceProto.js")
                      .asObject(rt)
                      .asFunction(rt);
        protoCache_ = std::make_shared<jsi::Object>(fn.call(rt).asObject(rt));
        protoRt_ = &rt;
      }
      return jsi::Value(rt, *protoCache_);
    }
    return TurboModule::get(rt, propName);
  }

 private:
  jsi::Runtime* protoRt_ = nullptr;
  std::shared_ptr<jsi::Object> protoCache_;
};

const char* kTerminalSurfaceViewPrototypeJs = R"JS(
(function() {
  function getNodeTag(self) {
    if (!self) return null;
    if (typeof self.nativeTag === "number") return self.nativeTag;
    if (typeof self._nativeTag === "number") return self._nativeTag;
    if (self.__internalInstanceHandle && typeof self.__internalInstanceHandle.stateNode === "object") {
      var sn = self.__internalInstanceHandle.stateNode;
      if (sn && typeof sn.canonical === "object" && typeof sn.canonical.nativeTag === "number") {
        return sn.canonical.nativeTag;
      }
    }
    return null;
  }
  function dispatchCmd(self, command, args) {
    try {
      var tag = getNodeTag(self);
      var uiMgr = globalThis.nativeFabricUIManager;
      if (tag !== null && uiMgr && typeof uiMgr.dispatchCommand === "function") {
        var node = self.__internalInstanceHandle && self.__internalInstanceHandle.stateNode && self.__internalInstanceHandle.stateNode.node;
        if (node) {
          uiMgr.dispatchCommand(node, command, args || []);
          return true;
        }
      }
      if (tag !== null && uiMgr && typeof uiMgr.dispatchViewManagerCommand === "function") {
        uiMgr.dispatchViewManagerCommand(tag, command, args || []);
        return true;
      }
    } catch (_e) {}
    return false;
  }
  return {
    T3TerminalSurface: {
      writeOutput: function(data, reset) {
        dispatchCmd(this, "writeOutput", [String(data || ""), reset === true]);
        return Promise.resolve();
      },
      resetInput: function() {
        dispatchCmd(this, "resetInput", []);
        return Promise.resolve();
      }
    }
  };
})
)JS";

class OriginalT3TerminalSurfaceModule final : public rnoh::TurboModule {
 public:
  explicit OriginalT3TerminalSurfaceModule(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(std::move(context), "T3TerminalSurface") {}

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    const std::string name = propName.utf8(rt);
    if (name == "outputRevision") return jsi::Value(1);
    if (name == "hardwareKeyRevision") return jsi::Value(4);
    if (name == "ViewPrototypes") {
      if (!protoCache_ || protoRt_ != &rt) {
        auto fn = rt.evaluateJavaScript(
                        std::make_shared<jsi::StringBuffer>(kTerminalSurfaceViewPrototypeJs),
                        "OriginalT3TerminalSurfaceProto.js")
                      .asObject(rt)
                      .asFunction(rt);
        protoCache_ = std::make_shared<jsi::Object>(fn.call(rt).asObject(rt));
        protoRt_ = &rt;
      }
      return jsi::Value(rt, *protoCache_);
    }
    return TurboModule::get(rt, propName);
  }

 private:
  jsi::Runtime* protoRt_ = nullptr;
  std::shared_ptr<jsi::Object> protoCache_;
};

const char* kPreviewTunnelViewPrototypeJs = R"JS(
(function() {
  function dispatchCmd(self, cmd, args) {
    try {
      var ref = self && typeof self.getNativeRef === "function" ? self.getNativeRef() : null;
      var tag = self && (typeof self.nativeTag === "number" ? self.nativeTag : (ref && typeof ref._nativeTag === "number" ? ref._nativeTag : null));
      if (typeof tag === "number" && globalThis.nativeFabricUIManager && typeof globalThis.nativeFabricUIManager.dispatchCommand === "function") {
        var node = ref && ref.__internalInstanceHandle ? ref.__internalInstanceHandle.stateNode.node : null;
        if (node) {
          globalThis.nativeFabricUIManager.dispatchCommand(node, cmd, args || []);
        }
      }
    } catch (_e) {}
    return Promise.resolve();
  }
  return {
    T3PreviewTunnel: {
      loadUrl: function(url) { return dispatchCmd(this, "loadUrl", [String(url || "")]); },
      goBack: function() { return dispatchCmd(this, "goBack", []); },
      goForward: function() { return dispatchCmd(this, "goForward", []); },
      reload: function() { return dispatchCmd(this, "reload", []); }
    }
  };
})
)JS";

class OriginalT3PreviewTunnelModule final : public rnoh::ArkTSTurboModule {
 public:
  explicit OriginalT3PreviewTunnelModule(rnoh::ArkTSTurboModule::Context context)
      : ArkTSTurboModule(std::move(context), "T3PreviewTunnel") {
    methodMap_.insert(ARK_METHOD_METADATA(resolveAccess, 2));
  }

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (propName.utf8(rt) == "ViewPrototypes") {
      if (!protoCache_ || protoRt_ != &rt) {
        auto fn = rt.evaluateJavaScript(
                        std::make_shared<jsi::StringBuffer>(kPreviewTunnelViewPrototypeJs),
                        "OriginalT3PreviewTunnelProto.js")
                      .asObject(rt)
                      .asFunction(rt);
        protoCache_ = std::make_shared<jsi::Object>(fn.call(rt).asObject(rt));
        protoRt_ = &rt;
      }
      return jsi::Value(rt, *protoCache_);
    }
    return ArkTSTurboModule::get(rt, propName);
  }

 private:
  jsi::Runtime* protoRt_ = nullptr;
  std::shared_ptr<jsi::Object> protoCache_;
};

class OriginalT3BridgeModulesFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name == "T3ComposerEditor") return std::make_shared<OriginalT3ComposerEditorModule>(std::move(context));
    if (name == "T3ReviewDiffSurface") return std::make_shared<OriginalT3ReviewDiffSurfaceModule>(std::move(context));
    if (name == "T3TerminalSurface") return std::make_shared<OriginalT3TerminalSurfaceModule>(std::move(context));
    if (name == "T3PreviewTunnel") return std::make_shared<OriginalT3PreviewTunnelModule>(std::move(context));
    if (name == "T3NativeControls") return std::make_shared<OriginalT3NativeControlsModule>(std::move(context));
    if (name == "T3WebSocket") return std::make_shared<OriginalT3WebSocketModule>(std::move(context));
    if (name == "ExpoPasteInput" || name == "ExpoBlur" || name == "SymbolModule") {
      return std::make_shared<OriginalEmptyExpoModule>(std::move(context), name);
    }
    return nullptr;
  }
};

class OriginalT3BridgeModulesPackage final : public rnoh::Package {
 public:
  explicit OriginalT3BridgeModulesPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalT3BridgeModulesFactory>();
  }
};
}  // namespace

rnoh::Package::Shared makeOriginalT3BridgeModules088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalT3BridgeModulesPackage>(std::move(context));
}
}  // namespace t3::harmony::original
