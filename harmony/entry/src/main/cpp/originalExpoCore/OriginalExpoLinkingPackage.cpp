#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/Package.h"
namespace t3::harmony {
namespace {
class LinkingModule final : public rnoh::ArkTSTurboModule {
 public:
  LinkingModule(Context ctx,const std::string& name):ArkTSTurboModule(ctx,name) {
    methodMap_={ARK_METHOD_METADATA(getLinkingURL,0),ARK_METHOD_METADATA(getInitialURL,0),
      ARK_METHOD_METADATA(clearInitialURL,0)};
  }
  facebook::jsi::Value get(facebook::jsi::Runtime& rt,const facebook::jsi::PropNameID& id) override {
    const auto key=id.utf8(rt);
    return key=="getLinkingURL"||key=="getInitialURL"||key=="clearInitialURL"
      ?ArkTSTurboModule::get(rt,id):facebook::jsi::Value::undefined();
  }
  std::vector<facebook::jsi::PropNameID> getPropertyNames(facebook::jsi::Runtime& rt) override {
    std::vector<facebook::jsi::PropNameID> names;
    for (const auto* key:{"getLinkingURL","getInitialURL","clearInitialURL"})
      names.emplace_back(facebook::jsi::PropNameID::forAscii(rt,key));
    return names;
  }
};
class LinkingFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context ctx,const std::string& name) const override {
    if (name != "ExpoLinking" || !ctx.safeInstance.lock() ||
        !ctx.arkTSTurboModuleInstanceRef || ctx.turboModuleThread != rnoh::TaskThread::MAIN) return nullptr;
    return std::make_shared<LinkingModule>(ctx,name);
  }
};
class LinkingPackage final : public rnoh::Package {
 public:
  using Package::Package;
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<LinkingFactory>();
  }
};
}
rnoh::Package::Shared makeOriginalExpoLinkingCppPackage(rnoh::Package::Context ctx) {
  return std::make_shared<LinkingPackage>(ctx);
}
}
