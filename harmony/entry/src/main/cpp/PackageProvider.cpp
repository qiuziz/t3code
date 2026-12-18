#include "RNOH/PackageProvider.h"
#include "PairedProjectionPackage.h"
#include "originalRuntime/OriginalReanimated048AppPlatform.h"
#include "RNOHCorePackage/ComponentBinders/ViewComponentJSIBinder.h"
#include "RNOHCorePackage/ComponentInstances/ViewComponentInstance.h"
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony {
std::vector<std::shared_ptr<rnoh::Package>> makeQualifiedOriginalNativeFactories(
    rnoh::Package::Context context, original::AcquireOriginalReanimated048Platform acquireReanimated);

namespace {
constexpr char kT3KeyboardCommandsName[] = "ViewManagerAdapter_T3KeyboardCommands";
constexpr char kRNSScreenContentWrapperName[] = "RNSScreenContentWrapper";
constexpr char kRNCSafeAreaViewName[] = "RNCSafeAreaView";

using T3KeyboardCommandsBase = facebook::react::ConcreteViewShadowNode<kT3KeyboardCommandsName, facebook::react::ViewProps>;
class T3KeyboardCommandsShadowNode final : public T3KeyboardCommandsBase {
 public:
  using T3KeyboardCommandsBase::T3KeyboardCommandsBase;
  void ensureFillParent() {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setFlexGrow(facebook::yoga::FloatOptional{1.0f});
    auto w = yogaStyle.dimension(facebook::yoga::Dimension::Width);
    if (w.isUndefined() || w.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Width, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    auto h = yogaStyle.dimension(facebook::yoga::Dimension::Height);
    if (h.isUndefined() || h.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Height, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    yogaNode_.setStyle(yogaStyle);
  }
};
class T3KeyboardCommandsDescriptor final : public facebook::react::ConcreteComponentDescriptor<T3KeyboardCommandsShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(facebook::react::ShadowNode& node) const override {
    ConcreteComponentDescriptor::adopt(node);
    static_cast<T3KeyboardCommandsShadowNode&>(node).ensureFillParent();
  }
};

using RNSScreenContentWrapperBase = facebook::react::ConcreteViewShadowNode<kRNSScreenContentWrapperName, facebook::react::ViewProps>;
class RNSScreenContentWrapperShadowNode final : public RNSScreenContentWrapperBase {
 public:
  using RNSScreenContentWrapperBase::RNSScreenContentWrapperBase;
  void ensureFillParent() {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setFlexGrow(facebook::yoga::FloatOptional{1.0f});
    auto w = yogaStyle.dimension(facebook::yoga::Dimension::Width);
    if (w.isUndefined() || w.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Width, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    auto h = yogaStyle.dimension(facebook::yoga::Dimension::Height);
    if (h.isUndefined() || h.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Height, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    yogaNode_.setStyle(yogaStyle);
  }
};
class RNSScreenContentWrapperDescriptor final : public facebook::react::ConcreteComponentDescriptor<RNSScreenContentWrapperShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(facebook::react::ShadowNode& node) const override {
    ConcreteComponentDescriptor::adopt(node);
    static_cast<RNSScreenContentWrapperShadowNode&>(node).ensureFillParent();
  }
};

using RNCSafeAreaViewShadowNode = facebook::react::ConcreteViewShadowNode<kRNCSafeAreaViewName, facebook::react::ViewProps>;

class OriginalPassthroughComponentInstanceFactoryDelegate final : public rnoh::ComponentInstanceFactoryDelegate {
 public:
  rnoh::ComponentInstance::Shared create(rnoh::ComponentInstance::Context ctx) override {
    if (ctx.componentName == kT3KeyboardCommandsName ||
        ctx.componentName == kRNCSafeAreaViewName) {
      return std::make_shared<rnoh::ViewComponentInstance>(std::move(ctx));
    }
    return nullptr;
  }
};

class OriginalPassthroughViewsCppPackage final : public rnoh::Package {
 public:
  explicit OriginalPassthroughViewsCppPackage(Context ctx) : Package(ctx) {}

  rnoh::ComponentInstanceFactoryDelegate::Shared createComponentInstanceFactoryDelegate() override {
    return std::make_shared<OriginalPassthroughComponentInstanceFactoryDelegate>();
  }

  std::vector<facebook::react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {
        facebook::react::concreteComponentDescriptorProvider<T3KeyboardCommandsDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSScreenContentWrapperDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<RNCSafeAreaViewShadowNode>>(),
    };
  }

  rnoh::ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {
        {kT3KeyboardCommandsName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNSScreenContentWrapperName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNCSafeAreaViewName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
    };
  }
};
}  // namespace

}  // namespace t3::harmony

std::vector<std::shared_ptr<rnoh::Package>> rnoh::PackageProvider::getPackages(Package::Context ctx) {
  std::vector<std::shared_ptr<rnoh::Package>> packages;
  packages.push_back(t3::harmony::makePairedProjectionCppPackage(ctx));
  packages.push_back(std::make_shared<t3::harmony::OriginalPassthroughViewsCppPackage>(ctx));
  auto qualified = t3::harmony::makeQualifiedOriginalNativeFactories(ctx, t3::harmony::original::makeOriginalReanimated048AppPlatform());
  packages.insert(packages.end(), qualified.begin(), qualified.end());
  return packages;
}
