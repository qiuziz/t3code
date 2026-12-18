#include "OriginalExpoSharing088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoSharing";

class OriginalExpoSharingModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoSharingModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(isAvailableAsync, 0),
        ARK_ASYNC_METHOD_METADATA(shareAsync, 2),
        ARK_METHOD_METADATA(getSharedPayloads, 0),
        ARK_ASYNC_METHOD_METADATA(getResolvedSharedPayloadsAsync, 0),
        ARK_METHOD_METADATA(clearSharedPayloads, 0),
    };
  }
};

class OriginalExpoSharingFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoSharingModule>(std::move(context), name);
  }
};

class OriginalExpoSharingPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoSharingPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoSharingFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoSharing088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoSharingPackage>(std::move(context));
}

} // namespace t3::harmony::original
