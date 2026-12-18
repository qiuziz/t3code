#include "OriginalExpoCamera088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoCamera";

class OriginalExpoCameraModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoCameraModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(getConstants, 0),
        ARK_ASYNC_METHOD_METADATA(getCameraPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestCameraPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(getMicrophonePermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestMicrophonePermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(getAvailableVideoCodecsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(scanFromURLAsync, 2),
        ARK_ASYNC_METHOD_METADATA(launchScanner, 1),
        ARK_ASYNC_METHOD_METADATA(dismissScanner, 0),
    };
  }
};

class OriginalExpoCameraFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoCameraModule>(std::move(context), name);
  }
};

class OriginalExpoCameraPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoCameraPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoCameraFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoCamera088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoCameraPackage>(std::move(context));
}

} // namespace t3::harmony::original
