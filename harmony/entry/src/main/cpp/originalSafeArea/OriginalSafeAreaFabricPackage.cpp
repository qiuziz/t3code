#include "OriginalSafeAreaFabricPackage.h"
#include "RNOH/generated/BaseT3OriginalSafeAreaPackage.h"
#include <react/renderer/components/t3_original_safe_area/EventEmitters.h>
#include <cmath>

namespace t3::harmony {
namespace {
using namespace rnoh;
namespace react = facebook::react;

constexpr char kProvider[] = "RNCSafeAreaProvider";
constexpr char kInsetsChange[] = "insetsChange";
constexpr double kMaxLayout = 65536;

bool readNonnegative(const folly::dynamic& record, const char* name, double& result) {
  if (!record.isObject()) return false;
  const auto* field = record.get_ptr(name);
  if (field == nullptr || (!field->isInt() && !field->isDouble())) return false;
  const auto value = field->asDouble();
  if (!std::isfinite(value) || value < 0 || value > kMaxLayout) return false;
  result = value;
  return true;
}

template <typename Insets>
bool readInsets(const folly::dynamic& value, const char* key, Insets& result) {
  const auto* record = value.get_ptr(key);
  return record != nullptr &&
      readNonnegative(*record, "top", result.top) && readNonnegative(*record, "right", result.right) &&
      readNonnegative(*record, "bottom", result.bottom) && readNonnegative(*record, "left", result.left);
}

template <typename Insets, typename Frame>
bool fits(const Insets& insets, const Frame& frame) {
  return insets.top + insets.bottom < frame.height && insets.left + insets.right < frame.width;
}

class SafeAreaInsetsEventRelay final : public EventEmitRequestHandler {
 public:
  void handleEvent(Context const& ctx) override {
    if (!ctx.shadowViewRegistry || ctx.payload == nullptr || ctx.eventName != kInsetsChange) return;
    try {
      if (ctx.shadowViewRegistry->getComponentName(ctx.tag) != kProvider) return;
      const auto emitter = ctx.shadowViewRegistry->getEventEmitter<react::RNCSafeAreaProviderEventEmitter>(ctx.tag);
      if (!emitter) return;
      const auto value = ArkJS(ctx.env).getDynamic(ctx.payload);
      if (!value.isObject()) return;
      const auto* frame = value.get_ptr("frame");
      react::RNCSafeAreaProviderEventEmitter::OnInsetsChange event{};
      if (frame == nullptr ||
          !readNonnegative(*frame, "x", event.frame.x) || !readNonnegative(*frame, "y", event.frame.y) ||
          !readNonnegative(*frame, "width", event.frame.width) || !readNonnegative(*frame, "height", event.frame.height) ||
          event.frame.x != 0 || event.frame.y != 0 || event.frame.width <= 0 || event.frame.height <= 0 ||
          !readInsets(value, "insets", event.insets) ||
          !readInsets(value, "verticalCornerAdaptedInsets", event.verticalCornerAdaptedInsets) ||
          !readInsets(value, "horizontalCornerAdaptedInsets", event.horizontalCornerAdaptedInsets) ||
          !fits(event.insets, event.frame) || !fits(event.verticalCornerAdaptedInsets, event.frame) ||
          !fits(event.horizontalCornerAdaptedInsets, event.frame)) return;
      emitter->onInsetsChange(event);
    } catch (...) {
      // The underlying Fabric tag can retire while its native event is queued.
    }
  }
};

class OriginalSafeAreaFabricPackage final : public BaseT3OriginalSafeAreaPackage {
 public:
  explicit OriginalSafeAreaFabricPackage(Context context) : BaseT3OriginalSafeAreaPackage(context) {}
  EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    // Keep the genuine 5.11.1 codegen descriptor/binder, but replace the generic
    // event dispatcher with the exact typed provider event and validated payload.
    return {std::make_shared<SafeAreaInsetsEventRelay>()};
  }
};
}  // namespace

std::shared_ptr<rnoh::Package> makeOriginalSafeAreaFabricPackage(rnoh::Package::Context context) {
  return std::make_shared<OriginalSafeAreaFabricPackage>(context);
}
}  // namespace t3::harmony
