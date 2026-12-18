#include "OriginalWorkspaceSplitPackage.h"
#include "OriginalWorkspaceSplitPolicy.h"
#include "RNOH/BaseComponentNapiBinder.h"
#include "RNOH/generated/components/RNSSplitHostJSIBinder.h"
#include "RNOH/generated/components/RNSSplitScreenJSIBinder.h"
#include <react/renderer/components/t3_original_workspace_split/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_workspace_split/EventEmitters.h>
#include <react/renderer/components/t3_original_workspace_split/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>
#include <react/renderer/graphics/Size.h>
#include <cstdint>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;

struct NativeSplitScreenState {
  react::Size frame{};
  uint32_t sequence{};
};
using SplitColumnBase = react::ConcreteViewShadowNode<
    kOriginalSplitScreen, react::RNSSplitScreenProps, react::RNSSplitScreenEventEmitter,
    NativeSplitScreenState>;

class OriginalSplitColumnNode final : public SplitColumnBase {
 public:
  using SplitColumnBase::SplitColumnBase;
  static react::ShadowNodeTraits BaseTraits() {
    auto traits = SplitColumnBase::BaseTraits();
    traits.set(react::ShadowNodeTraits::Trait::RootNodeKind);
    return traits;
  }
};

class OriginalSplitColumnDescriptor final : public react::ConcreteComponentDescriptor<OriginalSplitColumnNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& node) const override {
    auto& column = static_cast<OriginalSplitColumnNode&>(node);
    // The iOS split uses its actual column frame, not the whole host's Yoga
    // absolute-fill box. Apply the measured ArkUI viewport to the Fabric child.
    const auto& size = column.getStateData().frame;
    if (size.width > 0 && size.height > 0) column.setSize(size);
    ConcreteComponentDescriptor::adopt(node);
  }
};

bool numericOwn(napi_env env, napi_value object, const char* name, double& out) {
  if (object == nullptr) return false;
  napi_valuetype type{};
  napi_value key{}, value{};
  bool owns{false};
  return napi_typeof(env, object, &type) == napi_ok && type == napi_object &&
      napi_create_string_utf8(env, name, NAPI_AUTO_LENGTH, &key) == napi_ok &&
      napi_has_own_property(env, object, key, &owns) == napi_ok && owns &&
      napi_get_property(env, object, key, &value) == napi_ok &&
      napi_typeof(env, value, &type) == napi_ok && type == napi_number &&
      napi_get_value_double(env, value, &out) == napi_ok;
}

class OriginalColumnFrameBinder final : public BaseComponentNapiBinder {
 public:
  napi_value createState(napi_env env, react::ShadowView const shadowView) override {
    auto result = ArkJS(env).createObjectBuilder();
    const auto state = std::dynamic_pointer_cast<const OriginalSplitColumnNode::ConcreteState>(shadowView.state);
    if (state) {
      const auto data = state->getData();
      return result.addProperty("measuredWidth", data.frame.width)
          .addProperty("measuredHeight", data.frame.height)
          .addProperty("measureSequence", static_cast<double>(data.sequence)).build();
    }
    return result.build();
  }
  void updateState(StateUpdateContext const& update) override {
    const auto state = std::dynamic_pointer_cast<const OriginalSplitColumnNode::ConcreteState>(update.state);
    if (!state) return;
    double width{}, height{}, counter{};
    if (!numericOwn(update.env, update.newState, "measuredWidth", width) ||
        !numericOwn(update.env, update.newState, "measuredHeight", height) ||
        !numericOwn(update.env, update.newState, "measureSequence", counter) ||
        !validNativeColumnMeasure(width, height, counter)) return;
    const NativeSplitScreenState next{{static_cast<react::Float>(width), static_cast<react::Float>(height)},
                                     static_cast<uint32_t>(counter)};
    state->updateState([next](const NativeSplitScreenState& old) -> react::StateData::Shared {
      // RN may resolve a previously queued layout after a newer one; it must
      // not resize an already folded/unfolded column to the former box.
      if (next.sequence <= old.sequence) return nullptr;
      return std::make_shared<const NativeSplitScreenState>(next);
    });
  }
};

class OriginalSplitEventRelay final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& ctx) override {
    if (!ctx.shadowViewRegistry) return;
    const auto type = ctx.shadowViewRegistry->getComponentName(ctx.tag);
    const auto kind = splitEventFor(type, ctx.eventName);
    if (kind == SplitEvent::none) return;
    if (type == kOriginalSplitHost) {
      const auto emitter = ctx.shadowViewRegistry->getEventEmitter<react::RNSSplitHostEventEmitter>(ctx.tag);
      if (!emitter) return;
      switch (kind) {
        case SplitEvent::collapse: emitter->onCollapse({}); return;
        case SplitEvent::expand: emitter->onExpand({}); return;
        case SplitEvent::inspectorHide: emitter->onInspectorHide({}); return;
        case SplitEvent::displayWillChange: {
          if (ctx.payload == nullptr) return;
          const auto v = ArkJS(ctx.env).getDynamic(ctx.payload);
          if (!v.isObject()) return;
          const auto* current = v.get_ptr("currentDisplayMode");
          const auto* next = v.get_ptr("nextDisplayMode");
          if (current && next && current->isString() && next->isString() &&
              supportedSplitDisplayMode(current->getString()) &&
              supportedSplitDisplayMode(next->getString()) && current->getString() != next->getString()) {
            emitter->onDisplayModeWillChange({current->getString(), next->getString()});
          }
          return;
        }
        default: return;
      }
    }
    const auto emitter = ctx.shadowViewRegistry->getEventEmitter<react::RNSSplitScreenEventEmitter>(ctx.tag);
    if (!emitter) return;
    switch (kind) {
      case SplitEvent::willAppear: emitter->onWillAppear({}); return;
      case SplitEvent::didAppear: emitter->onDidAppear({}); return;
      case SplitEvent::willDisappear: emitter->onWillDisappear({}); return;
      case SplitEvent::didDisappear: emitter->onDidDisappear({}); return;
      default: return;
    }
  }
};

class OriginalWorkspaceSplitPackage final : public Package {
 public:
  explicit OriginalWorkspaceSplitPackage(Context ctx) : Package(ctx) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<react::RNSSplitHostComponentDescriptor>(),
            react::concreteComponentDescriptorProvider<OriginalSplitColumnDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kOriginalSplitHost, std::make_shared<RNSSplitHostJSIBinder>()},
            {kOriginalSplitScreen, std::make_shared<RNSSplitScreenJSIBinder>()}};
  }
  ComponentNapiBinderByString createComponentNapiBinderByName() override {
    return {{kOriginalSplitScreen, std::make_shared<OriginalColumnFrameBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<OriginalSplitEventRelay>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalWorkspaceSplitPackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalWorkspaceSplitPackage>(context);
}
}  // namespace t3::harmony
