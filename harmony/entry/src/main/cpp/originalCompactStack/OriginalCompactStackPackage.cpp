#include "OriginalCompactStackPackage.h"
#include "OriginalCompactStackEventPolicy.h"
#include "RNOH/BaseComponentNapiBinder.h"
#include <react/renderer/graphics/Size.h>
#include <cmath>
#include <cstdint>
#include "RNOH/generated/components/RNSStackHostJSIBinder.h"
#include "RNOH/generated/components/RNSStackScreenJSIBinder.h"
#include <react/renderer/components/t3_original_compact_screens/EventEmitters.h>
#include <react/renderer/components/t3_original_compact_screens/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;

// The exact iOS specifications use interfaceOnly. Their UIKit implementation
// supplies custom shadow nodes (headless flattening and reported frame state).
// Keep the original typed props/emitters and register a distinct compact,
// Yoga-laid-out specialization. ArkTS rejects both unsupported modes.
using CompactHostNode = react::ConcreteViewShadowNode<
    kStackHostName, react::RNSStackHostProps, react::RNSStackHostEventEmitter>;
struct CompactViewportState {
  react::Size frame{};
  react::Float topInset{0.0f};
  uint32_t sequence{};
};
using CompactScreenBase = react::ConcreteViewShadowNode<
    kStackScreenName, react::RNSStackScreenProps, react::RNSStackScreenEventEmitter, CompactViewportState>;
class CompactScreenNode final : public CompactScreenBase {
 public:
  using CompactScreenBase::CompactScreenBase;
  static react::ShadowNodeTraits BaseTraits() {
    auto traits = CompactScreenBase::BaseTraits();
    traits.set(react::ShadowNodeTraits::Trait::RootNodeKind);
    return traits;
  }
  void setTopInset(react::Float topInset) {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setPadding(
        facebook::yoga::Edge::Top,
        facebook::yoga::StyleLength::points(topInset > 0.0f ? topInset : 0.0f));
    yogaNode_.setStyle(yogaStyle);
  }
};
// 1:1 iOS UINavigationController touch isolation: only the topmost attached
// RNSStackScreen may receive RNOH C++ hits; underlying/detached screens get
// PointerEventsMode::None so pushed/popped screens never bleed touches.
class CompactHostDescriptor final : public react::ConcreteComponentDescriptor<CompactHostNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& shadowNode) const override {
    ConcreteComponentDescriptor::adopt(shadowNode);
    auto& hostNode = static_cast<CompactHostNode&>(shadowNode);
    const auto children = hostNode.getChildren();
    int topAttachedIdx = -1;
    for (int i = static_cast<int>(children.size()) - 1; i >= 0; --i) {
      const auto screenNode = std::dynamic_pointer_cast<const CompactScreenNode>(children[i]);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSStackScreenProps>(screenNode->getProps());
      if (screenProps && screenProps->activityMode == react::RNSStackScreenActivityMode::Attached) {
        topAttachedIdx = i;
        break;
      }
    }
    for (int i = 0; i < static_cast<int>(children.size()); ++i) {
      const auto screenNode = std::dynamic_pointer_cast<const CompactScreenNode>(children[i]);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSStackScreenProps>(screenNode->getProps());
      if (!screenProps) continue;
      const auto desired = (i == topAttachedIdx) ? react::PointerEventsMode::Auto : react::PointerEventsMode::None;
      if (screenProps->pointerEvents != desired) {
        auto nextProps = std::make_shared<react::RNSStackScreenProps>(*screenProps);
        nextProps->pointerEvents = desired;
        auto nextChild = screenNode->clone({.props = nextProps});
        hostNode.replaceChild(*screenNode, nextChild);
      }
    }
  }
};
class CompactScreenDescriptor final : public react::ConcreteComponentDescriptor<CompactScreenNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& node) const override {
    auto& screen = static_cast<CompactScreenNode&>(node);
    const auto &data = screen.getStateData();
    if (data.frame.width > 0 && data.frame.height > 0) screen.setSize(data.frame);
    screen.setTopInset(data.topInset);
    ConcreteComponentDescriptor::adopt(node);
  }
};

bool readMeasure(napi_env env, napi_value object, const char* name, double& value) {
  if (object == nullptr) return false;
  napi_valuetype type{};
  napi_value key{}, raw{};
  bool owns{};
  return napi_typeof(env, object, &type) == napi_ok && type == napi_object &&
      napi_create_string_utf8(env, name, NAPI_AUTO_LENGTH, &key) == napi_ok &&
      napi_has_own_property(env, object, key, &owns) == napi_ok && owns &&
      napi_get_property(env, object, key, &raw) == napi_ok &&
      napi_typeof(env, raw, &type) == napi_ok && type == napi_number &&
      napi_get_value_double(env, raw, &value) == napi_ok;
}

class CompactViewportBinder final : public BaseComponentNapiBinder {
 public:
  napi_value createState(napi_env env, react::ShadowView const view) override {
    auto out = ArkJS(env).createObjectBuilder();
    const auto state = std::dynamic_pointer_cast<const CompactScreenNode::ConcreteState>(view.state);
    if (!state) return out.build();
    const auto data = state->getData();
    return out.addProperty("viewportWidth", data.frame.width).addProperty("viewportHeight", data.frame.height)
        .addProperty("headerHeight", data.topInset)
        .addProperty("viewportSequence", static_cast<double>(data.sequence)).build();
  }

  void updateState(StateUpdateContext const& update) override {
    const auto state = std::dynamic_pointer_cast<const CompactScreenNode::ConcreteState>(update.state);
    if (!state) return;
    double width{}, height{}, sequence{};
    if (!readMeasure(update.env, update.newState, "viewportWidth", width) ||
        !readMeasure(update.env, update.newState, "viewportHeight", height) ||
        !readMeasure(update.env, update.newState, "viewportSequence", sequence) ||
        !std::isfinite(width) || width <= 0 || width > 32768 ||
        !std::isfinite(height) || height <= 0 || height > 32768 ||
        !std::isfinite(sequence) || sequence < 1 || sequence > UINT32_MAX ||
        std::floor(sequence) != sequence) return;
    double headerHeight{0.0};
    if (!readMeasure(update.env, update.newState, "headerHeight", headerHeight) ||
        !std::isfinite(headerHeight) || headerHeight < 0.0 || headerHeight > 1024.0) {
      headerHeight = 0.0;
    }
    const CompactViewportState next{{static_cast<react::Float>(width),static_cast<react::Float>(height)},
                                    static_cast<react::Float>(headerHeight),
                                    static_cast<uint32_t>(sequence)};
    state->updateState([next](const CompactViewportState& old) -> react::StateData::Shared {
      if (next.sequence <= old.sequence) return nullptr;
      return std::make_shared<const CompactViewportState>(next);
    });
  }
};

bool readNativeDismiss(napi_env env, napi_value payload, bool& value) {
  if (payload == nullptr) return false;
  napi_valuetype type{};
  napi_value key{}, raw{};
  bool owns{false};
  return napi_typeof(env, payload, &type) == napi_ok && type == napi_object &&
      napi_create_string_utf8(env, "isNativeDismiss", NAPI_AUTO_LENGTH, &key) == napi_ok &&
      napi_has_own_property(env, payload, key, &owns) == napi_ok && owns &&
      napi_get_property(env, payload, key, &raw) == napi_ok &&
      napi_typeof(env, raw, &type) == napi_ok && type == napi_boolean &&
      napi_get_value_bool(env, raw, &value) == napi_ok;
}

class CompactStackEventRelay final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& ctx) override {
    if (!ctx.shadowViewRegistry) return;
    const auto which = compactEventFor(ctx.shadowViewRegistry->getComponentName(ctx.tag), ctx.eventName);
    if (which == CompactEvent::none) return;
    const auto emitter = ctx.shadowViewRegistry
        ->getEventEmitter<react::RNSStackScreenEventEmitter>(ctx.tag);
    if (!emitter) return; // A late/mismatched tag is not a route event.
    switch (which) {
      case CompactEvent::willAppear: emitter->onWillAppear({}); return;
      case CompactEvent::didAppear: emitter->onDidAppear({}); return;
      case CompactEvent::willDisappear: emitter->onWillDisappear({}); return;
      case CompactEvent::didDisappear: emitter->onDidDisappear({}); return;
      case CompactEvent::nativeDismissPrevented: emitter->onNativeDismissPrevented({}); return;
      case CompactEvent::dismiss: {
        bool native{false};
        if (readNativeDismiss(ctx.env, ctx.payload, native)) {
          emitter->onDismiss({.isNativeDismiss = native});
        }
        return;
      }
      case CompactEvent::none: return;
    }
  }
};

class OriginalCompactStackPackage final : public Package {
 public:
  explicit OriginalCompactStackPackage(Context context) : Package(context) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<CompactHostDescriptor>(),
            react::concreteComponentDescriptorProvider<CompactScreenDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kStackHostName, std::make_shared<RNSStackHostJSIBinder>()},
            {kStackScreenName, std::make_shared<RNSStackScreenJSIBinder>()}};
  }
  ComponentNapiBinderByString createComponentNapiBinderByName() override {
    return {{kStackScreenName, std::make_shared<CompactViewportBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<CompactStackEventRelay>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalCompactStackPackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalCompactStackPackage>(context);
}
}  // namespace t3::harmony
