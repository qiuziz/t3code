#include "OriginalExpoNetwork088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoNetwork";

class OriginalExpoNetworkModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoNetworkModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(getNetworkStateAsync, 0),
        ARK_ASYNC_METHOD_METADATA(getIpAddressAsync, 0),
        ARK_ASYNC_METHOD_METADATA(isAirplaneModeEnabledAsync, 0),
        ARK_METHOD_METADATA(startObservingNetworkState, 0),
        ARK_METHOD_METADATA(stopObservingNetworkState, 0),
    };
  }
};

class OriginalExpoNetworkFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoNetworkModule>(std::move(context), name);
  }
};

class OriginalExpoNetworkPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoNetworkPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoNetworkFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoNetwork088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoNetworkPackage>(std::move(context));
}

} // namespace t3::harmony::original
