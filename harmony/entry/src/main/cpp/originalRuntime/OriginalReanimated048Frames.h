#pragma once
#include "RNOH/RNInstance.h"
#include "RNOH/VSyncListener.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <reanimated/Tools/PlatformDepMethodsHolder.h>
#include <chrono>
#include <vector>

#if !defined(__OHOS__)
#error "Reanimated 4.8 frame provider requires OHOS"
#endif

namespace t3::harmony::original {
inline double originalReanimated048Timestamp() {
  return std::chrono::duration<double,std::milli>(
    std::chrono::steady_clock::now().time_since_epoch()).count();
}
class OriginalReanimated048Frames final : public std::enable_shared_from_this<OriginalReanimated048Frames> {
 public:
  using Callback=std::function<void(double)>;
  OriginalReanimated048Frames(rnoh::RNInstance::SafeWeak owner,rnoh::TaskExecutor::Weak executor)
    : owner_(std::move(owner)),executor_(std::move(executor)),vsync_(std::make_shared<rnoh::VSyncListener>("T3Reanimated048")) {}
  void request(Callback callback) {
    onMain([callback=std::move(callback)](auto& self) mutable {
      self.pending_.push_back(std::move(callback));
      if (self.armed_) return;
      self.armed_=true;
      self.vsync_->requestFrame([weak=self.weak_from_this()](long long nanos) {
        if (auto s=weak.lock()) s->onMain([nanos](auto& active) {
          active.armed_=false;
          auto callbacks=std::exchange(active.pending_,{});
          for (auto& cb:callbacks) {
            if (!active.owner_.lock()) break;
            cb(static_cast<double>(nanos)/1000000.0);
          }
        });
      });
    });
  }
 private:
  void onMain(std::function<void(OriginalReanimated048Frames&)> action) {
    auto task=[weak=weak_from_this(),action=std::move(action)] {
      if (auto s=weak.lock();s && s->owner_.lock()) action(*s);
    };
    if (auto ex=executor_.lock()) {
      if (ex->isOnTaskThread(rnoh::TaskThread::MAIN)) task();
      else ex->runTask(rnoh::TaskThread::MAIN,std::move(task));
    }
  }
  rnoh::RNInstance::SafeWeak owner_;
  rnoh::TaskExecutor::Weak executor_;
  std::shared_ptr<rnoh::VSyncListener> vsync_;
  bool armed_=false;
  std::vector<Callback> pending_;
};
inline void installOriginalReanimated048Frames(reanimated::PlatformDepMethodsHolder& holder,
  rnoh::RNInstance::SafeWeak owner,rnoh::TaskExecutor::Weak executor) {
  auto frames=std::make_shared<OriginalReanimated048Frames>(std::move(owner),std::move(executor));
  holder.requestRender=[frames](OriginalReanimated048Frames::Callback callback) {
    frames->request(std::move(callback));
  };
  holder.getAnimationTimestamp=originalReanimated048Timestamp;
}
}
