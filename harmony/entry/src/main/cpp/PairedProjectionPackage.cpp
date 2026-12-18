#include "PairedProjectionPackage.h"
#include "RNOH/ArkTSTurboModule.h"

namespace t3::harmony {
namespace {
using namespace rnoh;
constexpr char kName[] = "T3HarmonyRendererWorkspace";

class UiProjectionModule final : public ArkTSTurboModule {
 public:
  UiProjectionModule(const Context context, const std::string& name)
      : ArkTSTurboModule(context, name) {
    methodMap_ = {
        ARK_METHOD_METADATA(originalShellBinding, 0),
        ARK_METHOD_METADATA(readOriginalShell, 2),
        ARK_ASYNC_METHOD_METADATA(readOriginalThread, 2),
        ARK_ASYNC_METHOD_METADATA(readOriginalThreadHistory, 3),
        ARK_ASYNC_METHOD_METADATA(invokeOriginalRpc, 3),
        ARK_ASYNC_METHOD_METADATA(sqliteOpen, 1),
        ARK_ASYNC_METHOD_METADATA(sqliteExec, 2),
        ARK_ASYNC_METHOD_METADATA(sqliteRun, 3),
        ARK_ASYNC_METHOD_METADATA(sqliteQuery, 3),
        ARK_ASYNC_METHOD_METADATA(sqliteTransaction, 2),
        ARK_ASYNC_METHOD_METADATA(sqliteClose, 1),
        ARK_ASYNC_METHOD_METADATA(restartInArkts, 0),
    };
  }
};
class UiProjectionFactory final : public TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    return name == kName ? std::make_shared<UiProjectionModule>(context, name) : nullptr;
  }
};
class UiProjectionPackage final : public Package {
 public:
  explicit UiProjectionPackage(Context context) : Package(context) {}
  std::unique_ptr<TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<UiProjectionFactory>();
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makePairedProjectionCppPackage(rnoh::Package::Context context) {
  return std::make_shared<UiProjectionPackage>(context);
}
}  // namespace t3::harmony
