/*
 * Copyright (c) Huawei Technologies Co., Ltd. 2020-2020. All rights reserved.
 */
/**
 * MIT License
 *
 * Copyright (C) 2024 Huawei Device Co., Ltd.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

#include "KeyboardControllerViewComponentInstance.h"
#include <algorithm>
#include <cmath>
#include <functional>
#include <folly/dynamic.h>
#include <iostream>
#include <memory>
#include <unordered_map>
#include "RNOHCorePackage/TurboModules/Animated/NativeAnimatedTurboModule.h"
#include <arkui/native_interface_focus.h>
#include "react/renderer/components/textinput/TextInputProps.h"

namespace rnoh {
using KeyboardControllerStatus = rnoh::KeyboardControllerStatus;

namespace {
constexpr int KBC_FOCUSED_INPUT_AREA_CHANGE_TARGET_ID = 0x4B4243;
struct InputObserver {
    using Instance = std::shared_ptr<KeyboardControllerViewComponentInstance>;

    std::weak_ptr<TextInputComponentInstance> input;
    bool areaEventRegistered = false;
    std::unordered_map<KeyboardControllerViewComponentInstance *,
                       std::weak_ptr<KeyboardControllerViewComponentInstance>> instances;

    void addInstance(Instance const &target) {
        instances[target.get()] = target;
    }

    void removeInstance(KeyboardControllerViewComponentInstance *target) {
        instances.erase(target);
        std::erase_if(instances, [](auto const &entry) { return entry.second.expired(); });
    }

    std::vector<Instance> lockInstances() {
        std::vector<Instance> result;
        for (auto it = instances.begin(); it != instances.end();) {
            auto instance = it->second.lock();
            if (instance) {
                result.push_back(instance);
                ++it;
            } else {
                it = instances.erase(it);
            }
        }
        return result;
    }
};
std::unordered_map<ArkUI_NodeHandle, InputObserver> g_inputObservers;

static std::string keyboardTypeToString(facebook::react::KeyboardType type) {
    switch (type) {
        case facebook::react::KeyboardType::Default: return "default";
        case facebook::react::KeyboardType::EmailAddress: return "email-address";
        case facebook::react::KeyboardType::Numeric: return "numeric";
        case facebook::react::KeyboardType::PhonePad: return "phone-pad";
        case facebook::react::KeyboardType::NumberPad: return "number-pad";
        case facebook::react::KeyboardType::DecimalPad: return "decimal-pad";
        case facebook::react::KeyboardType::ASCIICapable: return "ascii-capable";
        case facebook::react::KeyboardType::NumbersAndPunctuation: return "numbers-and-punctuation";
        case facebook::react::KeyboardType::URL: return "url";
        case facebook::react::KeyboardType::NamePhonePad: return "name-phone-pad";
        case facebook::react::KeyboardType::Twitter: return "twitter";
        case facebook::react::KeyboardType::WebSearch: return "web-search";
        case facebook::react::KeyboardType::ASCIICapableNumberPad: return "ascii-capable-number-pad";
        case facebook::react::KeyboardType::VisiblePassword: return "visible-password";
    }
    return "default";
}
} // namespace

KeyboardControllerViewComponentInstance::KeyboardControllerViewComponentInstance(Context context)
    : CppComponentInstance(std::move(context)), ArkTSMessageHub::Observer(m_deps->arkTSMessageHub) {
    DLOG(INFO) << "KeyboardControllerViewComponentInstance";

    m_customNode.setCustomNodeDelegate(this);
}

KeyboardControllerViewComponentInstance::~KeyboardControllerViewComponentInstance() {
    onDelete();
}

void KeyboardControllerViewComponentInstance::onDelete() {
    // A .88 tag may be removed well before its last C++ reference disappears.
    if (m_deleted) return;
    m_deleted = true;
    if (enabled) updateObserver(false);
    enabled = false;
    textInputVector.clear();
    clearFocusedInputLayoutObserver();
    for (const auto &child : getChildren()) {
        clearTextInputDelegates(child);
    }
    for (auto it = g_inputObservers.begin(); it != g_inputObservers.end();) {
        auto handle = (it++)->first;
        removeInputObserver(handle);
    }
}
void KeyboardControllerViewComponentInstance::onChildInserted(ComponentInstance::Shared const &childComponentInstance,
                                                              std::size_t index) {
    CppComponentInstance::onChildInserted(childComponentInstance, index);
    m_customNode.insertChild(childComponentInstance->getLocalRootArkUINode(), index);
    DLOG(INFO) << "###111" << childComponentInstance->getComponentName();
    findTextInputComponents(childComponentInstance);
    textInputVector.clear();
}

void KeyboardControllerViewComponentInstance::onChildRemoved(ComponentInstance::Shared const &childComponentInstance) {
    clearTextInputDelegates(childComponentInstance);
    if (childComponentInstance->getLocalRootArkUINode().getArkUINodeHandle() == m_observedFocusedInputHandle) {
        clearFocusedInputLayoutObserver();
    }
    CppComponentInstance::onChildRemoved(childComponentInstance);
    m_customNode.removeChild(childComponentInstance->getLocalRootArkUINode());
}

void KeyboardControllerViewComponentInstance::onPropsChanged(SharedConcreteProps const &props) {
    DLOG(INFO) << "###onPropsChanged" << props->enabled << props->statusBarTranslucent
               << props->navigationBarTranslucent << props->preserveEdgeToEdge;
    CppComponentInstance::onPropsChanged(props);
    if (m_deleted) return;
    bool changed = enabled != props->enabled ||
        statusBarTranslucent != props->statusBarTranslucent ||
        navigationBarTranslucent != props->navigationBarTranslucent ||
        preserveEdgeToEdge != props->preserveEdgeToEdge;
    enabled = props->enabled;
    statusBarTranslucent = props->statusBarTranslucent;
    navigationBarTranslucent = props->navigationBarTranslucent;
    preserveEdgeToEdge = props->preserveEdgeToEdge;
    if (changed) updateObserver(enabled);
}

void KeyboardControllerViewComponentInstance::onCommandReceived(std::string const &commandName,
                                                                folly::dynamic const &args) {
    CppComponentInstance::onCommandReceived(commandName, args);
    if (!m_deleted && commandName == "synchronizeFocusedInputLayout") {
        syncUpLayout();
        auto rnInstancePtr = this->m_deps->rnInstance.lock();
        if (rnInstancePtr != nullptr) {
            rnInstancePtr->postMessageToArkTS("T3Keyboard::layoutDidSynchronize", folly::dynamic::object());
        }
    }
}

ArkUINode &KeyboardControllerViewComponentInstance::getLocalRootArkUINode() { return m_customNode; }
void KeyboardControllerViewComponentInstance::onClick() {}
void KeyboardControllerViewComponentInstance::onMessageReceived(ArkTSMessage const &message) {
    if (m_deleted || !enabled) return;
    if (message.name == "T3Keyboard::motion") {
        const auto& data = message.payload;
        if (!data.isObject() || !data.count("tag") || !data["tag"].isNumber() ||
            data["tag"].asDouble() != static_cast<double>(m_tag) ||
            !data.count("height") || !data["height"].isNumber() ||
            !data.count("duration") || !data["duration"].isNumber() ||
            !data.count("start") || !data["start"].isBool()) return;
        auto height = data["height"].asDouble();
        auto duration = data["duration"].asDouble();
        if (!std::isfinite(height) || height < 0 || !std::isfinite(duration) ||
            duration < 0 || duration > INT32_MAX) return;
        publishMotion(height, static_cast<int>(duration), data["start"].getBool());
    }
    if (message.name == "T3Keyboard::setFocusTo") {
        std::string direction = message.payload.getString();
        this->setFocusTo(direction);
    }
    if (message.name == "T3Keyboard::setKeyboardAppearanceImmersive") {
        this->setKeyboardAppearanceImmersive(message.payload.getBool());
    }
}

void KeyboardControllerViewComponentInstance::setKeyboardAppearanceImmersive(bool immersive) {
    hasKeyboardAppearanceOverride = true;
    keyboardAppearanceImmersive = immersive;
    auto inputs = ViewHierarchyNavigator::getAllInputFields(shared_from_this());
    for (const auto &input : inputs) {
        applyKeyboardAppearance(input);
    }
}

void KeyboardControllerViewComponentInstance::applyKeyboardAppearance(
    TextInputComponentInstance::Shared const &input) {
    if (!hasKeyboardAppearanceOverride || !input) {
        return;
    }

    ArkUINode &node = input->getLocalRootArkUINode();
    auto handle = node.getArkUINodeHandle();
    if (!handle) {
        return;
    }

    const auto attribute = dynamic_cast<TextAreaNode *>(&node) != nullptr
        ? NODE_TEXT_AREA_KEYBOARD_APPEARANCE
        : NODE_TEXT_INPUT_KEYBOARD_APPEARANCE;
    ArkUI_NumberValue appearance{};
    appearance.i32 = keyboardAppearanceImmersive
        ? ARKUI_KEYBOARD_APPEARANCE_IMMERSIVE
        : ARKUI_KEYBOARD_APPEARANCE_NONE_IMMERSIVE;
    ArkUI_AttributeItem item{&appearance, 1};
    const auto result = NativeNodeApi::getInstance()->setAttribute(handle, attribute, &item);
    DLOG(INFO) << "set keyboard appearance immersive=" << keyboardAppearanceImmersive
               << ", result=" << result;
}

void KeyboardControllerViewComponentInstance::updateObserver(bool active) {
    if (!active) {
        m_pendingStart = false;
        keyboardHeight = 0;
    }
    if (auto owner = m_deps->rnInstance.lock()) {
        if (auto module = owner->getTurboModule<ArkTSTurboModule>("KeyboardController")) {
            module->callSync("setObserver", {active, static_cast<int>(m_tag),
                statusBarTranslucent, navigationBarTranslucent, preserveEdgeToEdge});
        }
    }
}

void KeyboardControllerViewComponentInstance::dispatchMotion(
    char const* name, facebook::react::KeyboardControllerViewEventEmitter::MoveEvent const& event) {
    // RNOH .88 direct C-API events do not pass the ArkTS event dispatcher.
    // Match ScrollView: deliver native Animated in addition to Fabric/Reanimated.
    if (auto owner = m_deps->rnInstance.lock()) {
        auto animated = owner->getTurboModule<NativeAnimatedTurboModule>("NativeAnimatedTurboModule");
        if (animated) {
            animated->handleComponentEvent(m_tag, name, folly::dynamic::object
                ("height", event.height)("progress", event.progress)
                ("duration", event.duration)("target", event.target));
        }
    }
}

void KeyboardControllerViewComponentInstance::publishMotion(double height, int duration, bool start) {
    if (!m_eventEmitter || m_deleted || !enabled) return;
    auto focusedInput = findFocusedTextInput();
    int target = focusedInput ? static_cast<int>(focusedInput->getTag()) :
        (height == 0 ? m_lastFocusedInputTag : -1);
    if (focusedInput) m_lastFocusedInputTag = target;
    m_lastKeyboardEventTarget = target;
    facebook::react::KeyboardControllerViewEventEmitter::MoveEvent event = {
        height, height > 0 ? 1.0 : 0.0, static_cast<float>(duration), target};
    if (start) {
        m_pendingStart = true;
        m_startHeight = height;
        m_startDuration = duration;
        m_eventEmitter->onKeyboardMoveStart(event);
        return;
    }
    if (height > 0) {
        for (const auto& input : ViewHierarchyNavigator::getAllInputFields(shared_from_this())) {
            findTextInputComponents(input);
        }
        textInputVector.clear();
        focusDidSet();
    }
    m_isHandlingKeyboardHeightChange = true;
    syncUpLayout(focusedInput);
    m_isHandlingKeyboardHeightChange = false;
    keyboardHeight = height;
    if (!m_pendingStart || (m_startHeight > 0) != (height > 0)) {
        m_eventEmitter->onKeyboardMoveStart(event);
    } else {
        event.duration = static_cast<float>(m_startDuration);
    }
    m_pendingStart = false;
    dispatchMotion("onKeyboardMove", event);
    m_eventEmitter->onKeyboardMove(event);
    dispatchMotion("onKeyboardMoveEnd", event);
    m_eventEmitter->onKeyboardMoveEnd(event);
    if (height == 0) {
        m_lastKeyboardEventTarget = -1;
        m_lastFocusedInputTag = -1;
    }
}

/**
 * 遍历查找TextInput
 * */
void KeyboardControllerViewComponentInstance::findTextInputComponents(
    ComponentInstance::Shared const &childComponentInstance) {
    std::string name = childComponentInstance->getComponentName();
    if (name.find("TextInput") != std::string::npos || name.find("TextArea") != std::string::npos) {
        auto input = std::dynamic_pointer_cast<TextInputComponentInstance>(childComponentInstance);
        if (!input) {
            return;
        }
        applyKeyboardAppearance(input);
        ArkUINode &node = input->getLocalRootArkUINode();
        auto handle = node.getArkUINodeHandle();
        auto observerIt = g_inputObservers.find(handle);
        if (observerIt != g_inputObservers.end() && observerIt->second.input.expired()) {
            g_inputObservers.erase(observerIt);
            observerIt = g_inputObservers.end();
        }
        if (handle && observerIt == g_inputObservers.end()) {
            auto result = NativeNodeApi::getInstance()->addNodeEventReceiver(
                handle, KeyboardControllerViewComponentInstance::textSelectionEventReceiver);
            if (result == ARKUI_ERROR_CODE_NO_ERROR) {
                g_inputObservers.emplace(
                    handle,
                    InputObserver{.input = input});
                observerIt = g_inputObservers.find(handle);
            }
        }
        if (observerIt != g_inputObservers.end()) {
            observerIt->second.input = input;
            observerIt->second.addInstance(
                std::dynamic_pointer_cast<KeyboardControllerViewComponentInstance>(shared_from_this()));
        }

    }
    auto childrenComponentInstances = childComponentInstance->getChildren();
    if (childrenComponentInstances.empty()) {
        return;
    }

    std::vector<ComponentInstance::Shared>::iterator it1;
    for (it1 = childrenComponentInstances.begin(); it1 != childrenComponentInstances.end(); ++it1) {
        ComponentInstance::Shared const &t = *it1;
        // Skip nested KeyboardControllerView instances — each instance
        // should only register delegates for the input fields in its own
        // subtree to avoid stealing delegates from nested instances.
        const std::string& childName = t->getComponentName();
        if (childName.find("KeyboardControllerView") != std::string::npos) {
            continue;
        }
        findTextInputComponents(t);
    }
}

void KeyboardControllerViewComponentInstance::clearTextInputDelegates(
    ComponentInstance::Shared const &component) {
    if (!component) {
        return;
    }
    ArkUINode &node = component->getLocalRootArkUINode();
    if (node.getArkUINodeHandle() == m_observedFocusedInputHandle) {
        clearFocusedInputLayoutObserver();
    }
    auto handle = node.getArkUINodeHandle();
    removeInputObserver(handle);
    for (const auto &child : component->getChildren()) {
        clearTextInputDelegates(child);
    }
}

void KeyboardControllerViewComponentInstance::removeInputObserver(ArkUI_NodeHandle handle) {
    auto observerIt = g_inputObservers.find(handle);
    if (observerIt == g_inputObservers.end()) {
        return;
    }
    observerIt->second.removeInstance(this);
    if (!observerIt->second.instances.empty()) {
        return;
    }
    if (observerIt->second.input.lock()) {
        if (observerIt->second.areaEventRegistered) {
            NativeNodeApi::getInstance()->unregisterNodeEvent(handle, NODE_EVENT_ON_AREA_CHANGE);
        }
        NativeNodeApi::getInstance()->removeNodeEventReceiver(
            handle, KeyboardControllerViewComponentInstance::textSelectionEventReceiver);
    }
    g_inputObservers.erase(observerIt);
}

void KeyboardControllerViewComponentInstance::onChange(std::string text) {
    onChange(std::move(text), findFocusedTextInput());
}

void KeyboardControllerViewComponentInstance::onChange(
    std::string text,
    TextInputComponentInstance::Shared const &focusedInput) {
    facebook::react::KeyboardControllerViewEventEmitter::TextChangeEvent event = {text};
    if (this->enabled && m_eventEmitter) {
        syncUpLayout(focusedInput);
        m_eventEmitter->onFocusedInputTextChanged(event);
    }
}

void KeyboardControllerViewComponentInstance::onChange(std::string text, std::string extendStr) {
    onChange(std::move(text));
}

void KeyboardControllerViewComponentInstance::onTextSelectionChange(int32_t location, int32_t length) {
    if (!this->enabled) {
        return;
    }
    auto focusedInput = findFocusedTextInput();
    if (!focusedInput) {
        return;
    }
    syncUpLayout();
    dispatchSelectionToJS(
        static_cast<int>(focusedInput->getTag()),
        location,
        location + length);
}

void KeyboardControllerViewComponentInstance::dispatchSelectionToJS(
    int target, int32_t startPos, int32_t endPos) {
    if (!m_eventEmitter || !this->enabled) {
        return;
    }
    facebook::react::KeyboardControllerViewEventEmitter::InputSectionEvent event = {};
    event.target = target;
    event.selection.start.x = 0;
    event.selection.start.y = 0;
    event.selection.start.position = startPos;
    event.selection.end.x = 0;
    event.selection.end.y = 0;
    event.selection.end.position = endPos;
    m_eventEmitter->onFocusedInputSelectionChanged(event);
}

void KeyboardControllerViewComponentInstance::focusDidSet() {
    auto focused = findFocusedTextInput();
    if (!focused || !this->enabled) {
        this->textInputVector.clear();
        return;
    }
    auto groupAncestor = ViewHierarchyNavigator::findGroupAncestor(focused);
    ComponentInstance::Shared scanRoot =
        groupAncestor ? groupAncestor : this->shared_from_this();
    this->textInputVector = ViewHierarchyNavigator::getAllInputFields(scanRoot);
    int count = static_cast<int>(this->textInputVector.size());
    int currentIndex = -1;
    for (size_t i = 0; i < this->textInputVector.size(); ++i) {
        auto& input = this->textInputVector[i];
        if (input && input->getTag() == focused->getTag()) {
            currentIndex = static_cast<int>(i);
            break;
        }
    }
    this->textInputVector.clear();
   // 发送 focusDidSet 事件到 JS 层
    if (currentIndex >= 0) {
       auto rnInstancePtr = this->m_deps->rnInstance.lock();
       if (rnInstancePtr != nullptr) {
           folly::dynamic payload = folly::dynamic::object
               ("current", currentIndex)
               ("count", count);
           rnInstancePtr->postMessageToArkTS("T3Keyboard::focusDidSet", payload);
       }
   }
}

void KeyboardControllerViewComponentInstance::onFocus() {
    postFocusedInputChanged();
    this->focusDidSet();
    syncUpLayout();
}

void KeyboardControllerViewComponentInstance::onBlur() {
    auto focusedInput = findFocusedTextInput();
    if (focusedInput) {
        m_lastFocusedInputTag = static_cast<int>(focusedInput->getTag());
    }
    postFocusedInputChanged();
    clearFocusedInputLayoutObserver();
    m_lastLayoutEvent = FocusedInputLayoutData{};
    if (m_eventEmitter && this->enabled) {
        facebook::react::KeyboardControllerViewEventEmitter::InputLayoutEvent payload = {};
        payload.target = -1;
        payload.parentScrollViewTarget = -1;
        m_eventEmitter->onFocusedInputLayoutChanged(payload);
    }
}

/**
 * 设置焦点到指定方向的输入框
 * 实现逻辑仿照 iOS ViewHierarchyNavigator.swift
 * @param direction "next" | "prev"
 */
void KeyboardControllerViewComponentInstance::setFocusTo(const std::string& direction) {
    if (direction != "next" && direction != "prev") {
        DLOG(WARNING) << "setFocusTo: invalid direction, must be 'next' or 'prev'";
        return;
    }
    auto currentFocus = this->findFocusedTextInput();
    if (!currentFocus) {
        DLOG(INFO) << "no current focus available";
        return;
    }
    // 使用 ViewHierarchyNavigator 查找目标输入框
    auto targetInput = ViewHierarchyNavigator::setFocusTo(direction, currentFocus);
    if (targetInput) {
        DLOG(INFO) << "setFocusTo: found target, requesting focus, tag=" << targetInput->getTag();
        // 获取 ArkUI_NodeHandle 并请求焦点
        ArkUINode& node = targetInput->getLocalRootArkUINode();
        ArkUI_NodeHandle nodeHandle = node.getArkUINodeHandle();
        // API 13+; use the public native API rather than loading libraries dynamically.
        if (!nodeHandle || OH_ArkUI_FocusRequest(nodeHandle) != ARKUI_ERROR_CODE_NO_ERROR) {
            DLOG(WARNING) << "KeyboardController: focus request failed";
        }
    } else {
        DLOG(INFO) << "setFocusTo: no target input found in direction " << direction;
    }
    this->textInputVector.clear();
}

TextInputComponentInstance::Shared KeyboardControllerViewComponentInstance::findFocusedTextInput() {
    std::function<TextInputComponentInstance::Shared(ComponentInstance::Shared)> findFocused;
    findFocused = [&](ComponentInstance::Shared component) -> TextInputComponentInstance::Shared {
        if (!component) {
            return nullptr;
        }
        if (auto input = std::dynamic_pointer_cast<TextInputComponentInstance>(component)) {
            if (input->getLocalRootArkUINode().isFocused()) {
                return input;
            }
        }
        for (const auto &child : component->getChildren()) {
            // Skip nested KeyboardControllerView instances — each instance
            // should only manage the input fields in its own subtree to avoid
            // duplicate focus operations when KeyboardProvider is nested.
            const std::string& childName = child->getComponentName();
            if (childName == "KeyboardControllerView") {
                continue;
            }
            if (auto input = findFocused(child)) {
                return input;
            }
        }
        return nullptr;
    };
    return findFocused(this->shared_from_this());
}

int KeyboardControllerViewComponentInstance::findParentScrollViewTarget(ComponentInstance::Shared const &input) {
    auto parent = input->getParent().lock();
    while (parent != nullptr) {
        if (parent->getComponentName().find("ScrollView") != std::string::npos) {
            return static_cast<int>(parent->getTag());
        }
        parent = parent->getParent().lock();
    }
    return -1;
}

double KeyboardControllerViewComponentInstance::pxToVp(double px) const {
    auto pointScaleFactor = this->getLayoutMetrics().pointScaleFactor;
    return pointScaleFactor == 0.0 ? px : px / pointScaleFactor;
}

void KeyboardControllerViewComponentInstance::textSelectionEventReceiver(ArkUI_NodeEvent *event) {
    if (event == nullptr) {
        return;
    }
    auto eventType = OH_ArkUI_NodeEvent_GetEventType(event);
    auto handle = OH_ArkUI_NodeEvent_GetNodeHandle(event);
    auto observerIt = g_inputObservers.find(handle);
    if (observerIt == g_inputObservers.end()) {
        return;
    }
    auto input = observerIt->second.input.lock();
    if (!input) {
        return;
    }
    auto instances = observerIt->second.lockInstances();
    std::erase_if(instances, [](auto const &instance) { return !instance->enabled; });

    if (eventType == NODE_EVENT_ON_AREA_CHANGE &&
        OH_ArkUI_NodeEvent_GetTargetId(event) == KBC_FOCUSED_INPUT_AREA_CHANGE_TARGET_ID) {
        for (auto const &instance : instances) {
            if (instance->m_observedFocusedInputHandle == handle) {
                instance->syncUpLayout(input);
            }
        }
        return;
    }
    if (eventType == NODE_ON_BLUR) {
        for (auto const &instance : instances) {
            if (instance->m_observedFocusedInputHandle == nullptr ||
                instance->m_observedFocusedInputHandle == handle) {
                instance->onBlur();
            }
        }
        return;
    }
    if (eventType == NODE_ON_FOCUS) {
        for (auto const &instance : instances) {
            instance->postFocusedInputChanged();
            instance->focusDidSet();
            instance->syncUpLayout(input);
        }
        return;
    }

    const auto *focusStatus = NativeNodeApi::getInstance()->getAttribute(handle, NODE_FOCUS_STATUS);
    if (focusStatus == nullptr || focusStatus->value == nullptr ||
        focusStatus->size < 1 || focusStatus->value[0].i32 == 0) {
        return;
    }

    // Never forward secure text values into keyboard events.
    if (eventType == NODE_TEXT_INPUT_ON_CHANGE ||
        eventType == NODE_TEXT_INPUT_ON_CHANGE_WITH_PREVIEW_TEXT ||
        eventType == NODE_TEXT_AREA_ON_CHANGE ||
        eventType == NODE_TEXT_AREA_ON_CHANGE_WITH_PREVIEW_TEXT) {
        auto props = std::dynamic_pointer_cast<const facebook::react::TextInputProps>(input->getProps());
        if (!props || props->traits.secureTextEntry) return;
        auto textAttribute = eventType == NODE_TEXT_INPUT_ON_CHANGE ||
                eventType == NODE_TEXT_INPUT_ON_CHANGE_WITH_PREVIEW_TEXT
            ? NODE_TEXT_INPUT_TEXT
            : NODE_TEXT_AREA_TEXT;
        const auto *text = NativeNodeApi::getInstance()->getAttribute(handle, textAttribute);
        if (text != nullptr && text->string != nullptr) {
            for (auto const &instance : instances) {
                instance->onChange(std::string(text->string), input);
            }
        }
        return;
    }

    if (eventType != NODE_TEXT_INPUT_ON_TEXT_SELECTION_CHANGE &&
        eventType != NODE_TEXT_AREA_ON_TEXT_SELECTION_CHANGE) {
        return;
    }
    auto componentEvent = OH_ArkUI_NodeEvent_GetNodeComponentEvent(event);
    if (componentEvent == nullptr) {
        return;
    }
    for (auto const &instance : instances) {
        instance->syncUpLayout(input);
        instance->dispatchSelectionToJS(
            static_cast<int>(input->getTag()),
            componentEvent->data[0].i32,
            componentEvent->data[1].i32);
    }
}

void KeyboardControllerViewComponentInstance::clearFocusedInputLayoutObserver() {
    m_observedFocusedInputHandle = nullptr;
}

void KeyboardControllerViewComponentInstance::updateFocusedInputLayoutObserver(
    TextInputComponentInstance::Shared const &focusedInput) {
    ArkUI_NodeHandle handle = focusedInput
        ? focusedInput->getLocalRootArkUINode().getArkUINodeHandle()
        : nullptr;
    if (handle == m_observedFocusedInputHandle) {
        return;
    }
    clearFocusedInputLayoutObserver();
    if (handle == nullptr) {
        return;
    }
    auto observerIt = g_inputObservers.find(handle);
    if (observerIt == g_inputObservers.end()) {
        findTextInputComponents(focusedInput);
        observerIt = g_inputObservers.find(handle);
    }
    if (observerIt == g_inputObservers.end()) {
        return;
    }
    auto *nodeApi = NativeNodeApi::getInstance();
    auto registerRet = observerIt->second.areaEventRegistered
        ? ARKUI_ERROR_CODE_NO_ERROR
        : nodeApi->registerNodeEvent(
              handle, NODE_EVENT_ON_AREA_CHANGE, KBC_FOCUSED_INPUT_AREA_CHANGE_TARGET_ID, nullptr);
    if (registerRet != ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    observerIt->second.areaEventRegistered = true;
    m_observedFocusedInputHandle = handle;
}

void KeyboardControllerViewComponentInstance::syncUpLayout() {
    auto focusedInput = findFocusedTextInput();
    syncUpLayout(focusedInput);
}

void KeyboardControllerViewComponentInstance::syncUpLayout(
    TextInputComponentInstance::Shared const &focusedInput) {
    if (!focusedInput) {
        clearFocusedInputLayoutObserver();
        return;
    }
    updateFocusedInputLayoutObserver(focusedInput);
    ArkUI_NodeHandle handle = focusedInput->getLocalRootArkUINode().getArkUINodeHandle();
    ArkUI_IntOffset windowOffset{};
    ArkUI_IntOffset localOffset{};
    ArkUI_IntSize size{};
    if (handle == nullptr ||
        OH_ArkUI_NodeUtils_GetLayoutPositionInWindow(handle, &windowOffset) != ARKUI_ERROR_CODE_NO_ERROR ||
        OH_ArkUI_NodeUtils_GetLayoutPosition(handle, &localOffset) != ARKUI_ERROR_CODE_NO_ERROR ||
        OH_ArkUI_NodeUtils_GetLayoutSize(handle, &size) != ARKUI_ERROR_CODE_NO_ERROR) {
        return;
    }
    FocusedInputLayoutData event;
    event.absoluteX = pxToVp(windowOffset.x);
    event.absoluteY = pxToVp(windowOffset.y);
    event.x = pxToVp(localOffset.x);
    event.y = pxToVp(localOffset.y);
    event.width = pxToVp(size.width);
    event.height = pxToVp(size.height);
    event.target = static_cast<int>(focusedInput->getTag());
    event.parentScrollViewTarget = findParentScrollViewTarget(focusedInput);
    // 1.23 contentX/Y are in *scroll content* coordinates, never cursor
    // coordinates. Sum Fabric frames to the nearest ScrollView, excluding
    // its viewport position and current scroll offset. No scroll ancestor: 0.
    if (event.parentScrollViewTarget != -1) {
        auto node = std::static_pointer_cast<ComponentInstance>(focusedInput);
        while (node && node->getTag() != event.parentScrollViewTarget) {
            const auto origin = node->getLayoutMetrics().frame.origin;
            event.contentX += origin.x;
            event.contentY += origin.y;
            node = node->getParent().lock();
        }
        if (!node) return;
    }
    dispatchLayoutToJS(event);
    dispatchKeyboardFocusChangedIfNeeded(focusedInput);
}

void KeyboardControllerViewComponentInstance::dispatchLayoutToJS(FocusedInputLayoutData const &event) {
    if (event == m_lastLayoutEvent) {
        return;
    }
    m_lastLayoutEvent = event;
    if (!m_eventEmitter || !this->enabled) {
        return;
    }
    facebook::react::KeyboardControllerViewEventEmitter::InputLayoutEvent payload = {};
    payload.target = event.target;
    payload.parentScrollViewTarget = event.parentScrollViewTarget;
    payload.layout.absoluteX = event.absoluteX;
    payload.layout.absoluteY = event.absoluteY;
    payload.layout.x = event.x;
    payload.layout.y = event.y;
    payload.layout.contentX = event.contentX;
    payload.layout.contentY = event.contentY;
    payload.layout.width = event.width;
    payload.layout.height = event.height;
    m_eventEmitter->onFocusedInputLayoutChanged(payload);
}

void KeyboardControllerViewComponentInstance::dispatchKeyboardFocusChangedIfNeeded(
    TextInputComponentInstance::Shared const &focusedInput) {
    if (m_isHandlingKeyboardHeightChange) {
        return;
    }

    if (!this->enabled || !m_eventEmitter || this->keyboardHeight <= 0) {
        return;
    }
    int target = static_cast<int>(focusedInput->getTag());
    if (m_lastKeyboardEventTarget == -1 || target == m_lastKeyboardEventTarget) {
        return;
    }
    facebook::react::KeyboardControllerViewEventEmitter::MoveEvent event = {
        this->keyboardHeight, 1.0, 0, target};
    m_lastKeyboardEventTarget = target;
    m_eventEmitter->onKeyboardMoveStart(event);
    dispatchMotion("onKeyboardMoveEnd", event);
    m_eventEmitter->onKeyboardMoveEnd(event);
}

void KeyboardControllerViewComponentInstance::postFocusedInputChanged() {
    auto focusedInput = findFocusedTextInput();
    int target = -1;
    std::string type = "default";
    if (focusedInput) {
        target = static_cast<int>(focusedInput->getTag());
        auto props = std::dynamic_pointer_cast<const facebook::react::TextInputProps>(focusedInput->getProps());
        if (props) {
            type = keyboardTypeToString(props->traits.keyboardType);
        }
    }
    auto rnInstancePtr = this->m_deps->rnInstance.lock();
    if (rnInstancePtr != nullptr) {
        folly::dynamic payload = folly::dynamic::object("target", target)("type", type);
        rnInstancePtr->postMessageToArkTS("T3Keyboard::focusedInputChanged", std::move(payload));
    }
}
} // namespace rnoh
