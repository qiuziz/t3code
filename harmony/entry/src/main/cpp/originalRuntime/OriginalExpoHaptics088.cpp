#include "OriginalExpoHaptics088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoHaptics";

class OriginalExpoHapticsModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoHapticsModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(impactAsync, 1),
        ARK_ASYNC_METHOD_METADATA(notificationAsync, 1),
        ARK_ASYNC_METHOD_METADATA(selectionAsync, 0),
        ARK_ASYNC_METHOD_METADATA(performAndroidHapticsAsync, 1),
    };
  }
};

class OriginalExpoHapticsFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoHapticsModule>(std::move(context), name);
  }
};

class OriginalExpoHapticsPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoHapticsPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoHapticsFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoHaptics088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoHapticsPackage>(std::move(context));
}

} // namespace t3::harmony::original
