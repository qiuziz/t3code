#include "OriginalSvg088.h"
#include "RNOHCorePackage/ComponentBinders/ViewComponentJSIBinder.h"
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/components/view/ViewProps.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony::original {
namespace {
constexpr const char kRNSVGSvgViewName[] = "RNSVGSvgView";
using RNSVGSvgViewShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGSvgViewName, facebook::react::ViewProps>;
using RNSVGSvgViewDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGSvgViewShadowNode>;
constexpr const char kRNSVGSvgViewAndroidName[] = "RNSVGSvgViewAndroid";
using RNSVGSvgViewAndroidShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGSvgViewAndroidName, facebook::react::ViewProps>;
using RNSVGSvgViewAndroidDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGSvgViewAndroidShadowNode>;
constexpr const char kRNSVGGroupName[] = "RNSVGGroup";
using RNSVGGroupShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGGroupName, facebook::react::ViewProps>;
using RNSVGGroupDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGGroupShadowNode>;
constexpr const char kRNSVGPathName[] = "RNSVGPath";
using RNSVGPathShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGPathName, facebook::react::ViewProps>;
using RNSVGPathDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGPathShadowNode>;
constexpr const char kRNSVGCircleName[] = "RNSVGCircle";
using RNSVGCircleShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGCircleName, facebook::react::ViewProps>;
using RNSVGCircleDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGCircleShadowNode>;
constexpr const char kRNSVGRectName[] = "RNSVGRect";
using RNSVGRectShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGRectName, facebook::react::ViewProps>;
using RNSVGRectDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGRectShadowNode>;
constexpr const char kRNSVGLineName[] = "RNSVGLine";
using RNSVGLineShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGLineName, facebook::react::ViewProps>;
using RNSVGLineDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGLineShadowNode>;
constexpr const char kRNSVGEllipseName[] = "RNSVGEllipse";
using RNSVGEllipseShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGEllipseName, facebook::react::ViewProps>;
using RNSVGEllipseDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGEllipseShadowNode>;
constexpr const char kRNSVGDefsName[] = "RNSVGDefs";
using RNSVGDefsShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGDefsName, facebook::react::ViewProps>;
using RNSVGDefsDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGDefsShadowNode>;
constexpr const char kRNSVGLinearGradientName[] = "RNSVGLinearGradient";
using RNSVGLinearGradientShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGLinearGradientName, facebook::react::ViewProps>;
using RNSVGLinearGradientDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGLinearGradientShadowNode>;
constexpr const char kRNSVGRadialGradientName[] = "RNSVGRadialGradient";
using RNSVGRadialGradientShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGRadialGradientName, facebook::react::ViewProps>;
using RNSVGRadialGradientDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGRadialGradientShadowNode>;
constexpr const char kRNSVGTextName[] = "RNSVGText";
using RNSVGTextShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGTextName, facebook::react::ViewProps>;
using RNSVGTextDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGTextShadowNode>;
constexpr const char kRNSVGTSpanName[] = "RNSVGTSpan";
using RNSVGTSpanShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGTSpanName, facebook::react::ViewProps>;
using RNSVGTSpanDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGTSpanShadowNode>;
constexpr const char kRNSVGClipPathName[] = "RNSVGClipPath";
using RNSVGClipPathShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGClipPathName, facebook::react::ViewProps>;
using RNSVGClipPathDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGClipPathShadowNode>;
constexpr const char kRNSVGMaskName[] = "RNSVGMask";
using RNSVGMaskShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGMaskName, facebook::react::ViewProps>;
using RNSVGMaskDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGMaskShadowNode>;
constexpr const char kRNSVGPatternName[] = "RNSVGPattern";
using RNSVGPatternShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGPatternName, facebook::react::ViewProps>;
using RNSVGPatternDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGPatternShadowNode>;
constexpr const char kRNSVGUseName[] = "RNSVGUse";
using RNSVGUseShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGUseName, facebook::react::ViewProps>;
using RNSVGUseDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGUseShadowNode>;
constexpr const char kRNSVGImageName[] = "RNSVGImage";
using RNSVGImageShadowNode = facebook::react::ConcreteViewShadowNode<kRNSVGImageName, facebook::react::ViewProps>;
using RNSVGImageDescriptor = facebook::react::ConcreteComponentDescriptor<RNSVGImageShadowNode>;

class OriginalSvgComponentInstanceFactoryDelegate final : public rnoh::ComponentInstanceFactoryDelegate {
 public:
  rnoh::ComponentInstance::Shared create(rnoh::ComponentInstance::Context ctx) override {
    // All RNSVG* nodes (including RNSVGGroup, RNSVGPath, RNSVGDefs, gradients,
    // shapes) MUST return nullptr so RNOH creates FallbackComponentInstances and
    // MountingManagerCAPI forwards their mutations to ArkTS descriptorRegistry.
    // Returning a C-API ViewComponentInstance causes MountingManagerCAPI to filter
    // them out of ArkTS mutations, leaving OriginalSvgView.getDesc(childTag) undefined.
    (void)ctx;
    return nullptr;
  }
};

class OriginalSvgJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "bbWidth", "bbHeight", "minX", "minY", "vbWidth", "vbHeight",
             "align", "meetOrSlice", "color", "tintColor",
             "d", "fill", "fillOpacity", "fillRule",
             "stroke", "strokeWidth", "strokeOpacity", "strokeLinecap",
             "strokeLinejoin", "strokeDasharray", "strokeDashoffset", "strokeMiterlimit",
             "cx", "cy", "r", "rx", "ry", "x", "y", "width", "height",
             "x1", "y1", "x2", "y2", "fx", "fy",
             "gradient", "gradientUnits", "gradientTransform",
             "name", "matrix", "opacity", "clipPath", "clipRule",
             "content", "font", "dx", "dy", "href", "vectorEffect", "propList", "points", "responsible",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class OriginalSvg088Package final : public rnoh::Package {
 public:
  explicit OriginalSvg088Package(Context ctx) : Package(std::move(ctx)) {}
  rnoh::ComponentInstanceFactoryDelegate::Shared createComponentInstanceFactoryDelegate() override {
    return std::make_shared<OriginalSvgComponentInstanceFactoryDelegate>();
  }
  std::vector<facebook::react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {
        facebook::react::concreteComponentDescriptorProvider<RNSVGSvgViewDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGSvgViewAndroidDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGGroupDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGPathDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGCircleDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGRectDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGLineDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGEllipseDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGDefsDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGLinearGradientDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGRadialGradientDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGTextDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGTSpanDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGClipPathDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGMaskDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGPatternDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGUseDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSVGImageDescriptor>(),
    };
  }
  rnoh::ComponentJSIBinderByString createComponentJSIBinderByName() override {
    auto binder = std::make_shared<OriginalSvgJSIBinder>();
    return {
        {kRNSVGSvgViewName, binder},
        {kRNSVGSvgViewAndroidName, binder},
        {kRNSVGGroupName, binder},
        {kRNSVGPathName, binder},
        {kRNSVGCircleName, binder},
        {kRNSVGRectName, binder},
        {kRNSVGLineName, binder},
        {kRNSVGEllipseName, binder},
        {kRNSVGDefsName, binder},
        {kRNSVGLinearGradientName, binder},
        {kRNSVGRadialGradientName, binder},
        {kRNSVGTextName, binder},
        {kRNSVGTSpanName, binder},
        {kRNSVGClipPathName, binder},
        {kRNSVGMaskName, binder},
        {kRNSVGPatternName, binder},
        {kRNSVGUseName, binder},
        {kRNSVGImageName, binder},
    };
  }
};
}  // namespace

rnoh::Package::Shared makeOriginalSvg088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalSvg088Package>(std::move(context));
}
}  // namespace t3::harmony::original
