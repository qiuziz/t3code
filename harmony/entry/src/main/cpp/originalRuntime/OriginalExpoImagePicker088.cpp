#include "OriginalExpoImagePicker088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExponentImagePicker";

class OriginalExpoImagePickerModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoImagePickerModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(launchImageLibraryAsync, 1),
        ARK_ASYNC_METHOD_METADATA(launchCameraAsync, 1),
        ARK_ASYNC_METHOD_METADATA(getMediaLibraryPermissionsAsync, 1),
        ARK_ASYNC_METHOD_METADATA(requestMediaLibraryPermissionsAsync, 1),
        ARK_ASYNC_METHOD_METADATA(getCameraPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestCameraPermissionsAsync, 0),
    };
  }
};

class OriginalExpoImagePickerFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoImagePickerModule>(std::move(context), name);
  }
};

class OriginalExpoImagePickerPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoImagePickerPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoImagePickerFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoImagePicker088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoImagePickerPackage>(std::move(context));
}

} // namespace t3::harmony::original
