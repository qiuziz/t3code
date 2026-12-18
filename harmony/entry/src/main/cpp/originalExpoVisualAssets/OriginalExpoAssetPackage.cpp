#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/Package.h"

namespace t3::harmony {
namespace {
class AssetModule final : public rnoh::ArkTSTurboModule {
 public:
  AssetModule(Context ctx,const std::string& name):ArkTSTurboModule(ctx,name) {
    methodMap_={ARK_ASYNC_METHOD_METADATA(downloadAsync,3)};
  }
  facebook::jsi::Value get(facebook::jsi::Runtime& rt,
      const facebook::jsi::PropNameID& key) override {
    return key.utf8(rt)=="downloadAsync" ? ArkTSTurboModule::get(rt,key) : facebook::jsi::Value::undefined();
  }
  std::vector<facebook::jsi::PropNameID> getPropertyNames(facebook::jsi::Runtime& rt) override {
    std::vector<facebook::jsi::PropNameID> names;
    names.emplace_back(facebook::jsi::PropNameID::forAscii(rt,"downloadAsync"));
    return names;
  }
};
class AssetFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context ctx,const std::string& name) const override {
    return name=="ExpoAsset"?std::make_shared<AssetModule>(ctx,name):nullptr;
  }
};
class AssetPackage final : public rnoh::Package {
 public:
  using Package::Package;
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<AssetFactory>();
  }
};
}
rnoh::Package::Shared makeOriginalExpoAssetCppPackage(rnoh::Package::Context ctx) {
  return std::make_shared<AssetPackage>(ctx);
}
}
