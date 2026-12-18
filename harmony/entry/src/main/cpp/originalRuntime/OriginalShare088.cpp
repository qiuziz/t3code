#include "OriginalShare088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kShareModuleName = "ShareModule";

class OriginalShareModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalShareModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_ASYNC_METHOD_METADATA(share, 2),
    };
  }
};

class OriginalShareFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kShareModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalShareModule>(std::move(context), name);
  }
};

class OriginalSharePackage final : public rnoh::Package {
 public:
  explicit OriginalSharePackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalShareFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalShare088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalSharePackage>(std::move(context));
}

} // namespace t3::harmony::original
