#include "RNOH/Package.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include "OriginalExpoCore058OwnerFactory.h"

#include <cstdint>
#include <initializer_list>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <utility>

namespace t3::harmony::original {

namespace {

using Id = expo::SharedObject::ObjectId;

jsi::Object makeExpoViewConfig(
    jsi::Runtime& rt,
    std::initializer_list<const char*> validAttrs,
    std::initializer_list<std::pair<const char*, const char*>> directEvents) {
  jsi::Object cfg(rt);
  jsi::Object attrs(rt);
  for (const char* name : validAttrs) {
    attrs.setProperty(rt, name, true);
  }
  jsi::Object events(rt);
  for (const auto& pair : directEvents) {
    jsi::Object reg(rt);
    reg.setProperty(rt, "registrationName", jsi::String::createFromAscii(rt, pair.second));
    events.setProperty(rt, pair.first, std::move(reg));
    attrs.setProperty(rt, pair.second, true);
  }
  cfg.setProperty(rt, "validAttributes", std::move(attrs));
  cfg.setProperty(rt, "directEventTypes", std::move(events));
  return cfg;
}

jsi::Value resolveNativeExpoViewConfig(
    jsi::Runtime& rt, const std::string& moduleName, const std::string& viewName) {
  if (moduleName == "ExpoCamera") {
    return makeExpoViewConfig(
        rt,
        {
            "facing",
            "active",
            "flash",
            "enableTorch",
            "zoom",
            "mode",
            "mute",
            "mirror",
            "autofocus",
            "barcodeScannerSettings",
            "barcodeScannerEnabled",
        },
        {
            {"topCameraReady", "onCameraReady"},
            {"topMountError", "onMountError"},
            {"topBarcodeScanned", "onBarcodeScanned"},
            {"topPictureSaved", "onPictureSaved"},
        });
  }
  if (moduleName == "T3PreviewTunnel") {
    return makeExpoViewConfig(
        rt,
        {"environmentId", "url", "topInset"},
        {
            {"topAccessRequest", "onAccessRequest"},
            {"topNavigationChange", "onNavigationChange"},
            {"topLoadError", "onLoadError"},
            {"topPageScroll", "onPageScroll"},
        });
  }
  if (moduleName == "T3TerminalSurface") {
    return makeExpoViewConfig(
        rt,
        {
            "terminalKey",
            "initialBuffer",
            "fontSize",
            "fontFamily",
            "focusRequest",
            "readOnly",
            "autoFocus",
            "appearanceScheme",
            "themeConfig",
            "backgroundColor",
            "foregroundColor",
            "mutedForegroundColor",
            "captureRequest",
            "sharedGrid",
        },
        {{"topInput", "onInput"}, {"topResize", "onResize"}, {"topCapture", "onCapture"}, {"topPaste", "onPaste"}});
  }
  if (moduleName == "T3ReviewDiffSurface") {
    return makeExpoViewConfig(
        rt,
        {
            "contentInsetTop",
            "contentInsetBottom",
            "tokensResetKey",
            "contentResetKey",
            "collapsedFileIdsJson",
            "viewedFileIdsJson",
            "selectedRowIdsJson",
            "collapsedCommentIdsJson",
            "appearanceScheme",
            "themeJson",
            "styleJson",
            "rowHeight",
            "contentWidth",
            "initialRowIndex",
            "initialFileId",
            "scrollEnabled",
            "bounces",
            "refreshEnabled",
            "refreshing",
        },
        {
            {"topDebug", "onDebug"},
            {"topVisibleFileChange", "onVisibleFileChange"},
            {"topToggleFile", "onToggleFile"},
            {"topToggleViewedFile", "onToggleViewedFile"},
            {"topPressLine", "onPressLine"},
            {"topToggleComment", "onToggleComment"},
            {"topPressNotice", "onPressNotice"},
            {"topPullToRefresh", "onPullToRefresh"},
        });
  }
  if (moduleName == "ExpoBlur" &&
      (viewName.empty() || viewName == "ExpoBlurView" || viewName == "ExpoBlur")) {
    return makeExpoViewConfig(
        rt,
        {"tint", "intensity", "blurReductionFactor", "experimentalBlurMethod", "blurMethod", "blurTargetId"},
        {});
  }
  if (moduleName == "ExpoGlassEffect" &&
      (viewName.empty() || viewName == "GlassView" || viewName == "GlassContainer")) {
    return makeExpoViewConfig(
        rt,
        {"glassEffectStyle", "tintColor", "isInteractive", "colorScheme", "spacing"},
        {});
  }
  if (moduleName == "SymbolModule" &&
      (viewName.empty() || viewName == "SymbolModule" || viewName == "SymbolView" || viewName == "SymbolModuleView")) {
    return makeExpoViewConfig(
        rt,
        {"name", "tint", "colors", "size", "weight", "scale", "type", "resizeMode", "animated", "tintColor",
         "animationSpec"},
        {});
  }
  if (moduleName == "T3NativeControls" && viewName == "SidebarTabBar") {
    return makeExpoViewConfig(
        rt,
        {"tabs", "selectedTab", "selectedColor", "appearance", "showsCompose", "compact",
         "accessible", "pointerEvents", "testID"},
        {{"topSelectionChange", "onSelectionChange"},
         {"topCompose", "onCompose"}});
  }
  if (moduleName == "T3KeyboardCommands" && (viewName.empty() || viewName == "T3KeyboardCommands")) {
    return makeExpoViewConfig(
        rt,
        {"enabledCommands", "accessible", "pointerEvents", "testID"},
        {{"topCommand", "onCommand"}});
  }
  if (moduleName == "T3NativeControls" && viewName == "LayoutMetrics") {
    return makeExpoViewConfig(
        rt,
        {"accessible", "pointerEvents", "testID"},
        {{"topMetricsChange", "onMetricsChange"}});
  }
  if (moduleName == "T3NativeControls" && viewName == "PresentationSource") {
    return makeExpoViewConfig(
        rt,
        {"identifier", "collapsableChildren", "accessible", "accessibilityRole",
         "accessibilityLabel", "accessibilityState", "pointerEvents", "testID"},
        {});
  }
  if (moduleName == "T3NativeControls" && viewName == "FrostedCutout") {
    return makeExpoViewConfig(
        rt,
        {"cutoutTop", "cutoutWidth", "cutoutHeight", "cutoutRadius", "appearance",
         "accessible", "pointerEvents", "testID"},
        {});
  }
  if (moduleName == "T3NativeControls" && viewName == "SegmentedControl") {
    return makeExpoViewConfig(
        rt,
        {"labels", "values", "options", "segments", "selectedIndex", "enabled", "disabled",
         "trackColor", "selectedColor", "textColor", "mutedColor",
         "tintColor", "appearance", "accessible", "pointerEvents", "testID"},
        {{"topChange", "onChange"},
         {"topSelectionChange", "onSelectionChange"},
         {"topValueChange", "onValueChange"}});
  }
  if (moduleName == "ExpoPasteInput" && (viewName.empty() || viewName == "ExpoPasteInput")) {
    return makeExpoViewConfig(
        rt,
        {"accessible", "pointerEvents", "testID"},
        {{"topPaste", "onPaste"}});
  }
  if (moduleName == "T3ComposerEditor" && (viewName.empty() || viewName == "T3ComposerEditor")) {
    return makeExpoViewConfig(
        rt,
        {"controlledDocumentJson", "clipboardFragment", "themeJson", "placeholder",
         "fontFamily", "fontSize", "lineHeight", "contentInsetVertical",
         "singleLineCentered", "editable", "readOnly", "scrollEnabled",
         "autoFocus", "autoCorrect", "spellCheck", "enterBehavior",
         "submitEnabled", "textPasteThresholdBytes", "maxInputChars"},
        {{"topComposerChange", "onComposerChange"},
         {"topComposerSelectionChange", "onComposerSelectionChange"},
         {"topComposerPasteImages", "onComposerPasteImages"},
         {"topComposerContextPress", "onComposerContextPress"},
         {"topComposerPasteContext", "onComposerPasteContext"},
         {"topComposerPasteText", "onComposerPasteText"},
         {"topComposerFocus", "onComposerFocus"},
         {"topComposerBlur", "onComposerBlur"},
         {"topComposerContentSizeChange", "onComposerContentSizeChange"},
         {"topComposerSubmit", "onComposerSubmit"}});
  }
  return jsi::Value::null();
}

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
    if (runtime_ == nullptr) runtime_ = &runtime;
    return runtime_ == &runtime;
  }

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
      if (it == resources_.end()) return;
      owned = std::move(it->second);
      resources_.erase(it);
    }
    owned.reset();
  }

 private:
  rnoh::RNInstance::SafeWeak instance_;
  rnoh::TaskExecutor::Weak executor_;
  std::mutex mutex_;
  jsi::Runtime* runtime_ = nullptr;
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
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS)) return nullptr;
    const auto instance = candidate.lock();
    if (!instance) return nullptr;

    std::lock_guard guard(mutex_);
    if (authority_) {
      if (!sameOwner(instance_.lock(), instance) || !sameOwner(executor_.lock(), executor)) return nullptr;
      return authority_;
    }
    const auto scoped = std::make_shared<OriginalAppExpoOwner>(candidate, executor);
    auto authority = std::make_shared<OriginalExpoRuntimeAuthority>();
    authority->isCurrentOwner = [scoped](jsi::Runtime& runtime) { return scoped->owns(runtime); };
    authority->releaseSharedObject = [scoped](Id id) { scoped->release(id); };
    authority->viewConfig = [](jsi::Runtime& rt, const std::string& moduleName, const std::string& viewName) {
      return resolveNativeExpoViewConfig(rt, moduleName, viewName);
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
  const auto slot = std::make_shared<OriginalExpoOwnerSlot>();
  return makeOriginalExpoCore058Package(std::move(ctx),
      [slot](const rnoh::RNInstance::SafeWeak& instance, const rnoh::TaskExecutor::Shared& executor) {
        return slot->acquire(instance, executor);
      });
}

} // namespace t3::harmony::original
