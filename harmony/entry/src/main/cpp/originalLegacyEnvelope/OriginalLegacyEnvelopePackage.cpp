#include "OriginalLegacyEnvelopePackage.h"
#include "OriginalLegacyEnvelopeEventPolicy.h"
#include "RNOH/BaseComponentNapiBinder.h"
#include "RNOH/generated/components/RNSScreenJSIBinder.h"
#include "RNOH/generated/components/RNSScreenStackJSIBinder.h"
#include "RNOH/generated/components/RNSScreenStackHeaderConfigJSIBinder.h"
#include "RNOH/generated/components/RNSScreenStackHeaderSubviewJSIBinder.h"
#include <react/renderer/components/t3_original_legacy_envelope/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_legacy_envelope/ShadowNodes.h>
#include <react/renderer/components/t3_original_legacy_envelope/EventEmitters.h>
#include <react/renderer/components/t3_original_legacy_envelope/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>
#include <react/renderer/graphics/Size.h>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;

struct LegacyBodyState {
  react::Size frame{};
  uint32_t sequence{};
};
using LegacyScreenBase = react::ConcreteViewShadowNode<
    kLegacyEnvelopeScreen, react::RNSScreenProps, react::RNSScreenEventEmitter, LegacyBodyState>;

class LegacyScreen final : public LegacyScreenBase {
 public:
  using LegacyScreenBase::LegacyScreenBase;
  static react::ShadowNodeTraits BaseTraits() {
    auto traits = LegacyScreenBase::BaseTraits();
    traits.set(react::ShadowNodeTraits::Trait::RootNodeKind);
    return traits;
  }
};

class LegacyScreenDescriptor final : public react::ConcreteComponentDescriptor<LegacyScreen> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& node) const override {
    auto& screen = static_cast<LegacyScreen&>(node);
    const auto size = screen.getStateData().frame;
    // Preserve the real React scene and lay it out in the viewport below the
    // native header; don't stretch a rendered route beneath an opaque title bar.
    if (size.width > 0 && size.height > 0) screen.setSize(size);
    ConcreteComponentDescriptor::adopt(node);
  }
};

using LegacyHeaderNode = react::ConcreteViewShadowNode<
    kLegacyEnvelopeHeader, react::RNSScreenStackHeaderConfigProps, react::RNSScreenStackHeaderConfigEventEmitter>;
using LegacyHeaderSubviewNode = react::ConcreteViewShadowNode<
    kLegacyEnvelopeHeaderSubview, react::RNSScreenStackHeaderSubviewProps, react::RNSScreenStackHeaderSubviewEventEmitter>;
using LegacyHeaderDescriptor = react::ConcreteComponentDescriptor<LegacyHeaderNode>;
using LegacyHeaderSubviewDescriptor = react::ConcreteComponentDescriptor<LegacyHeaderSubviewNode>;

// 1:1 iOS UINavigationController touch isolation for the legacy RNSScreenStack:
// only the topmost active (activityState == 2) RNSScreen may receive RNOH C++
// hits; underlying and preloaded screens get PointerEventsMode::None.
class LegacyStackDescriptor final : public react::ConcreteComponentDescriptor<react::RNSScreenStackShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& shadowNode) const override {
    ConcreteComponentDescriptor::adopt(shadowNode);
    auto& hostNode = static_cast<react::RNSScreenStackShadowNode&>(shadowNode);
    const auto children = hostNode.getChildren();
    int topActiveIdx = -1;
    for (int i = static_cast<int>(children.size()) - 1; i >= 0; --i) {
      const auto screenNode = std::dynamic_pointer_cast<const LegacyScreen>(children[i]);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSScreenProps>(screenNode->getProps());
      if (screenProps && screenProps->activityState == 2.0f) {
        topActiveIdx = i;
        break;
      }
    }
    for (int i = 0; i < static_cast<int>(children.size()); ++i) {
      const auto screenNode = std::dynamic_pointer_cast<const LegacyScreen>(children[i]);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSScreenProps>(screenNode->getProps());
      if (!screenProps) continue;
      const auto desired = (i == topActiveIdx) ? react::PointerEventsMode::Auto : react::PointerEventsMode::None;
      if (screenProps->pointerEvents != desired) {
        auto nextProps = std::make_shared<react::RNSScreenProps>(*screenProps);
        nextProps->pointerEvents = desired;
        auto nextChild = screenNode->clone({.props = nextProps});
        hostNode.replaceChild(*screenNode, nextChild);
      }
    }
  }
};

bool ownNumber(napi_env env, napi_value object, char const* name, double& output) {
  if (!object) return false;
  napi_valuetype type{};
  napi_value key{}, value{};
  bool own{false};
  return napi_typeof(env, object, &type) == napi_ok && type == napi_object &&
      napi_create_string_utf8(env, name, NAPI_AUTO_LENGTH, &key) == napi_ok &&
      napi_has_own_property(env, object, key, &own) == napi_ok && own &&
      napi_get_property(env, object, key, &value) == napi_ok &&
      napi_typeof(env, value, &type) == napi_ok && type == napi_number &&
      napi_get_value_double(env, value, &output) == napi_ok;
}

class LegacyViewportBinder final : public BaseComponentNapiBinder {
 public:
  napi_value createState(napi_env env, react::ShadowView const view) override {
    auto out = ArkJS(env).createObjectBuilder();
    const auto state = std::dynamic_pointer_cast<const LegacyScreen::ConcreteState>(view.state);
    if (!state) return out.build();
    const auto data = state->getData();
    return out.addProperty("bodyWidth", data.frame.width)
        .addProperty("bodyHeight", data.frame.height)
        .addProperty("measureSequence", static_cast<double>(data.sequence)).build();
  }
  void updateState(StateUpdateContext const& update) override {
    const auto state = std::dynamic_pointer_cast<const LegacyScreen::ConcreteState>(update.state);
    if (!state) return;
    double width{}, height{}, sequence{};
    if (!ownNumber(update.env, update.newState, "bodyWidth", width) ||
        !ownNumber(update.env, update.newState, "bodyHeight", height) ||
        !ownNumber(update.env, update.newState, "measureSequence", sequence) ||
        !validLegacyBodyMeasure(width, height, sequence)) return;
    const LegacyBodyState next{{static_cast<react::Float>(width), static_cast<react::Float>(height)},
                               static_cast<uint32_t>(sequence)};
    state->updateState([next](const LegacyBodyState& old) -> react::StateData::Shared {
      if (next.sequence <= old.sequence) return nullptr;
      return std::make_shared<const LegacyBodyState>(next);
    });
  }
};

class LegacyEnvelopeEvents final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& request) override {
    if (!request.shadowViewRegistry) return;
    const auto kind = envelopeEvent(request.shadowViewRegistry->getComponentName(request.tag), request.eventName);
    if (kind == LegacyEnvelopeEvent::none) return;
    if (kind == LegacyEnvelopeEvent::finish) {
      const auto emitter = request.shadowViewRegistry
          ->getEventEmitter<react::RNSScreenStackEventEmitter>(request.tag);
      if (emitter) emitter->onFinishTransitioning({});
      return;
    }
    const auto emitter = request.shadowViewRegistry->getEventEmitter<react::RNSScreenEventEmitter>(request.tag);
    if (!emitter) return;
    switch (kind) {
      case LegacyEnvelopeEvent::willAppear: emitter->onWillAppear({}); return;
      case LegacyEnvelopeEvent::appear: emitter->onAppear({}); return;
      case LegacyEnvelopeEvent::willDisappear: emitter->onWillDisappear({}); return;
      case LegacyEnvelopeEvent::disappear: emitter->onDisappear({}); return;
      case LegacyEnvelopeEvent::headerBack: emitter->onHeaderBackButtonClicked({}); return;
      case LegacyEnvelopeEvent::headerHeight: {
        double height{};
        if (ownNumber(request.env, request.payload, "headerHeight", height) && validLegacyHeaderHeight(height))
          emitter->onHeaderHeightChange({height});
        return;
      }
      default: return;
    }
  }
};

class OriginalLegacyEnvelopePackage final : public Package {
 public:
  explicit OriginalLegacyEnvelopePackage(Context ctx) : Package(ctx) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<LegacyStackDescriptor>(),
            react::concreteComponentDescriptorProvider<LegacyScreenDescriptor>(),
            react::concreteComponentDescriptorProvider<LegacyHeaderDescriptor>(),
            react::concreteComponentDescriptorProvider<LegacyHeaderSubviewDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kLegacyEnvelopeHost, std::make_shared<RNSScreenStackJSIBinder>()},
            {kLegacyEnvelopeScreen, std::make_shared<RNSScreenJSIBinder>()},
            {kLegacyEnvelopeHeader, std::make_shared<RNSScreenStackHeaderConfigJSIBinder>()},
            {kLegacyEnvelopeHeaderSubview, std::make_shared<RNSScreenStackHeaderSubviewJSIBinder>()}};
  }
  ComponentNapiBinderByString createComponentNapiBinderByName() override {
    return {{kLegacyEnvelopeScreen, std::make_shared<LegacyViewportBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<LegacyEnvelopeEvents>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalLegacyEnvelopePackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalLegacyEnvelopePackage>(context);
}
}  // namespace t3::harmony
