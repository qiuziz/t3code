#include "OriginalExpoFileSystem088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoFileSystem";

class OriginalExpoFileSystemModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoFileSystemModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(getConstants, 0),
        ARK_METHOD_METADATA(existsSync, 1),
        ARK_METHOD_METADATA(isDirectorySync, 1),
        ARK_METHOD_METADATA(sizeSync, 1),
        ARK_METHOD_METADATA(mkdirSync, 2),
        ARK_METHOD_METADATA(copySync, 2),
        ARK_METHOD_METADATA(deleteSync, 1),
        ARK_METHOD_METADATA(writeSync, 3),
        ARK_METHOD_METADATA(readSync, 2),
        ARK_METHOD_METADATA(moveSync, 3),
        ARK_METHOD_METADATA(listSync, 1),
        ARK_ASYNC_METHOD_METADATA(readAsStringAsync, 2),
        ARK_ASYNC_METHOD_METADATA(writeAsStringAsync, 3),
        ARK_ASYNC_METHOD_METADATA(getInfoAsync, 1),
    };
  }
};

class OriginalExpoFileSystemFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoFileSystemModule>(std::move(context), name);
  }
};

class OriginalExpoFileSystemPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoFileSystemPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoFileSystemFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoFileSystem088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoFileSystemPackage>(std::move(context));
}

} // namespace t3::harmony::original
