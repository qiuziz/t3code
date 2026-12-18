#include "OriginalExpoSecureStore088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoSecureStore";

class OriginalExpoSecureStoreModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoSecureStoreModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(getConstants, 0),
        ARK_ASYNC_METHOD_METADATA(getValueWithKeyAsync, 2),
        ARK_ASYNC_METHOD_METADATA(setValueWithKeyAsync, 3),
        ARK_ASYNC_METHOD_METADATA(deleteValueWithKeyAsync, 2),
        ARK_METHOD_METADATA(getValueWithKeySync, 2),
        ARK_METHOD_METADATA(setValueWithKeySync, 3),
        ARK_METHOD_METADATA(canUseBiometricAuthentication, 0),
    };
  }
};

class OriginalExpoSecureStoreFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoSecureStoreModule>(std::move(context), name);
  }
};

class OriginalExpoSecureStorePackage final : public rnoh::Package {
 public:
  explicit OriginalExpoSecureStorePackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoSecureStoreFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoSecureStore088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoSecureStorePackage>(std::move(context));
}

} // namespace t3::harmony::original
