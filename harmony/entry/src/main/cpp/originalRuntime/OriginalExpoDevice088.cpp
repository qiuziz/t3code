#include "OriginalExpoDevice088.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include "RNOH/TurboModule.h"
#include <deviceinfo.h>
#include <string_view>
#include <utility>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;
constexpr auto kModuleName = "ExpoDevice";

using NativeText = const char* (*)();

jsi::Value nullableNativeString(jsi::Runtime& runtime, NativeText native) {
  const auto* raw = native(); // A public, non-identifying OS field only.
  if (!raw || !*raw) return jsi::Value::null();
  std::string_view value(raw);
  if (value.find_first_not_of(" \t\r\n") == std::string_view::npos) return jsi::Value::null();
  return jsi::String::createFromUtf8(runtime, std::string(value));
}

// ExpoDevice 58.0.5 src/Device.types.ts. Unknown or unsupported form
// factors are reported as UNKNOWN instead of guessing from display width.
int expoDeviceType(const char* raw) {
  const std::string_view value = raw ? raw : "";
  if (value == "phone") return 1;    // PHONE
  if (value == "tablet") return 2;   // TABLET
  if (value == "2in1") return 3;     // DESKTOP
  if (value == "tv") return 4;       // TV
  return 0;                         // UNKNOWN
}

class OriginalExpoDevice final : public rnoh::TurboModule {
 public:
  explicit OriginalExpoDevice(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(context, kModuleName), owner_(context.safeInstance), executor_(context.taskExecutor) {
    methodMap_["getConstants"] = {0, +[](jsi::Runtime& rt, facebook::react::TurboModule& base,
                                         const jsi::Value*, size_t count) -> jsi::Value {
      auto& self = static_cast<OriginalExpoDevice&>(base);
      self.requireCurrentOwner(rt, count);
      jsi::Object values(rt);
      values.setProperty(rt, "manufacturer", nullableNativeString(rt, OH_GetManufacture));
      values.setProperty(rt, "modelName", nullableNativeString(rt, OH_GetMarketName));
      values.setProperty(rt, "osVersion", nullableNativeString(rt, OH_GetDistributionOSVersion));
      values.setProperty(rt, "deviceType", expoDeviceType(OH_GetDeviceType()));

      // Exact ExpoDevice exports are nullable for these fields. They are not
      // used by the pinned App and must neither trigger an OS query nor get
      // populated by an invented value. No public emulator/physical fact
      // exists here: deliberately omit isDevice (never supply true or false).
      constexpr const char* unset[] = {"brand", "modelId", "designName", "productName",
        "deviceYearClass", "totalMemory", "supportedCpuArchitectures", "osName",
        "osBuildId", "osInternalBuildId", "osBuildFingerprint", "platformApiLevel", "deviceName"};
      for (const auto* name : unset) values.setProperty(rt, name, jsi::Value::null());
      return jsi::Value(std::move(values));
    }};
  }

 private:
  void requireCurrentOwner(jsi::Runtime& runtime, size_t count) {
    const auto executor = executor_.lock();
    const auto instance = owner_.lock();
    if (count != 0 || !executor || !executor->isOnTaskThread(rnoh::TaskThread::JS) || !instance ||
        (runtime_ && runtime_ != &runtime)) {
      throw jsi::JSError(runtime, "ExpoDevice requires its current owner's React runtime");
    }
    runtime_ = &runtime; // identity check only; never dereferenced or exported.
  }

  rnoh::RNInstance::SafeWeak owner_;
  rnoh::TaskExecutor::Weak executor_;
  jsi::Runtime* runtime_ = nullptr; // accessed only on the actual owning JS executor.
};

class OriginalExpoDeviceFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor || !context.jsInvoker) return nullptr;
    return std::make_shared<OriginalExpoDevice>(std::move(context));
  }
};

class OriginalExpoDevicePackage final : public rnoh::Package {
 public:
  explicit OriginalExpoDevicePackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoDeviceFactory>();
  }
};
} // namespace

rnoh::Package::Shared makeOriginalExpoDevice088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoDevicePackage>(std::move(context));
}
} // namespace t3::harmony::original
