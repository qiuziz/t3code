#include "OriginalExpoClipboard088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;
constexpr auto kModuleName = "ExpoClipboard";

class OriginalExpoClipboardModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoClipboardModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(getConstants, 0),
        ARK_ASYNC_METHOD_METADATA(getStringAsync, 1),
        ARK_ASYNC_METHOD_METADATA(setStringAsync, 2),
        ARK_ASYNC_METHOD_METADATA(hasStringAsync, 0),
        ARK_ASYNC_METHOD_METADATA(getUrlAsync, 0),
        ARK_ASYNC_METHOD_METADATA(setUrlAsync, 1),
        ARK_ASYNC_METHOD_METADATA(hasUrlAsync, 0),
    };
    methodMap_["addListener"] = {2, +[](jsi::Runtime& rt, facebook::react::TurboModule&,
                                        const jsi::Value*, size_t) -> jsi::Value {
      throw jsi::JSError(rt, "ExpoClipboard.addClipboardListener is unavailable on this Harmony build");
    }};
  }
};

class OriginalExpoClipboardFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoClipboardModule>(std::move(context), name);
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
