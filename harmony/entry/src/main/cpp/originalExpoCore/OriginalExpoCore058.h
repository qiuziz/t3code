#pragma once
// Requires pinned expo-modules-core 58.1 common/cpp (not Web polyfill).
#include "EventEmitter.h"
#include "NativeModule.h"
#include "SharedObject.h"
#include "SharedRef.h"
#include <jsi/jsi.h>
#include <functional>
#include <memory>
#include <stdexcept>
#include <string>

namespace t3::harmony::original {
namespace jsi=facebook::jsi;

struct OriginalExpoRuntimeAuthority {
  // Caller binds these to the same original RNInstance/lifecycle and JS Runtime.
  std::function<bool(jsi::Runtime&)> isCurrentOwner;
  // Must be a real native object owner registry. Runs from native state destruction;
  // write no JS state on foreign threads and make releasing the same ID idempotent.
  std::function<void(expo::SharedObject::ObjectId)> releaseSharedObject;
  // Only an actual vendor adapter descriptor may return config. Missing config is
  // explicitly unsupported/null; this source cannot create/render another view.
  std::function<jsi::Value(jsi::Runtime&,const std::string&,const std::string&)> viewConfig;
};
inline void installOriginalExpoCore(jsi::Runtime& runtime,
    const std::shared_ptr<OriginalExpoRuntimeAuthority>& authority) {
  if(!authority || !authority->isCurrentOwner || !authority->isCurrentOwner(runtime) ||
     !authority->releaseSharedObject || !authority->viewConfig) {
    throw jsi::JSError(runtime,"OriginalExpoCore: no owning native runtime");
  }
  auto global=runtime.global();
  if(!global.getProperty(runtime,"expo").isUndefined()) {
    throw jsi::JSError(runtime,"OriginalExpoCore: refusing to replace existing registry");
  }
  auto expoGlobal=jsi::Object(runtime);
  global.setProperty(runtime,"expo",expoGlobal);
  const auto weak=std::weak_ptr<OriginalExpoRuntimeAuthority>(authority);
  try {
    expo::EventEmitter::installClass(runtime);
    expo::NativeModule::installClass(runtime);
    expo::SharedObject::installBaseClass(runtime,[weak](expo::SharedObject::ObjectId id){
      if (auto a=weak.lock()) a->releaseSharedObject(id);
    });
    expo::SharedRef::installBaseClass(runtime);
    auto key=jsi::PropNameID::forAscii(runtime,"getViewConfig");
    expoGlobal.setProperty(runtime,key,jsi::Function::createFromHostFunction(runtime,key,2,
      [weak](jsi::Runtime& rt,const jsi::Value&,const jsi::Value* args,size_t n)->jsi::Value {
        const auto a=weak.lock();
        if(!a || !a->isCurrentOwner(rt) || n<1 || !args[0].isString() ||
           (n>1 && !args[1].isUndefined() && !args[1].isString())) {
          throw jsi::JSError(rt,"OriginalExpoCore: invalid native view request");
        }
        const auto module=args[0].getString(rt).utf8(rt);
        const auto view=n>1&&args[1].isString()?args[1].getString(rt).utf8(rt):std::string{};
        if(module.empty() || module.size()>128 || view.size()>128) {
          throw jsi::JSError(rt,"OriginalExpoCore: invalid native view name");
        }
        return a->viewConfig(rt,module,view);
      }));
    // No modules bag from web, synthetic proxy, unsupported Expo UI cross-runtime
    // ABI, or no-op install. Expo's native require continues through real RNOH
    // TurboModuleRegistry for ExpoAsset, ExpoFontLoader and ExpoLinking.
  } catch (...) {
    global.setProperty(runtime,"expo",jsi::Value::undefined());
    throw;
  }
}
}
