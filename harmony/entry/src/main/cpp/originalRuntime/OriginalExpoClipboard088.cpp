#include "OriginalExpoClipboard088.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include "RNOH/TurboModule.h"
#include <utility>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;
constexpr auto kModuleName = "ExpoClipboard";

// ExpoClipboard 58 eagerly requires the module. Admit that import and describe
// only the actual capability of this build: no native paste control, no paste
// access or observation. The original JS explicitly throws UnavailabilityError
// for absent read/write/has methods. Do not add fake successful methods, query
// the clipboard, or enable the original browser message's clipboard write.
class OriginalExpoClipboardUnavailable final : public rnoh::TurboModule {
 public:
  explicit OriginalExpoClipboardUnavailable(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(context,kModuleName), owner_(context.safeInstance), executor_(context.taskExecutor) {
    methodMap_["getConstants"] = {0, +[](jsi::Runtime& rt, facebook::react::TurboModule& base,
                                        const jsi::Value*, size_t count) -> jsi::Value {
      auto& self = static_cast<OriginalExpoClipboardUnavailable&>(base);
      self.requireCurrentOwner(rt);
      if (count != 0) throw jsi::JSError(rt,"ExpoClipboard constants take no arguments");
      jsi::Object result(rt);
      result.setProperty(rt,"isPasteButtonAvailable",false);
      return jsi::Value(std::move(result));
    }};
    // The original addClipboardListener method directly invokes addListener
    // without an availability check. Reject explicitly, not with a no-op
    // subscription. Reading/writing methods intentionally remain absent.
    methodMap_["addListener"] = {2, +[](jsi::Runtime& rt, facebook::react::TurboModule& base,
                                        const jsi::Value*, size_t) -> jsi::Value {
      auto& self = static_cast<OriginalExpoClipboardUnavailable&>(base);
      self.requireCurrentOwner(rt);
      throw jsi::JSError(rt,"ExpoClipboard.addClipboardListener is unavailable on this Harmony build");
    }};
  }

 private:
  void requireCurrentOwner(jsi::Runtime& runtime) {
    const auto executor = executor_.lock();
    const auto instance = owner_.lock();
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS) || !instance ||
        (runtime_ && runtime_ != &runtime)) {
      throw jsi::JSError(runtime,"ExpoClipboard requires its current owner's React runtime");
    }
    runtime_ = &runtime; // identity only, never dereferenced or exported.
  }

  rnoh::RNInstance::SafeWeak owner_;
  rnoh::TaskExecutor::Weak executor_;
  jsi::Runtime* runtime_ = nullptr;
};

class OriginalExpoClipboardFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context,const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor || !context.jsInvoker) return nullptr;
    return std::make_shared<OriginalExpoClipboardUnavailable>(std::move(context));
  }
};

class OriginalExpoClipboardPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoClipboardPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoClipboardFactory>();
  }
};
} // namespace

rnoh::Package::Shared makeOriginalExpoClipboard088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoClipboardPackage>(std::move(context));
}
} // namespace t3::harmony::original
