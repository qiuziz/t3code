#include "RNOH/PackageProvider.h"
#include "RNOH/ArkJS.h"
#include "PairedProjectionPackage.h"
#include "originalRuntime/OriginalReanimated048AppPlatform.h"
#include "RNOHCorePackage/ComponentBinders/ViewComponentJSIBinder.h"
#include "RNOHCorePackage/ComponentInstances/ViewComponentInstance.h"
#include <jsi/JSIDynamic.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/components/view/ViewEventEmitter.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony {
std::vector<std::shared_ptr<rnoh::Package>> makeQualifiedOriginalNativeFactories(
    rnoh::Package::Context context, original::AcquireOriginalReanimated048Platform acquireReanimated);

namespace {
constexpr char kT3KeyboardCommandsName[] = "ViewManagerAdapter_T3KeyboardCommands";
constexpr char kRNSScreenContentWrapperName[] = "RNSScreenContentWrapper";
constexpr char kRNCSafeAreaViewName[] = "RNCSafeAreaView";
constexpr char kPresentationSourceName[] = "ViewManagerAdapter_T3NativeControls_PresentationSource";
constexpr char kExpoPasteInputName[] = "ViewManagerAdapter_ExpoPasteInput";
constexpr char kT3ComposerEditorName[] = "ViewManagerAdapter_T3ComposerEditor";
constexpr char kSymbolModuleName[] = "ViewManagerAdapter_SymbolModule";
constexpr char kExpoBlurViewName[] = "ViewManagerAdapter_ExpoBlur_ExpoBlurView";
constexpr char kExpoGlassViewName[] = "ViewManagerAdapter_ExpoGlassEffect_GlassView";
constexpr char kExpoGlassContainerName[] = "ViewManagerAdapter_ExpoGlassEffect_GlassContainer";
constexpr char kMenuViewName[] = "MenuView";
constexpr char kT3TerminalSurfaceName[] = "ViewManagerAdapter_T3TerminalSurface";
constexpr char kT3ReviewDiffSurfaceName[] = "ViewManagerAdapter_T3ReviewDiffSurface";
constexpr char kExpoCameraViewName[] = "ViewManagerAdapter_ExpoCamera";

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
using PresentationSourceShadowNode = facebook::react::ConcreteViewShadowNode<kPresentationSourceName, facebook::react::ViewProps>;
using ExpoPasteInputShadowNode = facebook::react::ConcreteViewShadowNode<kExpoPasteInputName, facebook::react::ViewProps>;
using SymbolModuleShadowNode = facebook::react::ConcreteViewShadowNode<kSymbolModuleName, facebook::react::ViewProps>;
using ExpoBlurViewShadowNode = facebook::react::ConcreteViewShadowNode<kExpoBlurViewName, facebook::react::ViewProps>;
using ExpoGlassViewShadowNode = facebook::react::ConcreteViewShadowNode<kExpoGlassViewName, facebook::react::ViewProps>;
using ExpoGlassContainerShadowNode = facebook::react::ConcreteViewShadowNode<kExpoGlassContainerName, facebook::react::ViewProps>;

class MenuViewEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& type, const folly::dynamic& payload) const {
    dispatchEvent(type, [payload](facebook::jsi::Runtime& rt) {
      return facebook::jsi::valueFromDynamic(rt, payload);
    });
  }
};

using MenuViewShadowNode = facebook::react::ConcreteViewShadowNode<
    kMenuViewName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using T3TerminalSurfaceShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3TerminalSurfaceName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using T3ReviewDiffSurfaceShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3ReviewDiffSurfaceName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using ExpoCameraViewShadowNode = facebook::react::ConcreteViewShadowNode<
    kExpoCameraViewName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

class T3ComposerEditorEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& eventName, folly::dynamic payload) const {
    dispatchEvent(eventName, [data = std::move(payload)](facebook::jsi::Runtime& runtime) {
      return facebook::jsi::valueFromDynamic(runtime, data);
    });
  }
};

using T3ComposerEditorShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3ComposerEditorName,
    facebook::react::ViewProps,
    T3ComposerEditorEventEmitter>;

class PresentationSourceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto obj = ViewComponentJSIBinder::createNativeProps(rt);
    obj.setProperty(rt, "identifier", true);
    obj.setProperty(rt, "collapsableChildren", true);
    return obj;
  }
};

class ExpoBlurViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"tint", "intensity", "blurReductionFactor", "experimentalBlurMethod", "blurMethod", "blurTargetId"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class MenuViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"actions", "actionsHash", "title", "themeVariant", "shouldOpenOnLongPress", "hitSlop"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topPressAction", createDirectEvent(rt, "onPressAction"));
    events.setProperty(rt, "topOpenMenu", createDirectEvent(rt, "onOpenMenu"));
    events.setProperty(rt, "topCloseMenu", createDirectEvent(rt, "onCloseMenu"));
    events.setProperty(rt, "topMenuInteractionStart", createDirectEvent(rt, "onMenuInteractionStart"));
    return events;
  }
};

class MenuViewEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    if (event.shadowViewRegistry->getComponentName(event.tag) != kMenuViewName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<MenuViewEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (event.eventName == "pressAction" ||
        event.eventName == "openMenu" ||
        event.eventName == "closeMenu" ||
        event.eventName == "menuInteractionStart") {
      emitter->emitDynamic(event.eventName, payload);
    }
  }
};

class T3TerminalSurfaceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "terminalKey",
             "initialBuffer",
             "fontSize",
             "focusRequest",
             "readOnly",
             "autoFocus",
             "appearanceScheme",
             "themeConfig",
             "backgroundColor",
             "foregroundColor",
             "mutedForegroundColor",
             "captureRequest",
             "sharedGrid",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topInput", createDirectEvent(rt, "onInput"));
    events.setProperty(rt, "topResize", createDirectEvent(rt, "onResize"));
    events.setProperty(rt, "topCapture", createDirectEvent(rt, "onCapture"));
    events.setProperty(rt, "topPaste", createDirectEvent(rt, "onPaste"));
    return events;
  }
};

class T3ReviewDiffSurfaceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "contentInsetTop",
             "contentInsetBottom",
             "tokensResetKey",
             "contentResetKey",
             "collapsedFileIdsJson",
             "viewedFileIdsJson",
             "selectedRowIdsJson",
             "collapsedCommentIdsJson",
             "appearanceScheme",
             "themeJson",
             "styleJson",
             "rowHeight",
             "contentWidth",
             "initialRowIndex",
             "initialFileId",
             "scrollEnabled",
             "bounces",
             "refreshEnabled",
             "refreshing",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topDebug", createDirectEvent(rt, "onDebug"));
    events.setProperty(rt, "topVisibleFileChange", createDirectEvent(rt, "onVisibleFileChange"));
    events.setProperty(rt, "topToggleFile", createDirectEvent(rt, "onToggleFile"));
    events.setProperty(rt, "topToggleViewedFile", createDirectEvent(rt, "onToggleViewedFile"));
    events.setProperty(rt, "topPressLine", createDirectEvent(rt, "onPressLine"));
    events.setProperty(rt, "topToggleComment", createDirectEvent(rt, "onToggleComment"));
    events.setProperty(rt, "topPressNotice", createDirectEvent(rt, "onPressNotice"));
    events.setProperty(rt, "topPullToRefresh", createDirectEvent(rt, "onPullToRefresh"));
    return events;
  }
};

class ExpoCameraViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "facing",
             "active",
             "flash",
             "enableTorch",
             "zoom",
             "mode",
             "mute",
             "mirror",
             "autofocus",
             "barcodeScannerSettings",
             "barcodeScannerEnabled",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topCameraReady", createDirectEvent(rt, "onCameraReady"));
    events.setProperty(rt, "topMountError", createDirectEvent(rt, "onMountError"));
    events.setProperty(rt, "topBarcodeScanned", createDirectEvent(rt, "onBarcodeScanned"));
    events.setProperty(rt, "topPictureSaved", createDirectEvent(rt, "onPictureSaved"));
    return events;
  }
};

class T3SurfaceEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    const auto name = event.shadowViewRegistry->getComponentName(event.tag);
    if (name != kT3TerminalSurfaceName && name != kT3ReviewDiffSurfaceName && name != kExpoCameraViewName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<MenuViewEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    emitter->emitDynamic(event.eventName, payload);
  }
};

class ExpoGlassEffectJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"glassEffectStyle", "tintColor", "isInteractive", "colorScheme", "spacing"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class SymbolModuleJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"name", "tint", "colors", "size", "weight", "scale", "type", "resizeMode", "animated", "tintColor", "animationSpec"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class ExpoPasteInputJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topPaste", createDirectEvent(rt, "onPaste"));
    return events;
  }
};

class T3ComposerEditorJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto obj = ViewComponentJSIBinder::createNativeProps(rt);
    obj.setProperty(rt, "controlledDocumentJson", true);
    obj.setProperty(rt, "clipboardFragment", true);
    obj.setProperty(rt, "themeJson", true);
    obj.setProperty(rt, "placeholder", true);
    obj.setProperty(rt, "fontFamily", true);
    obj.setProperty(rt, "fontSize", true);
    obj.setProperty(rt, "lineHeight", true);
    obj.setProperty(rt, "contentInsetVertical", true);
    obj.setProperty(rt, "singleLineCentered", true);
    obj.setProperty(rt, "editable", true);
    obj.setProperty(rt, "readOnly", true);
    obj.setProperty(rt, "scrollEnabled", true);
    obj.setProperty(rt, "autoFocus", true);
    obj.setProperty(rt, "autoCorrect", true);
    obj.setProperty(rt, "spellCheck", true);
    obj.setProperty(rt, "enterBehavior", true);
    obj.setProperty(rt, "submitEnabled", true);
    obj.setProperty(rt, "textPasteThresholdBytes", true);
    obj.setProperty(rt, "maxInputChars", true);
    return obj;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topComposerChange", createDirectEvent(rt, "onComposerChange"));
    events.setProperty(rt, "topComposerSelectionChange", createDirectEvent(rt, "onComposerSelectionChange"));
    events.setProperty(rt, "topComposerPasteImages", createDirectEvent(rt, "onComposerPasteImages"));
    events.setProperty(rt, "topComposerContextPress", createDirectEvent(rt, "onComposerContextPress"));
    events.setProperty(rt, "topComposerPasteContext", createDirectEvent(rt, "onComposerPasteContext"));
    events.setProperty(rt, "topComposerPasteText", createDirectEvent(rt, "onComposerPasteText"));
    events.setProperty(rt, "topComposerFocus", createDirectEvent(rt, "onComposerFocus"));
    events.setProperty(rt, "topComposerBlur", createDirectEvent(rt, "onComposerBlur"));
    events.setProperty(rt, "topComposerContentSizeChange", createDirectEvent(rt, "onComposerContentSizeChange"));
    events.setProperty(rt, "topComposerSubmit", createDirectEvent(rt, "onComposerSubmit"));
    return events;
  }
};

class T3ComposerEditorEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    if (event.shadowViewRegistry->getComponentName(event.tag) != kT3ComposerEditorName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<T3ComposerEditorEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (event.eventName == "composerChange" ||
        event.eventName == "composerSelectionChange" ||
        event.eventName == "composerPasteImages" ||
        event.eventName == "composerContextPress" ||
        event.eventName == "composerPasteContext" ||
        event.eventName == "composerPasteText" ||
        event.eventName == "composerFocus" ||
        event.eventName == "composerBlur" ||
        event.eventName == "composerContentSizeChange" ||
        event.eventName == "composerSubmit") {
      emitter->emitDynamic(event.eventName, payload);
    }
  }
};

class OriginalPassthroughComponentInstanceFactoryDelegate final : public rnoh::ComponentInstanceFactoryDelegate {
 public:
  rnoh::ComponentInstance::Shared create(rnoh::ComponentInstance::Context ctx) override {
    // Only pure passthrough container views use C++ ViewComponentInstance.
    // ArkTS-rendered native views (SymbolModule, ExpoBlurView, ExpoGlassView,
    // MenuView, T3TerminalSurface, ExpoCamera, T3ComposerEditor) intentionally
    // return nullptr so RNOH C-API dispatches them to ArkTS custom builders.
    if (ctx.componentName == kT3KeyboardCommandsName ||
        ctx.componentName == kRNCSafeAreaViewName ||
        ctx.componentName == kPresentationSourceName ||
        ctx.componentName == kExpoPasteInputName ||
        ctx.componentName == kExpoGlassContainerName ||
        ctx.componentName == kT3ReviewDiffSurfaceName) {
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
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<PresentationSourceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoPasteInputShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<SymbolModuleShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoBlurViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoGlassViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoGlassContainerShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<MenuViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3TerminalSurfaceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3ReviewDiffSurfaceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoCameraViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3ComposerEditorShadowNode>>(),
    };
  }

  rnoh::ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {
        {kT3KeyboardCommandsName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNSScreenContentWrapperName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNCSafeAreaViewName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kPresentationSourceName, std::make_shared<PresentationSourceJSIBinder>()},
        {kExpoPasteInputName, std::make_shared<ExpoPasteInputJSIBinder>()},
        {kSymbolModuleName, std::make_shared<SymbolModuleJSIBinder>()},
        {kExpoBlurViewName, std::make_shared<ExpoBlurViewJSIBinder>()},
        {kExpoGlassViewName, std::make_shared<ExpoGlassEffectJSIBinder>()},
        {kExpoGlassContainerName, std::make_shared<ExpoGlassEffectJSIBinder>()},
        {kMenuViewName, std::make_shared<MenuViewJSIBinder>()},
        {kT3TerminalSurfaceName, std::make_shared<T3TerminalSurfaceJSIBinder>()},
        {kT3ReviewDiffSurfaceName, std::make_shared<T3ReviewDiffSurfaceJSIBinder>()},
        {kExpoCameraViewName, std::make_shared<ExpoCameraViewJSIBinder>()},
        {kT3ComposerEditorName, std::make_shared<T3ComposerEditorJSIBinder>()},
    };
  }

  rnoh::EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<T3ComposerEditorEvents>(), std::make_shared<MenuViewEvents>(), std::make_shared<T3SurfaceEvents>()};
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
