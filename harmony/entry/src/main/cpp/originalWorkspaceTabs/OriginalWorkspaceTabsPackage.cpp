#include "OriginalWorkspaceTabsPackage.h"
#include "OriginalWorkspaceTabsEventPolicy.h"
#include "RNOH/BaseComponentNapiBinder.h"
#include "RNOH/generated/components/RNSTabsHostIOSJSIBinder.h"
#include "RNOH/generated/components/RNSTabsScreenIOSJSIBinder.h"
#include <react/renderer/components/t3_original_workspace_tabs/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_workspace_tabs/EventEmitters.h>
#include <react/renderer/components/t3_original_workspace_tabs/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>
#include <react/renderer/graphics/Size.h>
#include <cmath>
#include <cstdint>
#include <limits>
#include <optional>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;
using HostEmitter = react::RNSTabsHostIOSEventEmitter;
using ScreenEmitter = react::RNSTabsScreenIOSEventEmitter;
using TabOrigin = HostEmitter::OnTabSelectedActionOrigin;
using RejectReason = HostEmitter::OnTabSelectionRejectedRejectionReason;

// The original host spec is interfaceOnly: its UIKit descriptor injects
// RCTImageLoader into native state. This ArkUI host uses generated props,
// typed events and Yoga, with no UIKit loader or hidden native bridge.
using TabsHostNode = react::ConcreteViewShadowNode<
    kOriginalTabsHost, react::RNSTabsHostIOSProps, HostEmitter>;

// Widefold expanded mode pads Tabs on the right for the floating vertical rail.
// Mirror OriginalSplitColumnNode / CompactScreenNode so each RNSTabsScreenIOS
// Yoga root tracks the actual ArkUI TabContent viewport instead of overflowing.
struct NativeTabsScreenState {
  react::Size frame{};
  uint32_t sequence{};
};
using OriginalTabsScreenBase = react::ConcreteViewShadowNode<
    kOriginalTabsScreen, react::RNSTabsScreenIOSProps, ScreenEmitter, NativeTabsScreenState>;

class OriginalTabsScreenNode final : public OriginalTabsScreenBase {
 public:
  using OriginalTabsScreenBase::OriginalTabsScreenBase;
  static react::ShadowNodeTraits BaseTraits() {
    auto traits = OriginalTabsScreenBase::BaseTraits();
    traits.set(react::ShadowNodeTraits::Trait::RootNodeKind);
    return traits;
  }
};

class OriginalTabsScreenDescriptor final : public react::ConcreteComponentDescriptor<OriginalTabsScreenNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& node) const override {
    auto& screen = static_cast<OriginalTabsScreenNode&>(node);
    const auto& size = screen.getStateData().frame;
    if (size.width > 0 && size.height > 0) screen.setSize(size);
    ConcreteComponentDescriptor::adopt(node);
  }
};

bool readTabMeasure(napi_env env, napi_value object, const char* name, double& out) {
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

class OriginalTabsScreenFrameBinder final : public BaseComponentNapiBinder {
 public:
  napi_value createState(napi_env env, react::ShadowView const shadowView) override {
    auto result = ArkJS(env).createObjectBuilder();
    const auto state = std::dynamic_pointer_cast<const OriginalTabsScreenNode::ConcreteState>(shadowView.state);
    if (state) {
      const auto data = state->getData();
      return result.addProperty("measuredWidth", data.frame.width)
          .addProperty("measuredHeight", data.frame.height)
          .addProperty("measureSequence", static_cast<double>(data.sequence)).build();
    }
    return result.build();
  }
  void updateState(StateUpdateContext const& update) override {
    const auto state = std::dynamic_pointer_cast<const OriginalTabsScreenNode::ConcreteState>(update.state);
    if (!state) return;
    double width = 0, height = 0, seq = 0;
    if (!readTabMeasure(update.env, update.newState, "measuredWidth", width) ||
        !readTabMeasure(update.env, update.newState, "measuredHeight", height) ||
        !readTabMeasure(update.env, update.newState, "measureSequence", seq) ||
        !std::isfinite(width) || !std::isfinite(height) || !std::isfinite(seq) ||
        width <= 0 || height <= 0 || width > 32768 || height > 32768 ||
        seq <= 0 || seq > 4294967295.0) {
      return;
    }
    const NativeTabsScreenState next{{static_cast<react::Float>(width), static_cast<react::Float>(height)},
                                     static_cast<uint32_t>(seq)};
    state->updateState([next](NativeTabsScreenState const& old) -> std::shared_ptr<const NativeTabsScreenState> {
      if (next.sequence <= old.sequence) return nullptr;
      return std::make_shared<const NativeTabsScreenState>(next);
    });
  }
};

// 1:1 iOS UITabBarController touch isolation: only the active RNSTabsScreenIOS
// may receive RNOH C++ TouchEventDispatcher hits; inactive prewarmed tabs
// (including trailing "settings") get PointerEventsMode::None so taps never
// bleed through to hidden tabs.
class TabsHostDescriptor final : public react::ConcreteComponentDescriptor<TabsHostNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(react::ShadowNode& shadowNode) const override {
    ConcreteComponentDescriptor::adopt(shadowNode);
    auto& hostNode = static_cast<TabsHostNode&>(shadowNode);
    const auto hostProps = std::static_pointer_cast<const react::RNSTabsHostIOSProps>(hostNode.getProps());
    if (!hostProps) return;
    const std::string& selectedKey = hostProps->navStateRequest.selectedScreenKey;
    const auto children = hostNode.getChildren();
    bool hasExactMatch = false;
    for (const auto& child : children) {
      const auto screenNode = std::dynamic_pointer_cast<const OriginalTabsScreenNode>(child);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSTabsScreenIOSProps>(screenNode->getProps());
      if (screenProps && screenProps->screenKey == selectedKey) {
        hasExactMatch = true;
        break;
      }
    }
    bool firstAssigned = false;
    for (const auto& child : children) {
      const auto screenNode = std::dynamic_pointer_cast<const OriginalTabsScreenNode>(child);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSTabsScreenIOSProps>(screenNode->getProps());
      if (!screenProps) continue;
      const bool isActive = hasExactMatch ? (screenProps->screenKey == selectedKey) : !firstAssigned;
      if (isActive) firstAssigned = true;
      const auto desired = isActive ? react::PointerEventsMode::Auto : react::PointerEventsMode::None;
      if (screenProps->pointerEvents != desired) {
        auto nextProps = std::make_shared<react::RNSTabsScreenIOSProps>(*screenProps);
        nextProps->pointerEvents = desired;
        auto nextChild = screenNode->clone({.props = nextProps});
        hostNode.replaceChild(*screenNode, nextChild);
      }
    }
  }
};

const folly::dynamic* field(const folly::dynamic& input, const char* key) {
  return input.isObject() ? input.get_ptr(key) : nullptr;
}
std::optional<std::string> str(const folly::dynamic& object, const char* key) {
  const auto* value = field(object, key);
  return value != nullptr && value->isString() && !value->getString().empty()
      ? std::optional<std::string>(value->getString()) : std::nullopt;
}
std::optional<int> generation(const folly::dynamic& object, const char* key) {
  const auto* value = field(object, key);
  if (value == nullptr || (!value->isInt() && !value->isDouble())) return std::nullopt;
  const double n = value->asDouble();
  if (!std::isfinite(n) || std::floor(n) != n || n < 0 ||
      n > std::numeric_limits<int32_t>::max()) return std::nullopt;
  return static_cast<int>(n);
}
std::optional<bool> boolean(const folly::dynamic& object, const char* key) {
  const auto* value = field(object, key);
  return value != nullptr && value->isBool() ? std::optional<bool>(value->getBool()) : std::nullopt;
}
std::optional<TabOrigin> origin(std::string_view s) {
  if (s == "user") return TabOrigin::User;
  if (s == "programmaticJs") return TabOrigin::ProgrammaticJs;
  if (s == "programmaticNative") return TabOrigin::ProgrammaticNative;
  if (s == "implicit") return TabOrigin::Implicit;
  return std::nullopt;
}
std::optional<RejectReason> rejection(std::string_view s) {
  if (s == "stale") return RejectReason::Stale;
  if (s == "repeated") return RejectReason::Repeated;
  return std::nullopt;
}

void emitHost(const HostEmitter& emitter, WorkspaceTabEvent kind, const folly::dynamic& data) {
  const auto selected = str(data, "selectedScreenKey");
  const auto counter = generation(data, "provenance");
  if (!selected || !counter) return;
  switch (kind) {
    case WorkspaceTabEvent::selected: {
      const auto repeated = boolean(data, "isRepeated");
      const auto effect = boolean(data, "hasTriggeredSpecialEffect");
      const auto raw = str(data, "actionOrigin");
      const auto actor = raw ? origin(*raw) : std::nullopt;
      if (repeated && effect && actor) {
        emitter.onTabSelected({*selected, *counter, *repeated, *effect, *actor});
      }
      return;
    }
    case WorkspaceTabEvent::rejected: {
      const auto key = str(data, "rejectedScreenKey");
      const auto base = generation(data, "rejectedBaseProvenance");
      const auto raw = str(data, "rejectionReason");
      const auto reason = raw ? rejection(*raw) : std::nullopt;
      if (key && base && reason) {
        emitter.onTabSelectionRejected({*selected, *counter, *key, *base, *reason});
      }
      return;
    }
    case WorkspaceTabEvent::prevented: {
      const auto key = str(data, "preventedScreenKey");
      if (key) emitter.onTabSelectionPrevented({*selected, *counter, *key});
      return;
    }
    case WorkspaceTabEvent::more:
      emitter.onMoreTabSelected({*selected, *counter});
      return;
    default: return;
  }
}

class OriginalTabsRelay final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& ctx) override {
    if (!ctx.shadowViewRegistry) return;
    const auto type = ctx.shadowViewRegistry->getComponentName(ctx.tag);
    const auto event = workspaceTabEventFor(type, ctx.eventName);
    if (event == WorkspaceTabEvent::none) return;
    if (workspaceTabHostEvent(event)) {
      const auto emitter = ctx.shadowViewRegistry->getEventEmitter<HostEmitter>(ctx.tag);
      if (emitter && ctx.payload != nullptr) {
        // ArkTS emits fixed native payload classes. The generated Fabric
        // events get only validated primitives and enumerations, not a
        // forwarded arbitrary context or a wrong sibling's emitter.
        emitHost(*emitter, event, ArkJS(ctx.env).getDynamic(ctx.payload));
      }
      return;
    }
    const auto emitter = ctx.shadowViewRegistry->getEventEmitter<ScreenEmitter>(ctx.tag);
    if (!emitter) return;
    switch (event) {
      case WorkspaceTabEvent::willAppear: emitter->onWillAppear({}); return;
      case WorkspaceTabEvent::didAppear: emitter->onDidAppear({}); return;
      case WorkspaceTabEvent::willDisappear: emitter->onWillDisappear({}); return;
      case WorkspaceTabEvent::didDisappear: emitter->onDidDisappear({}); return;
      default: return;
    }
  }
};

class OriginalWorkspaceTabsPackage final : public Package {
 public:
  explicit OriginalWorkspaceTabsPackage(Context context) : Package(context) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<TabsHostDescriptor>(),
            react::concreteComponentDescriptorProvider<OriginalTabsScreenDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kOriginalTabsHost, std::make_shared<RNSTabsHostIOSJSIBinder>()},
            {kOriginalTabsScreen, std::make_shared<RNSTabsScreenIOSJSIBinder>()}};
  }
  ComponentNapiBinderByString createComponentNapiBinderByName() override {
    return {{kOriginalTabsScreen, std::make_shared<OriginalTabsScreenFrameBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<OriginalTabsRelay>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalWorkspaceTabsPackage(rnoh::Package::Context ctx) {
  return std::make_shared<OriginalWorkspaceTabsPackage>(ctx);
}
}  // namespace t3::harmony
