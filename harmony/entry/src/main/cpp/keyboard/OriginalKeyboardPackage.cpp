#include "OriginalKeyboardPackage.h"
#include "KeyboardControllerViewComponentInstance.h"
#include "KeyboardControllerViewJSIBinder.h"
#include "RNKeyboardController.h"

namespace rnoh {
namespace {
class Factory final : public TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context ctx, std::string const& name) const override {
    if (name == "KeyboardController") return std::make_shared<KeyboardController>(ctx, name);
    return nullptr;
  }
};
class PackageImpl final : public Package {
 public:
  using Package::Package;
  std::vector<facebook::react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {facebook::react::concreteComponentDescriptorProvider<
      facebook::react::KeyboardControllerViewComponentDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{"KeyboardControllerView", std::make_shared<KeyboardControllerViewJSIBinder>()}};
  }
  std::unique_ptr<TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<Factory>();
  }
  ComponentInstance::Shared createComponentInstance(ComponentInstance::Context const& ctx) override {
    if (ctx.componentName == "KeyboardControllerView") {
      return std::make_shared<KeyboardControllerViewComponentInstance>(ctx);
    }
    return nullptr;
  }
};
}
Package::Shared makeOriginalKeyboardPackage(Package::Context ctx) {
  return std::make_shared<PackageImpl>(ctx);
}
}
