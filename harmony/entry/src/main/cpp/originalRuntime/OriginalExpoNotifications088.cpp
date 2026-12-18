#include "OriginalExpoNotifications088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoNotifications";

class OriginalExpoNotificationsModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoNotificationsModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(getPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestPermissionsAsync, 1),
        ARK_ASYNC_METHOD_METADATA(getDevicePushTokenAsync, 0),
        ARK_ASYNC_METHOD_METADATA(dismissAllNotificationsAsync, 0),
    };
  }
};

class OriginalExpoNotificationsFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoNotificationsModule>(std::move(context), name);
  }
};

class OriginalExpoNotificationsPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoNotificationsPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoNotificationsFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoNotifications088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoNotificationsPackage>(std::move(context));
}

} // namespace t3::harmony::original
