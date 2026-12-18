#include "OriginalSidebarDockPackage.h"
#include "SidebarDockEventPolicy.h"
#include "RNOH/generated/components/ViewManagerAdapter_T3NativeControls_SidebarTabBarJSIBinder.h"
#include <react/renderer/components/t3_original_sidebar_dock/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_sidebar_dock/EventEmitters.h>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;
using Emitter = react::ViewManagerAdapter_T3NativeControls_SidebarTabBarEventEmitter;
class SidebarDockEvents final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    const auto kind = sidebarEvent(event.shadowViewRegistry->getComponentName(event.tag), event.eventName);
    if (kind == SidebarEvent::none) return;
    const auto e = event.shadowViewRegistry->getEventEmitter<Emitter>(event.tag);
    if (!e) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (!payload.isObject()) return;
    if (kind == SidebarEvent::compose) {
      if (payload.empty()) e->onCompose({});
      return;
    }
    const auto* tab = payload.get_ptr("tab");
    if (payload.size() == 1 && tab && tab->isString() && validSidebarTab(tab->getString())) {
      e->onSelectionChange({tab->getString()});
    }
  }
};
class OriginalSidebarDockPackage final : public Package {
 public:
  explicit OriginalSidebarDockPackage(Context ctx) : Package(ctx) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<
      react::ViewManagerAdapter_T3NativeControls_SidebarTabBarComponentDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kSidebarView, std::make_shared<ViewManagerAdapter_T3NativeControls_SidebarTabBarJSIBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<SidebarDockEvents>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalSidebarDockPackage(rnoh::Package::Context ctx) {
  return std::make_shared<OriginalSidebarDockPackage>(ctx);
}
}  // namespace t3::harmony
