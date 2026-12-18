#include "OriginalExpoCore058OwnerFactory.h"
#include "RNOH/Package.h"
#include "RNOH/TurboModule.h"
#include "OriginalExpoPrimitives088.h"
#include <cmath>

namespace t3::harmony::original {
namespace {
class ExpoCoreModule final : public rnoh::TurboModule {
 public:
  ExpoCoreModule(rnoh::TurboModule::Context ctx,std::shared_ptr<OriginalExpoRuntimeAuthority> authority)
    : TurboModule(ctx,"ExpoModulesCore"),authority_(std::move(authority)),owner_(ctx.safeInstance) {
    methodMap_={{"installModules",{0,
      [](jsi::Runtime& rt,facebook::react::TurboModule& base,const jsi::Value*,size_t count)->jsi::Value {
        auto& self=static_cast<ExpoCoreModule&>(base);
        if(count!=0 || !self.owner_.lock()) throw jsi::JSError(rt,"OriginalExpoCore: expired instance");
        installOriginalExpoCore(rt,self.authority_);
        return jsi::Value::undefined();
      }}}};
  }
 private:
  std::shared_ptr<OriginalExpoRuntimeAuthority> authority_;
  rnoh::RNInstance::SafeWeak owner_;
};
class ExpoPublicBundleMetadata final : public rnoh::ArkTSTurboModule {
 public:
  ExpoPublicBundleMetadata(Context ctx, const std::string& module) : ArkTSTurboModule(ctx, module) {}
  mobile_expo::PublicApplicationInfo read() {
    const auto x = callSync("readOriginalBundleMetadata", {});
    if (!x.isObject()) return {};
    const auto* bundle=x.get_ptr("bundleName");
    const auto* version=x.get_ptr("versionName");
    const auto* code=x.get_ptr("versionCode");
    if (!bundle || !bundle->isString() || !version || !version->isString() ||
        !code || !(code->isInt() || code->isDouble())) return {};
    const double number=code->isInt()?static_cast<double>(code->getInt()):code->getDouble();
    if (!std::isfinite(number) || std::trunc(number)!=number || number<=0.0 ||
        number>9007199254740991.0 || version->getString().size()>96) return {};
    const auto* scheme=x.get_ptr("scheme");
    const auto installedScheme=(scheme && scheme->isString() && scheme->getString()=="t3code")
        ? scheme->getString() : std::string{};
    return {bundle->getString(),version->getString(),static_cast<int64_t>(number),true,installedScheme};
  }
};
class ExpoCoreFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  explicit ExpoCoreFactory(OriginalExpoOwnerAcquire acquire):acquire_(std::move(acquire)){}
  SharedTurboModule createTurboModule(Context ctx,const std::string& name) const override {
    const bool usesBundleMetadata = name=="ExponentConstants" || name=="ExpoApplication";
    if (name!="ExpoModulesCore" && name!="ExpoCrypto" && !usesBundleMetadata) return nullptr;
    if (usesBundleMetadata &&
        (!ctx.arkTSTurboModuleInstanceRef || ctx.turboModuleThread!=rnoh::TaskThread::MAIN)) return nullptr;
    auto authority = acquire_(ctx.safeInstance, ctx.taskExecutor);
    if (!authority) return nullptr;
    if (name=="ExpoModulesCore") return std::make_shared<ExpoCoreModule>(ctx,std::move(authority));
    const auto weak=std::weak_ptr<OriginalExpoRuntimeAuthority>(authority);
    mobile_expo::OwnerCheck owner=[weak](jsi::Runtime& runtime) {
      const auto current=weak.lock();
      return current && current->isCurrentOwner(runtime);
    };
    mobile_expo::PublicInfoReader read;
    if (usesBundleMetadata) {
      const auto peer=std::make_shared<ExpoPublicBundleMetadata>(ctx,name);
      read=[peer]() { return peer->read(); };
    }
    return mobile_expo::tryMakeExpoPrimitive(ctx,name,owner,read);
  }
 private:
  OriginalExpoOwnerAcquire acquire_;
};
class ExpoCorePackage final : public rnoh::Package {
 public:
  ExpoCorePackage(Context ctx,OriginalExpoOwnerAcquire acquire)
    : Package(ctx),acquire_(std::move(acquire)){}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<ExpoCoreFactory>(acquire_);
  }
 private:
  OriginalExpoOwnerAcquire acquire_;
};
}
rnoh::Package::Shared makeOriginalExpoCore058Package(rnoh::Package::Context ctx,
    OriginalExpoOwnerAcquire acquire) {
  if(!acquire) throw std::invalid_argument("ExpoModulesCore requires an owner authority factory");
  return std::make_shared<ExpoCorePackage>(ctx,std::move(acquire));
}
}
