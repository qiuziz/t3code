#pragma once

#include "RNOH/RNInstance.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <jsi/jsi.h>
#include <memory>
#include <optional>

namespace worklets {
class RNRuntimeStatus;
class UIScheduler;
class WorkletRuntime;
}

namespace t3::harmony::original {

// Native peer handoff only. No global key, reusable RN number or exposed raw VM.
struct StartedWorkletsUiOwner {
  std::weak_ptr<worklets::WorkletRuntime> uiRuntime;
  std::weak_ptr<worklets::UIScheduler> uiScheduler;
  std::weak_ptr<worklets::RNRuntimeStatus> rnLifetime;
};

[[nodiscard]] std::optional<StartedWorkletsUiOwner> resolveStartedOriginalWorkletsUiOwner(
    const rnoh::RNInstance::SafeWeak& nativeOwner,
    const std::shared_ptr<rnoh::TaskExecutor>& nativeExecutor,
    facebook::jsi::Runtime& rnRuntime,
    const facebook::jsi::Object& originalRnghHolder);

} // namespace t3::harmony::original
