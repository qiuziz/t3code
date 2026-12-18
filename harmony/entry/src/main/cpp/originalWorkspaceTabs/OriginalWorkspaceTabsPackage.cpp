#include "OriginalWorkspaceTabsPackage.h"
#include "OriginalWorkspaceTabsEventPolicy.h"
#include "RNOH/generated/components/RNSTabsHostIOSJSIBinder.h"
#include "RNOH/generated/components/RNSTabsScreenIOSJSIBinder.h"
#include <react/renderer/components/t3_original_workspace_tabs/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_workspace_tabs/EventEmitters.h>
#include <react/renderer/components/t3_original_workspace_tabs/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>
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
      const auto screenNode = std::dynamic_pointer_cast<const react::RNSTabsScreenIOSShadowNode>(child);
      if (!screenNode) continue;
      const auto screenProps = std::static_pointer_cast<const react::RNSTabsScreenIOSProps>(screenNode->getProps());
      if (screenProps && screenProps->screenKey == selectedKey) {
        hasExactMatch = true;
        break;
      }
    }
    bool firstAssigned = false;
    for (const auto& child : children) {
      const auto screenNode = std::dynamic_pointer_cast<const react::RNSTabsScreenIOSShadowNode>(child);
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
            react::concreteComponentDescriptorProvider<react::RNSTabsScreenIOSComponentDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kOriginalTabsHost, std::make_shared<RNSTabsHostIOSJSIBinder>()},
            {kOriginalTabsScreen, std::make_shared<RNSTabsScreenIOSJSIBinder>()}};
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
