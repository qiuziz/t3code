#include "OriginalWorkspaceHeaderPackage.h"
#include "WorkspaceHeaderEventPolicy.h"
#include "RNOH/generated/components/RNSStackHeaderConfigIOSJSIBinder.h"
#include "RNOH/generated/components/RNSStackHeaderItemIOSJSIBinder.h"
#include "RNOH/generated/components/RNSStackHeaderItemSpacerIOSJSIBinder.h"
#include <react/renderer/components/t3_original_workspace_header/ComponentDescriptors.h>
#include <react/renderer/components/t3_original_workspace_header/EventEmitters.h>
#include <react/renderer/components/t3_original_workspace_header/Props.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;

// The original iOS root/item are interfaceOnly, with Obj-C layout and UIKit
// handling. Keep the generated original props and EventEmitters, but register
// concrete Harmony shadow descriptors for the actual React children.
using HeaderConfigNode = react::ConcreteViewShadowNode<
    kV5HeaderConfig, react::RNSStackHeaderConfigIOSProps, react::RNSStackHeaderConfigIOSEventEmitter>;
using HeaderItemNode = react::ConcreteViewShadowNode<
    kV5HeaderItem, react::RNSStackHeaderItemIOSProps, react::RNSStackHeaderItemIOSEventEmitter>;
using HeaderConfigDescriptor = react::ConcreteComponentDescriptor<HeaderConfigNode>;
using HeaderItemDescriptor = react::ConcreteComponentDescriptor<HeaderItemNode>;

class V5HeaderEventRelay final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry ||
        !isScopedV5HeaderPress(event.shadowViewRegistry->getComponentName(event.tag), event.eventName)) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<react::RNSStackHeaderItemIOSEventEmitter>(event.tag);
    if (emitter) emitter->onHeaderItemPress({});
    // No fabricated menu/title-menu callbacks. Actual custom React children
    // keep their own event handlers; ArkTS never emits this on their behalf.
  }
};

class OriginalWorkspaceHeaderPackage final : public Package {
 public:
  explicit OriginalWorkspaceHeaderPackage(Context context) : Package(context) {}
  std::vector<react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {react::concreteComponentDescriptorProvider<HeaderConfigDescriptor>(),
            react::concreteComponentDescriptorProvider<HeaderItemDescriptor>(),
            react::concreteComponentDescriptorProvider<react::RNSStackHeaderItemSpacerIOSComponentDescriptor>()};
  }
  ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {{kV5HeaderConfig, std::make_shared<RNSStackHeaderConfigIOSJSIBinder>()},
            {kV5HeaderItem, std::make_shared<RNSStackHeaderItemIOSJSIBinder>()},
            {kV5HeaderSpacer, std::make_shared<RNSStackHeaderItemSpacerIOSJSIBinder>()}};
  }
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<V5HeaderEventRelay>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalWorkspaceHeaderPackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalWorkspaceHeaderPackage>(context);
}
}  // namespace t3::harmony
