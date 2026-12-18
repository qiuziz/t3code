#include "OriginalExpoDocumentPicker088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoDocumentPicker";

class OriginalExpoDocumentPickerModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoDocumentPickerModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(getDocumentAsync, 1),
    };
  }
};

class OriginalExpoDocumentPickerFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoDocumentPickerModule>(std::move(context), name);
  }
};

class OriginalExpoDocumentPickerPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoDocumentPickerPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoDocumentPickerFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoDocumentPicker088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoDocumentPickerPackage>(std::move(context));
}

} // namespace t3::harmony::original
