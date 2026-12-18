#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/Package.h"
namespace t3::harmony {
namespace {
class FontModule final : public rnoh::ArkTSTurboModule {
 public:
  FontModule(Context ctx,const std::string& name):ArkTSTurboModule(ctx,name) {
    methodMap_={ARK_METHOD_METADATA(getLoadedFonts,0),ARK_ASYNC_METHOD_METADATA(loadAsync,2),
      ARK_ASYNC_METHOD_METADATA(loadFontFamilyAsync,2)};
  }
  facebook::jsi::Value get(facebook::jsi::Runtime& rt,const facebook::jsi::PropNameID& id) override {
    const auto key=id.utf8(rt);
    return key=="getLoadedFonts"||key=="loadAsync"||key=="loadFontFamilyAsync"
      ?ArkTSTurboModule::get(rt,id):facebook::jsi::Value::undefined();
  }
  std::vector<facebook::jsi::PropNameID> getPropertyNames(facebook::jsi::Runtime& rt) override {
    std::vector<facebook::jsi::PropNameID> names;
    for (const auto* key:{"getLoadedFonts","loadAsync","loadFontFamilyAsync"})
      names.emplace_back(facebook::jsi::PropNameID::forAscii(rt,key));
    return names;
  }
};
class FontFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context ctx,const std::string& name) const override {
    return name=="ExpoFontLoader"?std::make_shared<FontModule>(ctx,name):nullptr;
  }
};
class FontPackage final : public rnoh::Package {
 public:
  using Package::Package;
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<FontFactory>();
  }
};
}
rnoh::Package::Shared makeOriginalExpoFontCppPackage(rnoh::Package::Context ctx) {
  return std::make_shared<FontPackage>(ctx);
}
}
