#pragma once

#include "RNOH/RNInstance.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <reanimated/Tools/PlatformDepMethodsHolder.h>
#include <react/renderer/scheduler/Scheduler.h>
#include <react/renderer/uimanager/UIManager.h>
#include <stdexcept>
#include <utility>

#if !defined(__OHOS__)
#error "OriginalReanimated048FabricSync must use the Harmony native target"
#endif

namespace t3::harmony::original {

// Same-instance Fabric writes on RNOH MAIN; do not re-queue a synchronous
// operation to another executor, coerce Android buffers, or expose it to JS.
inline reanimated::SynchronouslyUpdateUIPropsFunction makeOriginalReanimated048SyncProps(
    rnoh::RNInstance::SafeWeak owner,
    rnoh::TaskExecutor::Weak executor) {
  return [owner = std::move(owner), executor = std::move(executor)](
             facebook::react::Tag tag, const folly::dynamic& props) {
    const auto taskExecutor = executor.lock();
    if (!taskExecutor || !taskExecutor->isOnTaskThread(rnoh::TaskThread::MAIN)) {
      throw std::runtime_error("Reanimated Fabric sync update is not on its Harmony MAIN lane");
    }
    const auto instance = owner.lock();
    if (!instance || tag <= 0 || !props.isObject()) {
      throw std::runtime_error("Reanimated Fabric sync update has no live owner/tag/props");
    }
    instance->synchronouslyUpdateViewOnUIThread(tag, props);
  };
}

// Reanimated 4.8's real initializeFabric() dereferences the UIManager delegate
// as Scheduler and looks up this registry key. Reject a different/missing
// Fabric pair rather than substituting an unmounted fake UI manager.
inline std::shared_ptr<facebook::react::UIManager> requireOriginalReanimated048Fabric(
    const std::shared_ptr<facebook::react::Scheduler>& scheduler) {
  if (!scheduler) throw std::runtime_error("Reanimated requires the owning Fabric Scheduler");
  const auto manager = scheduler->getUIManager();
  if (!manager || static_cast<const void*>(manager->getDelegate()) != static_cast<const void*>(scheduler.get())) {
    throw std::runtime_error("Reanimated must use the matching RNOH UIManager delegate");
  }
  const auto context = scheduler->getContextContainer();
  if (!context || context->at<std::weak_ptr<const facebook::react::ComponentDescriptorRegistry>>(
                      "ComponentDescriptorRegistry_DO_NOT_USE_PRETTY_PLEASE").expired()) {
    throw std::runtime_error("Reanimated requires a live Fabric descriptor registry");
  }
  return manager;
}

} // namespace t3::harmony::original
