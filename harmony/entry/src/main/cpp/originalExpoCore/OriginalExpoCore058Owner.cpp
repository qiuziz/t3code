#include "RNOH/Package.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include "OriginalExpoCore058OwnerFactory.h"

#include <cstdint>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <unordered_map>
#include <utility>

namespace t3::harmony::original {

namespace {

using Id = expo::SharedObject::ObjectId;

class OriginalAppExpoOwner final {
 public:
  OriginalAppExpoOwner(rnoh::RNInstance::SafeWeak owner, rnoh::TaskExecutor::Weak executor)
      : instance_(std::move(owner)), executor_(std::move(executor)) {}

  bool owns(jsi::Runtime& runtime) {
    const auto executor = executor_.lock();
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS)) return false;
    const auto owner = instance_.lock();
    if (!owner) return false;
    std::lock_guard lock(mutex_);
    // An Expo module's first install is delivered through the RNOH provider on
    // this owner's executor. Do not rebind after a reload to a different runtime.
    if (runtime_ == nullptr) runtime_ = &runtime;
    return runtime_ == &runtime;
  }

  // No mounted adapter in this profile issues NativeState today. Keep the
  // destruction protocol owner-local rather than installing Web's fake release
  // or accepting a foreign numeric ID. New native adapters must explicitly put
  // their sanctioned object here before returning a JS NativeState handle.
  bool track(Id id, std::shared_ptr<void> object) {
    if (id == 0 || !object) return false;
    std::lock_guard lock(mutex_);
    return resources_.try_emplace(id, std::move(object)).second;
  }

  void release(Id id) noexcept {
    std::shared_ptr<void> owned;
    {
      std::lock_guard lock(mutex_);
      const auto it = resources_.find(id);
      if (it == resources_.end()) return; // Unknown ID or already released, never act outside this owner.
      owned = std::move(it->second);
      resources_.erase(it);
    }
    // Release outside the lock. No JS or foreign owner calls from a finalizer.
    owned.reset();
  }

 private:
  rnoh::RNInstance::SafeWeak instance_;
  rnoh::TaskExecutor::Weak executor_;
  std::mutex mutex_;
  jsi::Runtime* runtime_ = nullptr; // identity only, not dereferenced
  std::unordered_map<Id, std::shared_ptr<void>> resources_;
};

template <typename T>
bool sameOwner(const std::shared_ptr<T>& a, const std::shared_ptr<T>& b) {
  return a && b && a.get() == b.get() && !a.owner_before(b) && !b.owner_before(a);
}

class OriginalExpoOwnerSlot final {
 public:
  std::shared_ptr<OriginalExpoRuntimeAuthority> acquire(
      const rnoh::RNInstance::SafeWeak& candidate, const rnoh::TaskExecutor::Shared& executor) {
    // Check the actual factory's executor before upgrading any weak instance.
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS)) return nullptr;
    const auto instance = candidate.lock();
    if (!instance) return nullptr;

    // SafeWeak::lock returns an ordinary retained shared_ptr (no framework lock).
    // No JS call or scheduler dispatch occurs under this slot mutex.
    std::lock_guard guard(mutex_);
    if (authority_) {
      if (!sameOwner(instance_.lock(), instance) || !sameOwner(executor_.lock(), executor)) return nullptr;
      return authority_;
    }
    const auto scoped = std::make_shared<OriginalAppExpoOwner>(candidate, executor);
    auto authority = std::make_shared<OriginalExpoRuntimeAuthority>();
    authority->isCurrentOwner = [scoped](jsi::Runtime& runtime) { return scoped->owns(runtime); };
    authority->releaseSharedObject = [scoped](Id id) { scoped->release(id); };
    // Actual SidebarTabBar descriptor is exposed by the gated Harmony adapter.
    // Do not synthesize unrelated or unsupported Expo view configurations.
    authority->viewConfig = [](jsi::Runtime&, const std::string&, const std::string&) {
      return jsi::Value::null();
    };
    instance_ = candidate;
    executor_ = executor;
    authority_ = std::move(authority);
    return authority_;
  }

 private:
  std::mutex mutex_;
  rnoh::RNInstance::SafeWeak instance_;
  rnoh::TaskExecutor::Weak executor_;
  std::shared_ptr<OriginalExpoRuntimeAuthority> authority_;
};

} // namespace

rnoh::Package::Shared makeBoundOriginalExpoCore058Package(rnoh::Package::Context ctx) {
  // No owner lookup, TurboModule query or Android-style global singleton here.
  const auto slot = std::make_shared<OriginalExpoOwnerSlot>();
  return makeOriginalExpoCore058Package(std::move(ctx),
      [slot](const rnoh::RNInstance::SafeWeak& instance, const rnoh::TaskExecutor::Shared& executor) {
        return slot->acquire(instance, executor);
      });
}

} // namespace t3::harmony::original
