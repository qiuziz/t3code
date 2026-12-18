#include "RNOH/Package.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include "RNOH/GlobalJSIBinder.h"
#include <memory>
#include <utility>

namespace t3::harmony {
namespace {
class OriginalPlatformBinding final : public rnoh::GlobalJSIBinder {
 public:
  explicit OriginalPlatformBinding(const Context& context) : GlobalJSIBinder(context) {}
  void createBindings(facebook::jsi::Runtime& rt, std::shared_ptr<rnoh::TurboModuleProvider> provider) override {
    if (!provider) {
      throw facebook::jsi::JSError(rt, "original native TurboModule provider unavailable");
    }
    auto global = rt.global();
    if (global.hasProperty(rt, "__t3OriginalLegacyStackAbi") ||
        global.hasProperty(rt, "__t3OriginalSidebarDockAbi")) {
      throw facebook::jsi::JSError(rt, "original native platform flags bound more than once");
    }
    // These features are only exposed by the selected original RNOH binary.
    global.setProperty(rt, "__t3OriginalLegacyStackAbi", 1);
    global.setProperty(rt, "__t3OriginalSidebarDockAbi", 1);
  }
};

class OriginalGtLocaleModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalGtLocaleModule(Context ctx, const std::string& name) : ArkTSTurboModule(ctx, name) {
    methodMap_ = {ARK_METHOD_METADATA(multiply, 2), ARK_METHOD_METADATA(getNativeLocales, 0),
                  ARK_METHOD_METADATA(nativeStoreGet, 1), ARK_METHOD_METADATA(nativeStoreSet, 2)};
  }
  facebook::jsi::Value get(facebook::jsi::Runtime& rt, const facebook::jsi::PropNameID& id) override {
    const auto key = id.utf8(rt);
    return key == "multiply" || key == "getNativeLocales" ||
                   key == "nativeStoreGet" || key == "nativeStoreSet"
        ? ArkTSTurboModule::get(rt, id)
        : facebook::jsi::Value::undefined();
  }
  std::vector<facebook::jsi::PropNameID> getPropertyNames(facebook::jsi::Runtime& rt) override {
    std::vector<facebook::jsi::PropNameID> names;
    for (const auto* name : {"multiply", "getNativeLocales", "nativeStoreGet", "nativeStoreSet"}) {
      names.emplace_back(facebook::jsi::PropNameID::forAscii(rt, name));
    }
    return names;
  }
};

class OriginalPlatformModuleFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context ctx, const std::string& name) const override {
    if (name != "GtReactNative" || !ctx.taskExecutor ||
        !ctx.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !ctx.safeInstance.lock() || !ctx.arkTSTurboModuleInstanceRef ||
        ctx.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalGtLocaleModule>(std::move(ctx), name);
  }
};
class OriginalPlatformPackage final : public rnoh::Package {
 public:
  explicit OriginalPlatformPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalPlatformModuleFactory>();
  }
  rnoh::GlobalJSIBinders createGlobalJSIBinders(const rnoh::GlobalJSIBinder::Context& ctx) override {
    return {std::make_shared<OriginalPlatformBinding>(ctx)};
  }
};
} // namespace

rnoh::Package::Shared makeOriginalPlatformBindingsPackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalPlatformPackage>(std::move(context));
}
} // namespace t3::harmony
