#include "RNOH/PackageProvider.h"
#include "RNOH/TurboModule.h"
#include "RNOH/ArkJS.h"
#include "PairedProjectionPackage.h"
#include "originalRuntime/OriginalReanimated048AppPlatform.h"
#include "RNOHCorePackage/ComponentBinders/ViewComponentJSIBinder.h"
#include "RNOHCorePackage/ComponentInstances/ViewComponentInstance.h"
#include <algorithm>
#include <cmath>
#include <jsi/JSIDynamic.h>
#include <react/renderer/components/view/ConcreteViewShadowNode.h>
#include <react/renderer/components/view/ViewEventEmitter.h>
#include <react/renderer/core/ConcreteComponentDescriptor.h>

namespace t3::harmony {
std::vector<std::shared_ptr<rnoh::Package>> makeQualifiedOriginalNativeFactories(
    rnoh::Package::Context context, original::AcquireOriginalReanimated048Platform acquireReanimated);

namespace {
constexpr char kT3KeyboardCommandsName[] = "ViewManagerAdapter_T3KeyboardCommands";
constexpr char kRNSScreenContentWrapperName[] = "RNSScreenContentWrapper";
constexpr char kRNSScrollViewMarkerName[] = "RNSScrollViewMarker";
constexpr char kRNCSafeAreaViewName[] = "RNCSafeAreaView";
constexpr char kPresentationSourceName[] = "ViewManagerAdapter_T3NativeControls_PresentationSource";
constexpr char kLayoutMetricsName[] = "ViewManagerAdapter_T3NativeControls_LayoutMetrics";
constexpr char kRNSSearchBarName[] = "RNSSearchBar";
constexpr char kSegmentedControlName[] = "ViewManagerAdapter_T3NativeControls_SegmentedControl";
constexpr char kFrostedCutoutName[] = "ViewManagerAdapter_T3NativeControls_FrostedCutout";
constexpr char kHarmonyWebViewName[] = "HarmonyWebView";
constexpr char kExpoPasteInputName[] = "ViewManagerAdapter_ExpoPasteInput";
constexpr char kT3ComposerEditorName[] = "ViewManagerAdapter_T3ComposerEditor";
constexpr char kEnrichedMarkdownName[] = "EnrichedMarkdown";
constexpr char kEnrichedMarkdownTextName[] = "EnrichedMarkdownText";
constexpr char kSymbolModuleName[] = "ViewManagerAdapter_SymbolModule";
constexpr char kExpoBlurViewName[] = "ViewManagerAdapter_ExpoBlur_ExpoBlurView";
constexpr char kExpoGlassViewName[] = "ViewManagerAdapter_ExpoGlassEffect_GlassView";
constexpr char kExpoGlassContainerName[] = "ViewManagerAdapter_ExpoGlassEffect_GlassContainer";
constexpr char kMenuViewName[] = "MenuView";
constexpr char kT3TerminalSurfaceName[] = "ViewManagerAdapter_T3TerminalSurface";
constexpr char kT3PreviewTunnelName[] = "ViewManagerAdapter_T3PreviewTunnel";
constexpr char kT3ReviewDiffSurfaceName[] = "ViewManagerAdapter_T3ReviewDiffSurface";
constexpr char kExpoCameraViewName[] = "ViewManagerAdapter_ExpoCamera";

class T3KeyboardCommandsEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& eventName, folly::dynamic payload) const {
    dispatchEvent(eventName, [data = std::move(payload)](facebook::jsi::Runtime& runtime) {
      return facebook::jsi::valueFromDynamic(runtime, data);
    });
  }
};

using T3KeyboardCommandsBase = facebook::react::ConcreteViewShadowNode<
    kT3KeyboardCommandsName,
    facebook::react::ViewProps,
    T3KeyboardCommandsEventEmitter>;
class T3KeyboardCommandsShadowNode final : public T3KeyboardCommandsBase {
 public:
  using T3KeyboardCommandsBase::T3KeyboardCommandsBase;
  void ensureFillParent() {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setFlexGrow(facebook::yoga::FloatOptional{1.0f});
    auto w = yogaStyle.dimension(facebook::yoga::Dimension::Width);
    if (w.isUndefined() || w.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Width, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    auto h = yogaStyle.dimension(facebook::yoga::Dimension::Height);
    if (h.isUndefined() || h.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Height, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    yogaNode_.setStyle(yogaStyle);
  }
};
class T3KeyboardCommandsDescriptor final : public facebook::react::ConcreteComponentDescriptor<T3KeyboardCommandsShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(facebook::react::ShadowNode& node) const override {
    ConcreteComponentDescriptor::adopt(node);
    static_cast<T3KeyboardCommandsShadowNode&>(node).ensureFillParent();
  }
};

class T3KeyboardCommandsJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    props.setProperty(rt, "enabledCommands", true);
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topCommand", createDirectEvent(rt, "onCommand"));
    return events;
  }
};

class T3KeyboardCommandsEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    if (event.shadowViewRegistry->getComponentName(event.tag) != kT3KeyboardCommandsName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<T3KeyboardCommandsEventEmitter>(event.tag);
    if (!emitter) return;
    if (event.eventName == "command") {
      const auto payload = ArkJS(event.env).getDynamic(event.payload);
      emitter->emitDynamic("command", payload);
    }
  }
};

using RNSScreenContentWrapperBase = facebook::react::ConcreteViewShadowNode<kRNSScreenContentWrapperName, facebook::react::ViewProps>;
class RNSScreenContentWrapperShadowNode final : public RNSScreenContentWrapperBase {
 public:
  using RNSScreenContentWrapperBase::RNSScreenContentWrapperBase;
  void ensureFillParent() {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setFlexGrow(facebook::yoga::FloatOptional{1.0f});
    auto w = yogaStyle.dimension(facebook::yoga::Dimension::Width);
    if (w.isUndefined() || w.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Width, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    auto h = yogaStyle.dimension(facebook::yoga::Dimension::Height);
    if (h.isUndefined() || h.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Height, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    yogaNode_.setStyle(yogaStyle);
  }
};
class RNSScreenContentWrapperDescriptor final : public facebook::react::ConcreteComponentDescriptor<RNSScreenContentWrapperShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(facebook::react::ShadowNode& node) const override {
    ConcreteComponentDescriptor::adopt(node);
    static_cast<RNSScreenContentWrapperShadowNode&>(node).ensureFillParent();
  }
};

using RNSScrollViewMarkerBase = facebook::react::ConcreteViewShadowNode<kRNSScrollViewMarkerName, facebook::react::ViewProps>;
class RNSScrollViewMarkerShadowNode final : public RNSScrollViewMarkerBase {
 public:
  using RNSScrollViewMarkerBase::RNSScrollViewMarkerBase;
  void ensureFillParent() {
    auto yogaStyle = yogaNode_.style();
    yogaStyle.setFlexGrow(facebook::yoga::FloatOptional{1.0f});
    auto h = yogaStyle.dimension(facebook::yoga::Dimension::Height);
    if (h.isUndefined() || h.isAuto()) {
      yogaStyle.setDimension(facebook::yoga::Dimension::Height, facebook::yoga::StyleSizeLength::percent(100.0f));
    }
    yogaNode_.setStyle(yogaStyle);
  }
};
class RNSScrollViewMarkerDescriptor final : public facebook::react::ConcreteComponentDescriptor<RNSScrollViewMarkerShadowNode> {
 public:
  using ConcreteComponentDescriptor::ConcreteComponentDescriptor;
  void adopt(facebook::react::ShadowNode& node) const override {
    ConcreteComponentDescriptor::adopt(node);
    static_cast<RNSScrollViewMarkerShadowNode&>(node).ensureFillParent();
  }
};

using RNCSafeAreaViewShadowNode = facebook::react::ConcreteViewShadowNode<kRNCSafeAreaViewName, facebook::react::ViewProps>;
using PresentationSourceShadowNode = facebook::react::ConcreteViewShadowNode<kPresentationSourceName, facebook::react::ViewProps>;

class DynamicPayloadViewEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& name, const folly::dynamic& payload) const {
    dispatchEvent(name, [payload](facebook::jsi::Runtime& rt) {
      return facebook::jsi::valueFromDynamic(rt, payload);
    });
  }
};

using LayoutMetricsShadowNode = facebook::react::ConcreteViewShadowNode<
    kLayoutMetricsName,
    facebook::react::ViewProps,
    DynamicPayloadViewEventEmitter>;

using RNSSearchBarShadowNode = facebook::react::ConcreteViewShadowNode<
    kRNSSearchBarName,
    facebook::react::ViewProps,
    DynamicPayloadViewEventEmitter>;

using FrostedCutoutShadowNode = facebook::react::ConcreteViewShadowNode<
    kFrostedCutoutName,
    facebook::react::ViewProps,
    facebook::react::ViewEventEmitter>;
using SegmentedControlShadowNode = facebook::react::ConcreteViewShadowNode<
    kSegmentedControlName,
    facebook::react::ViewProps,
    DynamicPayloadViewEventEmitter>;

using HarmonyWebViewShadowNode = facebook::react::ConcreteViewShadowNode<
    kHarmonyWebViewName,
    facebook::react::ViewProps,
    DynamicPayloadViewEventEmitter>;
using ExpoPasteInputShadowNode = facebook::react::ConcreteViewShadowNode<kExpoPasteInputName, facebook::react::ViewProps>;
using SymbolModuleShadowNode = facebook::react::ConcreteViewShadowNode<kSymbolModuleName, facebook::react::ViewProps>;
using ExpoBlurViewShadowNode = facebook::react::ConcreteViewShadowNode<kExpoBlurViewName, facebook::react::ViewProps>;
using ExpoGlassViewShadowNode = facebook::react::ConcreteViewShadowNode<kExpoGlassViewName, facebook::react::ViewProps>;
using ExpoGlassContainerShadowNode = facebook::react::ConcreteViewShadowNode<kExpoGlassContainerName, facebook::react::ViewProps>;

class MenuViewEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& type, const folly::dynamic& payload) const {
    dispatchEvent(type, [payload](facebook::jsi::Runtime& rt) {
      return facebook::jsi::valueFromDynamic(rt, payload);
    });
  }
};

using MenuViewShadowNode = facebook::react::ConcreteViewShadowNode<
    kMenuViewName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using T3TerminalSurfaceShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3TerminalSurfaceName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;
using T3PreviewTunnelShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3PreviewTunnelName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using T3ReviewDiffSurfaceShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3ReviewDiffSurfaceName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

using ExpoCameraViewShadowNode = facebook::react::ConcreteViewShadowNode<
    kExpoCameraViewName,
    facebook::react::ViewProps,
    MenuViewEventEmitter>;

class T3ComposerEditorEventEmitter final : public facebook::react::ViewEventEmitter {
 public:
  using ViewEventEmitter::ViewEventEmitter;
  void emitDynamic(const std::string& eventName, folly::dynamic payload) const {
    dispatchEvent(eventName, [data = std::move(payload)](facebook::jsi::Runtime& runtime) {
      return facebook::jsi::valueFromDynamic(runtime, data);
    });
  }
};

using T3ComposerEditorShadowNode = facebook::react::ConcreteViewShadowNode<
    kT3ComposerEditorName,
    facebook::react::ViewProps,
    T3ComposerEditorEventEmitter>;


class EnrichedMarkdownProps final : public facebook::react::ViewProps {
 public:
  EnrichedMarkdownProps() = default;
  EnrichedMarkdownProps(
      const facebook::react::PropsParserContext& context,
      const EnrichedMarkdownProps& sourceProps,
      const facebook::react::RawProps& rawProps)
      : facebook::react::ViewProps(context, sourceProps, rawProps) {
    const auto dyn = static_cast<folly::dynamic>(rawProps);
    if (dyn.isObject()) {
      if (const auto* md = dyn.get_ptr("markdown"); md && md->isString()) {
        markdown = md->asString();
      } else {
        markdown = sourceProps.markdown;
      }
      if (const auto* ms = dyn.get_ptr("markdownStyle"); ms && ms->isObject()) {
        if (const auto* para = ms->get_ptr("paragraph"); para && para->isObject()) {
          if (const auto* fs = para->get_ptr("fontSize"); fs && fs->isNumber()) {
            fontSize = static_cast<float>(fs->asDouble());
          }
          if (const auto* lh = para->get_ptr("lineHeight"); lh && lh->isNumber()) {
            lineHeight = static_cast<float>(lh->asDouble());
          }
        }
      } else {
        fontSize = sourceProps.fontSize;
        lineHeight = sourceProps.lineHeight;
      }
      if (const auto* nl = dyn.get_ptr("numberOfLines"); nl && nl->isInt()) {
        numberOfLines = static_cast<int>(nl->asInt());
      } else {
        numberOfLines = sourceProps.numberOfLines;
      }
    }
  }
  std::string markdown{};
  float fontSize{15.0f};
  float lineHeight{22.0f};
  int numberOfLines{0};
};

static bool isMarkdownTableSeparator(std::string_view line) {
  if (line.find('|') == std::string_view::npos && line.find('-') == std::string_view::npos) return false;
  bool hasDash = false;
  for (char c : line) {
    if (c == '-') {
      hasDash = true;
    } else if (c != '|' && c != ':' && c != ' ' && c != '\t') {
      return false;
    }
  }
  return hasDash;
}

static std::string stripMarkdownForMeasure(std::string_view line, int& inlineCodeCount) {
  while (!line.empty() && line.front() == '#') line.remove_prefix(1);
  if (!line.empty() && line.front() == ' ') line.remove_prefix(1);
  while (!line.empty() && line.front() == '>') {
    line.remove_prefix(1);
    if (!line.empty() && line.front() == ' ') line.remove_prefix(1);
  }
  if (line.size() >= 2 && (line[0] == '-' || line[0] == '*' || line[0] == '+') && line[1] == ' ') {
    line.remove_prefix(2);
  }
  std::string out;
  out.reserve(line.size());
  bool inInlineCode = false;
  for (size_t i = 0; i < line.size(); ) {
    if (line[i] == '[' || (line[i] == '!' && i + 1 < line.size() && line[i + 1] == '[')) {
      size_t startBracket = (line[i] == '!') ? i + 1 : i;
      size_t closeBracket = line.find(']', startBracket + 1);
      if (closeBracket != std::string_view::npos && closeBracket + 1 < line.size() && line[closeBracket + 1] == '(') {
        size_t closeParen = line.find(')', closeBracket + 2);
        if (closeParen != std::string_view::npos) {
          out.append(line.data() + startBracket + 1, closeBracket - startBracket - 1);
          i = closeParen + 1;
          continue;
        }
      }
    }
    if (line[i] == '`') {
      inInlineCode = !inInlineCode;
      if (!inInlineCode) inlineCodeCount += 1;
      i += 1;
      continue;
    }
    if (i + 1 < line.size() &&
        ((line[i] == '*' && line[i + 1] == '*') ||
         (line[i] == '_' && line[i + 1] == '_') ||
         (line[i] == '~' && line[i + 1] == '~'))) {
      i += 2;
      continue;
    }
    out.push_back(line[i]);
    i += 1;
  }
  return out;
}

static facebook::react::Size measureEnrichedMarkdown(
    const EnrichedMarkdownProps& props,
    const facebook::react::LayoutConstraints& constraints) {
  float maxW = constraints.maximumSize.width;
  if (!std::isfinite(maxW) || maxW <= 0.0f) maxW = 320.0f;
  const float fs = props.fontSize > 8.0f ? props.fontSize : 15.0f;
  const float lh = props.lineHeight > fs ? props.lineHeight : fs * 1.48f;
  const std::string& md = props.markdown;
  if (md.empty()) {
    return {std::clamp<facebook::react::Float>(0.0f, constraints.minimumSize.width, maxW),
            std::clamp<facebook::react::Float>(0.0f, constraints.minimumSize.height, constraints.maximumSize.height)};
  }
  float totalH = 0.0f;
  int blockCount = 0;
  bool inCode = false;
  size_t pos = 0;
  while (pos <= md.size()) {
    size_t nl = md.find('\n', pos);
    size_t end = (nl == std::string::npos) ? md.size() : nl;
    size_t start = pos;
    pos = (nl == std::string::npos) ? md.size() + 1 : nl + 1;
    std::string_view line(md.data() + start, end - start);
    while (!line.empty() && (line.front() == ' ' || line.front() == '\t' || line.front() == '\r')) line.remove_prefix(1);
    while (!line.empty() && (line.back() == '\r')) line.remove_suffix(1);
    if (line.size() >= 3 && line[0] == '`' && line[1] == '`' && line[2] == '`') {
      if (!inCode) {
        inCode = true;
        if (blockCount > 0) totalH += 8.0f;
        blockCount += 1;
        totalH += 22.0f;
      } else {
        inCode = false;
      }
      continue;
    }
    if (inCode) {
      totalH += 20.0f;
      continue;
    }
    if (line.empty() || isMarkdownTableSeparator(line)) {
      continue;
    }
    const bool isHeading = !line.empty() && line.front() == '#';
    const bool isBullet = (line.size() >= 2 && (line[0] == '-' || line[0] == '*' || line[0] == '+') && line[1] == ' ');
    const bool isTableRow = !line.empty() && line.front() == '|' && line.back() == '|';
    int inlineCodeCount = 0;
    std::string cleaned = stripMarkdownForMeasure(line, inlineCodeCount);
    if (cleaned.empty()) {
      continue;
    }
    float effectiveW = maxW;
    if (isBullet) effectiveW = std::max(60.0f, maxW - 26.0f);
    else if (isTableRow) effectiveW = std::max(60.0f, maxW - 24.0f);
    float charScale = isHeading ? 1.22f : 1.0f;
    float visualWidth = static_cast<float>(inlineCodeCount) * 10.0f;
    for (size_t i = 0; i < cleaned.size(); ) {
      unsigned char c = static_cast<unsigned char>(cleaned[i]);
      if (c < 0x80) {
        visualWidth += fs * 0.60f * charScale;
        i += 1;
      } else if ((c & 0xE0) == 0xC0) {
        visualWidth += fs * 0.72f * charScale;
        i += 2;
      } else if ((c & 0xF0) == 0xE0) {
        visualWidth += fs * 1.14f * charScale;
        i += 3;
      } else {
        visualWidth += fs * 1.25f * charScale;
        i += 4;
      }
    }
    float wrapped = std::max(1.0f, std::ceil(visualWidth / effectiveW));
    if (blockCount > 0) totalH += isHeading ? 12.0f : 7.0f;
    blockCount += 1;
    if (isHeading) {
      totalH += wrapped * (lh * 1.28f) + 4.0f;
    } else if (isTableRow) {
      totalH += wrapped * lh + 10.0f;
    } else {
      totalH += wrapped * lh;
    }
  }
  if (props.numberOfLines > 0) {
    totalH = std::min(totalH, static_cast<float>(props.numberOfLines) * lh + 4.0f);
  }
  totalH += 8.0f;
  float w = std::clamp<facebook::react::Float>(maxW, constraints.minimumSize.width, constraints.maximumSize.width);
  float h = std::clamp<facebook::react::Float>(totalH, constraints.minimumSize.height, constraints.maximumSize.height);
  return {w, h};
}
struct EnrichedMarkdownState {
  float measuredHeight{0.0f};
  int32_t contentHash{0};
};

static int32_t hashMarkdownContent(const std::string& md) {
  uint32_t h = 2166136261u;
  uint32_t newlines = 0;
  uint32_t nonAscii = 0;
  for (size_t i = 0; i < md.size(); ++i) {
    unsigned char b = static_cast<unsigned char>(md[i]);
    if (b == '\n') {
      newlines += 1;
    } else if (b >= 0x20 && b < 0x7F) {
      h ^= b;
      h *= 16777619u;
    } else if ((b & 0xC0) != 0x80) {
      nonAscii += 1;
    }
  }
  h ^= (newlines * 2654435761u) ^ (nonAscii * 2246822519u);
  return static_cast<int32_t>(h & 0x7FFFFFFFu);
}

class EnrichedMarkdownNapiBinder final : public rnoh::ComponentNapiBinder {
 public:
  void updateState(StateUpdateContext const& ctx) override {
    auto state = std::dynamic_pointer_cast<
        const facebook::react::ConcreteState<EnrichedMarkdownState>>(ctx.state);
    if (!state) return;
    ArkJS arkJs(ctx.env);
    auto hVal = arkJs.getObjectProperty(ctx.newState, "measuredHeight");
    auto hashVal = arkJs.getObjectProperty(ctx.newState, "contentHash");
    float measured = static_cast<float>(arkJs.getDouble(hVal));
    int32_t hash = static_cast<int32_t>(arkJs.getDouble(hashVal));
    if (std::isfinite(measured) && measured > 0.5f) {
      state->updateState(EnrichedMarkdownState{measured, hash});
    }
  }
};

template <const char* Name>
class EnrichedMarkdownShadowNodeBase final : public facebook::react::ConcreteViewShadowNode<
    Name,
    EnrichedMarkdownProps,
    T3ComposerEditorEventEmitter,
    EnrichedMarkdownState> {
 public:
  using Base = facebook::react::ConcreteViewShadowNode<
      Name,
      EnrichedMarkdownProps,
      T3ComposerEditorEventEmitter,
      EnrichedMarkdownState>;
  using Base::Base;
  static facebook::react::ShadowNodeTraits BaseTraits() {
    auto traits = Base::BaseTraits();
    traits.set(facebook::react::ShadowNodeTraits::Trait::LeafYogaNode);
    traits.set(facebook::react::ShadowNodeTraits::Trait::MeasurableYogaNode);
    return traits;
  }
  facebook::react::Size measureContent(
      const facebook::react::LayoutContext&,
      const facebook::react::LayoutConstraints& layoutConstraints) const override {
    const auto& p = static_cast<const EnrichedMarkdownProps&>(*this->props_);
    const auto& st = this->getStateData();
    const int32_t curHash = hashMarkdownContent(p.markdown);
    if (st.measuredHeight > 0.5f && st.contentHash == curHash) {
      float maxW = layoutConstraints.maximumSize.width;
      if (!std::isfinite(maxW) || maxW <= 0.0f) maxW = 320.0f;
      float w = std::clamp<facebook::react::Float>(
          maxW, layoutConstraints.minimumSize.width, layoutConstraints.maximumSize.width);
      float h = std::clamp<facebook::react::Float>(
          st.measuredHeight, layoutConstraints.minimumSize.height, layoutConstraints.maximumSize.height);
      return {w, h};
    }
    return measureEnrichedMarkdown(p, layoutConstraints);
  }
};

using EnrichedMarkdownShadowNode = EnrichedMarkdownShadowNodeBase<kEnrichedMarkdownName>;
using EnrichedMarkdownTextShadowNode = EnrichedMarkdownShadowNodeBase<kEnrichedMarkdownTextName>;

class EnrichedMarkdownJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto obj = ViewComponentJSIBinder::createNativeProps(rt);
    obj.setProperty(rt, "markdown", true);
    obj.setProperty(rt, "markdownStyle", true);
    obj.setProperty(rt, "md4cFlags", true);
    obj.setProperty(rt, "selectable", true);
    obj.setProperty(rt, "flavor", true);
    obj.setProperty(rt, "writingDirection", true);
    obj.setProperty(rt, "numberOfLines", true);
    obj.setProperty(rt, "ellipsizeMode", true);
    obj.setProperty(rt, "selectionColor", true);
    obj.setProperty(rt, "selectionHandleColor", true);
    obj.setProperty(rt, "enableCodeBlockWrapToggle", true);
    obj.setProperty(rt, "enableTaskListItemToggle", true);
    obj.setProperty(rt, "spoilerOverlay", true);
    obj.setProperty(rt, "linkRecognition", true);
    obj.setProperty(rt, "accessibilityLabels", true);
    obj.setProperty(rt, "contextMenuItems", true);
    obj.setProperty(rt, "selectionMenuConfig", true);
    obj.setProperty(rt, "selectionClipboard", true);
    return obj;
  }
  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topLinkPress", createDirectEvent(rt, "onLinkPress"));
    events.setProperty(rt, "topLinkLongPress", createDirectEvent(rt, "onLinkLongPress"));
    events.setProperty(rt, "topImagePress", createDirectEvent(rt, "onImagePress"));
    events.setProperty(rt, "topTaskListItemPress", createDirectEvent(rt, "onTaskListItemPress"));
    events.setProperty(rt, "topLinksChange", createDirectEvent(rt, "onLinksChange"));
    return events;
  }
};

class LayoutMetricsJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topMetricsChange", createDirectEvent(rt, "onMetricsChange"));
    return events;
  }
};

class RNSSearchBarJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "hideWhenScrolling",
             "autoCapitalize",
             "placeholder",
             "placement",
             "allowToolbarIntegration",
             "obscureBackground",
             "hideNavigationBar",
             "cancelButtonText",
             "cancelButtonHidden",
             "barTintColor",
             "tintColor",
             "textColor",
             "autoFocus",
             "disableBackButtonOverride",
             "inputType",
             "hintTextColor",
             "headerIconColor",
             "shouldShowHintSearchIcon",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topSearchFocus", createDirectEvent(rt, "onSearchFocus"));
    events.setProperty(rt, "topSearchBlur", createDirectEvent(rt, "onSearchBlur"));
    events.setProperty(rt, "topSearchButtonPress", createDirectEvent(rt, "onSearchButtonPress"));
    events.setProperty(rt, "topCancelButtonPress", createDirectEvent(rt, "onCancelButtonPress"));
    events.setProperty(rt, "topChangeText", createDirectEvent(rt, "onChangeText"));
    events.setProperty(rt, "topClose", createDirectEvent(rt, "onClose"));
    events.setProperty(rt, "topOpen", createDirectEvent(rt, "onOpen"));
    return events;
  }
};

class FrostedCutoutJSIBinder final : public rnoh::ViewComponentJSIBinder {
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = rnoh::ViewComponentJSIBinder::createNativeProps(rt);
    props.setProperty(rt, "cutoutTop", true);
    props.setProperty(rt, "cutoutWidth", true);
    props.setProperty(rt, "cutoutHeight", true);
    props.setProperty(rt, "cutoutRadius", true);
    props.setProperty(rt, "appearance", true);
    return props;
  }
};

class SegmentedControlJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "labels",
             "values",
             "options",
             "segments",
             "selectedIndex",
             "trackColor",
             "selectedColor",
             "textColor",
             "mutedColor",
             "tintColor",
             "appearance",
             "enabled",
             "disabled",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topSelectionChange", createDirectEvent(rt, "onSelectionChange"));
    events.setProperty(rt, "topChange", createDirectEvent(rt, "onChange"));
    events.setProperty(rt, "topValueChange", createDirectEvent(rt, "onValueChange"));
    return events;
  }
};

class HarmonyWebViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
             "source",
             "injectedJavaScript",
             "injectedJavaScriptBeforeContentLoaded",
             "javaScriptEnabled",
             "domStorageEnabled",
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topLoadingStart", createDirectEvent(rt, "onLoadingStart"));
    events.setProperty(rt, "topLoadingFinish", createDirectEvent(rt, "onLoadingFinish"));
    events.setProperty(rt, "topLoadingError", createDirectEvent(rt, "onLoadingError"));
    events.setProperty(rt, "topMessage", createDirectEvent(rt, "onMessage"));
    events.setProperty(rt, "topNavigationStateChange", createDirectEvent(rt, "onNavigationStateChange"));
    return events;
  }
};

class LayoutMetricsAndSearchBarEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    const auto cname = event.shadowViewRegistry->getComponentName(event.tag);
    if (cname != kLayoutMetricsName && cname != kRNSSearchBarName &&
        cname != kSegmentedControlName && cname != kHarmonyWebViewName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<DynamicPayloadViewEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (cname == kLayoutMetricsName && event.eventName == "metricsChange") {
      emitter->emitDynamic("metricsChange", payload);
      return;
    }
    if (cname == kSegmentedControlName &&
        (event.eventName == "selectionChange" ||
         event.eventName == "change" ||
         event.eventName == "valueChange")) {
      emitter->emitDynamic(event.eventName, payload);
      return;
    }
    if (cname == kHarmonyWebViewName &&
        (event.eventName == "loadingStart" ||
         event.eventName == "loadingFinish" ||
         event.eventName == "loadingError" ||
         event.eventName == "message" ||
         event.eventName == "navigationStateChange")) {
      emitter->emitDynamic(event.eventName, payload);
      return;
    }
    if (cname == kRNSSearchBarName &&
        (event.eventName == "searchFocus" ||
         event.eventName == "searchBlur" ||
         event.eventName == "searchButtonPress" ||
         event.eventName == "cancelButtonPress" ||
         event.eventName == "changeText" ||
         event.eventName == "close" ||
         event.eventName == "open")) {
      emitter->emitDynamic(event.eventName, payload);
    }
  }
};

class PresentationSourceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto obj = ViewComponentJSIBinder::createNativeProps(rt);
    obj.setProperty(rt, "identifier", true);
    obj.setProperty(rt, "collapsableChildren", true);
    return obj;
  }
};

class ExpoBlurViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"tint", "intensity", "blurReductionFactor", "experimentalBlurMethod", "blurMethod", "blurTargetId"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class MenuViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"actions", "actionsHash", "title", "themeVariant", "shouldOpenOnLongPress", "hitSlop"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topPressAction", createDirectEvent(rt, "onPressAction"));
    events.setProperty(rt, "topOpenMenu", createDirectEvent(rt, "onOpenMenu"));
    events.setProperty(rt, "topCloseMenu", createDirectEvent(rt, "onCloseMenu"));
    events.setProperty(rt, "topMenuInteractionStart", createDirectEvent(rt, "onMenuInteractionStart"));
    return events;
  }
};

class MenuViewEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    if (event.shadowViewRegistry->getComponentName(event.tag) != kMenuViewName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<MenuViewEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (event.eventName == "pressAction" ||
        event.eventName == "openMenu" ||
        event.eventName == "closeMenu" ||
        event.eventName == "menuInteractionStart") {
      emitter->emitDynamic(event.eventName, payload);
    }
  }
};

class T3PreviewTunnelJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"environmentId", "url", "topInset"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topAccessRequest", createDirectEvent(rt, "onAccessRequest"));
    events.setProperty(rt, "topNavigationChange", createDirectEvent(rt, "onNavigationChange"));
    events.setProperty(rt, "topLoadError", createDirectEvent(rt, "onLoadError"));
    events.setProperty(rt, "topPageScroll", createDirectEvent(rt, "onPageScroll"));
    return events;
  }
};

class T3TerminalSurfaceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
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
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topInput", createDirectEvent(rt, "onInput"));
    events.setProperty(rt, "topResize", createDirectEvent(rt, "onResize"));
    events.setProperty(rt, "topCapture", createDirectEvent(rt, "onCapture"));
    events.setProperty(rt, "topPaste", createDirectEvent(rt, "onPaste"));
    return events;
  }
};

class T3ReviewDiffSurfaceJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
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
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topDebug", createDirectEvent(rt, "onDebug"));
    events.setProperty(rt, "topVisibleFileChange", createDirectEvent(rt, "onVisibleFileChange"));
    events.setProperty(rt, "topToggleFile", createDirectEvent(rt, "onToggleFile"));
    events.setProperty(rt, "topToggleViewedFile", createDirectEvent(rt, "onToggleViewedFile"));
    events.setProperty(rt, "topPressLine", createDirectEvent(rt, "onPressLine"));
    events.setProperty(rt, "topToggleComment", createDirectEvent(rt, "onToggleComment"));
    events.setProperty(rt, "topPressNotice", createDirectEvent(rt, "onPressNotice"));
    events.setProperty(rt, "topPullToRefresh", createDirectEvent(rt, "onPullToRefresh"));
    return events;
  }
};

class ExpoCameraViewJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {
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
         }) {
      props.setProperty(rt, name, true);
    }
    return props;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topCameraReady", createDirectEvent(rt, "onCameraReady"));
    events.setProperty(rt, "topMountError", createDirectEvent(rt, "onMountError"));
    events.setProperty(rt, "topBarcodeScanned", createDirectEvent(rt, "onBarcodeScanned"));
    events.setProperty(rt, "topPictureSaved", createDirectEvent(rt, "onPictureSaved"));
    return events;
  }
};

class T3SurfaceEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    const auto name = event.shadowViewRegistry->getComponentName(event.tag);
    if (name != kT3TerminalSurfaceName && name != kT3ReviewDiffSurfaceName && name != kExpoCameraViewName && name != kT3PreviewTunnelName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<MenuViewEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    emitter->emitDynamic(event.eventName, payload);
  }
};

class ExpoGlassEffectJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"glassEffectStyle", "tintColor", "isInteractive", "colorScheme", "spacing"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class SymbolModuleJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto props = ViewComponentJSIBinder::createNativeProps(rt);
    for (const char* name : {"name", "tint", "colors", "size", "weight", "scale", "type", "resizeMode", "animated", "tintColor", "animationSpec"}) {
      props.setProperty(rt, name, true);
    }
    return props;
  }
};

class ExpoPasteInputJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topPaste", createDirectEvent(rt, "onPaste"));
    return events;
  }
};

class T3ComposerEditorJSIBinder final : public rnoh::ViewComponentJSIBinder {
 protected:
  facebook::jsi::Object createNativeProps(facebook::jsi::Runtime& rt) override {
    auto obj = ViewComponentJSIBinder::createNativeProps(rt);
    obj.setProperty(rt, "controlledDocumentJson", true);
    obj.setProperty(rt, "clipboardFragment", true);
    obj.setProperty(rt, "themeJson", true);
    obj.setProperty(rt, "placeholder", true);
    obj.setProperty(rt, "fontFamily", true);
    obj.setProperty(rt, "fontSize", true);
    obj.setProperty(rt, "lineHeight", true);
    obj.setProperty(rt, "contentInsetVertical", true);
    obj.setProperty(rt, "singleLineCentered", true);
    obj.setProperty(rt, "editable", true);
    obj.setProperty(rt, "readOnly", true);
    obj.setProperty(rt, "scrollEnabled", true);
    obj.setProperty(rt, "autoFocus", true);
    obj.setProperty(rt, "autoCorrect", true);
    obj.setProperty(rt, "spellCheck", true);
    obj.setProperty(rt, "enterBehavior", true);
    obj.setProperty(rt, "submitEnabled", true);
    obj.setProperty(rt, "textPasteThresholdBytes", true);
    obj.setProperty(rt, "maxInputChars", true);
    return obj;
  }

  facebook::jsi::Object createDirectEventTypes(facebook::jsi::Runtime& rt) override {
    auto events = ViewComponentJSIBinder::createDirectEventTypes(rt);
    events.setProperty(rt, "topComposerChange", createDirectEvent(rt, "onComposerChange"));
    events.setProperty(rt, "topComposerSelectionChange", createDirectEvent(rt, "onComposerSelectionChange"));
    events.setProperty(rt, "topComposerPasteImages", createDirectEvent(rt, "onComposerPasteImages"));
    events.setProperty(rt, "topComposerContextPress", createDirectEvent(rt, "onComposerContextPress"));
    events.setProperty(rt, "topComposerPasteContext", createDirectEvent(rt, "onComposerPasteContext"));
    events.setProperty(rt, "topComposerPasteText", createDirectEvent(rt, "onComposerPasteText"));
    events.setProperty(rt, "topComposerFocus", createDirectEvent(rt, "onComposerFocus"));
    events.setProperty(rt, "topComposerBlur", createDirectEvent(rt, "onComposerBlur"));
    events.setProperty(rt, "topComposerContentSizeChange", createDirectEvent(rt, "onComposerContentSizeChange"));
    events.setProperty(rt, "topComposerSubmit", createDirectEvent(rt, "onComposerSubmit"));
    return events;
  }
};

class T3ComposerEditorEvents final : public rnoh::EventEmitRequestHandler {
 public:
  void handleEvent(Context const& event) override {
    if (!event.shadowViewRegistry || !event.payload) return;
    const auto cname = event.shadowViewRegistry->getComponentName(event.tag);
    if (cname != kT3ComposerEditorName && cname != kEnrichedMarkdownName && cname != kEnrichedMarkdownTextName) return;
    const auto emitter = event.shadowViewRegistry->getEventEmitter<T3ComposerEditorEventEmitter>(event.tag);
    if (!emitter) return;
    const auto payload = ArkJS(event.env).getDynamic(event.payload);
    if (event.eventName == "composerChange" ||
        event.eventName == "composerSelectionChange" ||
        event.eventName == "composerPasteImages" ||
        event.eventName == "composerContextPress" ||
        event.eventName == "composerPasteContext" ||
        event.eventName == "composerPasteText" ||
        event.eventName == "composerFocus" ||
        event.eventName == "composerBlur" ||
        event.eventName == "composerContentSizeChange" ||
        event.eventName == "composerSubmit" ||
        event.eventName == "linkPress" ||
        event.eventName == "linkLongPress") {
      emitter->emitDynamic(event.eventName, payload);
    }
  }
};

class OriginalPassthroughComponentInstanceFactoryDelegate final : public rnoh::ComponentInstanceFactoryDelegate {
 public:
  rnoh::ComponentInstance::Shared create(rnoh::ComponentInstance::Context ctx) override {
    // Only pure passthrough container views use C++ ViewComponentInstance.
    // ArkTS-rendered native views (SymbolModule, ExpoBlurView, ExpoGlassView,
    // MenuView, T3TerminalSurface, ExpoCamera, T3ComposerEditor, T3KeyboardCommands)
    // intentionally return nullptr so RNOH C-API dispatches them to ArkTS custom builders.
    if (ctx.componentName == kT3KeyboardCommandsName ||
        ctx.componentName == kRNCSafeAreaViewName ||
        ctx.componentName == kPresentationSourceName ||
        ctx.componentName == kExpoPasteInputName ||
        ctx.componentName == kExpoGlassContainerName) {
      return std::make_shared<rnoh::ViewComponentInstance>(std::move(ctx));
    }
    return nullptr;
  }
};


class RNSVGSvgViewTurboModule final : public rnoh::TurboModule {
 public:
  explicit RNSVGSvgViewTurboModule(rnoh::ArkTSTurboModule::Context context)
      : TurboModule(context, "RNSVGSvgViewModule") {
    methodMap_["toDataURL"] = {3, +[](facebook::jsi::Runtime& rt, facebook::react::TurboModule&,
                                      const facebook::jsi::Value* args, size_t count) -> facebook::jsi::Value {
      if (count >= 3 && args[2].isObject() && args[2].asObject(rt).isFunction(rt)) {
        args[2].asObject(rt).asFunction(rt).call(rt, facebook::jsi::String::createFromUtf8(rt, ""));
      } else if (count >= 2 && args[1].isObject() && args[1].asObject(rt).isFunction(rt)) {
        args[1].asObject(rt).asFunction(rt).call(rt, facebook::jsi::String::createFromUtf8(rt, ""));
      }
      return facebook::jsi::Value::undefined();
    }};
  }
};

class RNSVGSvgViewTurboModuleFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name == "RNSVGSvgViewModule") {
      return std::make_shared<RNSVGSvgViewTurboModule>(std::move(context));
    }
    return nullptr;
  }
};

class OriginalPassthroughViewsCppPackage final : public rnoh::Package {
 public:
  explicit OriginalPassthroughViewsCppPackage(Context ctx) : Package(ctx) {}

  rnoh::ComponentInstanceFactoryDelegate::Shared createComponentInstanceFactoryDelegate() override {
    return std::make_shared<OriginalPassthroughComponentInstanceFactoryDelegate>();
  }

  std::vector<facebook::react::ComponentDescriptorProvider> createComponentDescriptorProviders() override {
    return {
        facebook::react::concreteComponentDescriptorProvider<T3KeyboardCommandsDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSScreenContentWrapperDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<RNSScrollViewMarkerDescriptor>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<RNCSafeAreaViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<PresentationSourceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<LayoutMetricsShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<RNSSearchBarShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<SegmentedControlShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<FrostedCutoutShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<HarmonyWebViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoPasteInputShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<SymbolModuleShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoBlurViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoGlassViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoGlassContainerShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<MenuViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3TerminalSurfaceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3PreviewTunnelShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3ReviewDiffSurfaceShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<ExpoCameraViewShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<T3ComposerEditorShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<EnrichedMarkdownShadowNode>>(),
        facebook::react::concreteComponentDescriptorProvider<facebook::react::ConcreteComponentDescriptor<EnrichedMarkdownTextShadowNode>>(),
    };
  }

  rnoh::ComponentNapiBinderByString createComponentNapiBinderByName() override {
    auto mdBinder = std::make_shared<EnrichedMarkdownNapiBinder>();
    return {
        {kEnrichedMarkdownName, mdBinder},
        {kEnrichedMarkdownTextName, mdBinder},
    };
  }

  rnoh::ComponentJSIBinderByString createComponentJSIBinderByName() override {
    return {
        {kT3KeyboardCommandsName, std::make_shared<T3KeyboardCommandsJSIBinder>()},
        {kRNSScreenContentWrapperName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNSScrollViewMarkerName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kRNCSafeAreaViewName, std::make_shared<rnoh::ViewComponentJSIBinder>()},
        {kPresentationSourceName, std::make_shared<PresentationSourceJSIBinder>()},
        {kLayoutMetricsName, std::make_shared<LayoutMetricsJSIBinder>()},
        {kRNSSearchBarName, std::make_shared<RNSSearchBarJSIBinder>()},
        {kSegmentedControlName, std::make_shared<SegmentedControlJSIBinder>()},
        {kFrostedCutoutName, std::make_shared<FrostedCutoutJSIBinder>()},
        {kHarmonyWebViewName, std::make_shared<HarmonyWebViewJSIBinder>()},
        {kExpoPasteInputName, std::make_shared<ExpoPasteInputJSIBinder>()},
        {kSymbolModuleName, std::make_shared<SymbolModuleJSIBinder>()},
        {kExpoBlurViewName, std::make_shared<ExpoBlurViewJSIBinder>()},
        {kExpoGlassViewName, std::make_shared<ExpoGlassEffectJSIBinder>()},
        {kExpoGlassContainerName, std::make_shared<ExpoGlassEffectJSIBinder>()},
        {kMenuViewName, std::make_shared<MenuViewJSIBinder>()},
        {kT3TerminalSurfaceName, std::make_shared<T3TerminalSurfaceJSIBinder>()},
        {kT3PreviewTunnelName, std::make_shared<T3PreviewTunnelJSIBinder>()},
        {kT3ReviewDiffSurfaceName, std::make_shared<T3ReviewDiffSurfaceJSIBinder>()},
        {kExpoCameraViewName, std::make_shared<ExpoCameraViewJSIBinder>()},
        {kT3ComposerEditorName, std::make_shared<T3ComposerEditorJSIBinder>()},
        {kEnrichedMarkdownName, std::make_shared<EnrichedMarkdownJSIBinder>()},
        {kEnrichedMarkdownTextName, std::make_shared<EnrichedMarkdownJSIBinder>()},
    };
  }

  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<RNSVGSvgViewTurboModuleFactory>();
  }

  rnoh::EventEmitRequestHandlers createEventEmitRequestHandlers() override {
    return {std::make_shared<T3ComposerEditorEvents>(), std::make_shared<MenuViewEvents>(), std::make_shared<T3SurfaceEvents>(), std::make_shared<LayoutMetricsAndSearchBarEvents>(), std::make_shared<T3KeyboardCommandsEvents>()};
  }
};
}  // namespace

}  // namespace t3::harmony

std::vector<std::shared_ptr<rnoh::Package>> rnoh::PackageProvider::getPackages(Package::Context ctx) {
  std::vector<std::shared_ptr<rnoh::Package>> packages;
  packages.push_back(t3::harmony::makePairedProjectionCppPackage(ctx));
  packages.push_back(std::make_shared<t3::harmony::OriginalPassthroughViewsCppPackage>(ctx));
  auto qualified = t3::harmony::makeQualifiedOriginalNativeFactories(ctx, t3::harmony::original::makeOriginalReanimated048AppPlatform());
  packages.insert(packages.end(), qualified.begin(), qualified.end());
  return packages;
}
