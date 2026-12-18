#pragma once

#include "OriginalReanimated048Frames.h"
#include <reanimated/NativeModules/ReanimatedModuleProxy.h>
#include <reanimated/Tools/FeatureFlags.h>
#include <worklets/Tools/RNRuntimeStatus.h>
#include <atomic>
#include <stdexcept>
#include <vector>

namespace t3::harmony::original {

// Harmony equivalent of original REANodesManager's main-loop frame + idle
// drain. It is independent of the Worklets RAF queue; only the owning real
// Reanimated proxy is allowed to flush. No API accepts a JS-supplied pointer.
class OriginalReanimated048FrameFlush final
    : public std::enable_shared_from_this<OriginalReanimated048FrameFlush> {
 public:
  using Callback = std::function<void(double)>;
  OriginalReanimated048FrameFlush(
      rnoh::RNInstance::SafeWeak owner, rnoh::TaskExecutor::Weak executor,
      std::weak_ptr<worklets::RNRuntimeStatus> workletsLifetime)
      : owner_(std::move(owner)), executor_(std::move(executor)), lifetime_(std::move(workletsLifetime)),
        vsync_(std::make_shared<rnoh::VSyncListener>("T3Reanimated048Flush")) {
    static_assert(!reanimated::StaticFeatureFlags::getFlag("USE_ANIMATION_BACKEND"),
        "The original animation backend uses its own frame clock; do not drive two backends");
  }

  void bindOnJs(const std::shared_ptr<reanimated::ReanimatedModuleProxy>& proxy) {
    const auto executor = executor_.lock();
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS) || !proxy ||
        bound_.load(std::memory_order_acquire) || !alive()) {
      throw std::runtime_error("Original Reanimated 4.8 requires one owning JS-to-MAIN frame binding");
    }
    proxy_ = proxy;
    // One write, before the callbacks are published. Readers never race a
    // weak_ptr assignment, even while native teardown revokes their work.
    bound_.store(true, std::memory_order_release);
  }

  void close() noexcept { active_.store(false, std::memory_order_release); }

  void request(Callback callback) {
    if (!callback) return;
    runOnMain([callback = std::move(callback)](auto& s) mutable {
      s.pending_.emplace_back(std::move(callback));
      if (s.armed_) return;
      s.armed_ = true;
      s.vsync_->requestFrame([weak = s.weak_from_this()](long long nanos) {
        if (auto active = weak.lock()) active->runOnMain([nanos](auto& current) { current.frame(nanos); });
      });
    });
  }

  void maybeFlushIdle() {
    const auto executor = executor_.lock();
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::MAIN) || !admitted()) return;
    if (!armed_ && !inFrame_) flushOnMain();
  }

 private:
  struct FlagScope {
    explicit FlagScope(bool& b) : b_(b) { b_ = true; }
    ~FlagScope() { b_ = false; }
    bool& b_;
  };

  bool alive() const {
    if (!active_.load(std::memory_order_acquire) || !owner_.lock()) return false;
    auto status = lifetime_.lock();
    if (!status) return false;
    bool peerAlive = false;
    status->runWhileLocked([&](bool dead) { peerAlive = !dead; });
    return peerAlive;
  }
  bool admitted() const {
    return bound_.load(std::memory_order_acquire) && alive();
  }
  void runOnMain(std::function<void(OriginalReanimated048FrameFlush&)> callback) {
    auto task = [weak = weak_from_this(), callback = std::move(callback)] {
      if (auto s = weak.lock(); s && s->admitted()) callback(*s);
    };
    if (auto executor = executor_.lock()) {
      if (executor->isOnTaskThread(rnoh::TaskThread::MAIN)) task();
      else executor->runTask(rnoh::TaskThread::MAIN, std::move(task));
    }
  }
  void frame(long long nanoseconds) {
    FlagScope executingFrame(inFrame_);
    armed_ = false;
    auto callbacks = std::exchange(pending_, {});
    const auto timestamp = static_cast<double>(nanoseconds) / 1'000'000.0;
    for (auto& callback : callbacks) {
      if (!admitted()) return;
      callback(timestamp);
    }
    // Original REANodesManager flushes once after the callback batch, even
    // when a callback has requested the next frame.
    flushOnMain();
  }
  void flushOnMain() {
    if (flushing_ || !admitted()) return;
    const auto real = proxy_.lock();
    if (!real) return;
    FlagScope doingFlush(flushing_);
    real->performOperations();
  }

  rnoh::RNInstance::SafeWeak owner_;
  rnoh::TaskExecutor::Weak executor_;
  std::weak_ptr<worklets::RNRuntimeStatus> lifetime_;
  std::shared_ptr<rnoh::VSyncListener> vsync_;
  std::weak_ptr<reanimated::ReanimatedModuleProxy> proxy_;
  std::atomic_bool bound_{false};
  std::atomic_bool active_{true};
  // All following state lives only on the owning RNOH MAIN lane.
  bool armed_ = false;
  bool inFrame_ = false;
  bool flushing_ = false;
  std::vector<Callback> pending_;
};
} // namespace t3::harmony::original
