"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

var TurboModuleRegistry = require("react-native/Libraries/TurboModule/TurboModuleRegistry");

function getAlertManager() {
  return TurboModuleRegistry.get("AlertManager");
}

var Alert = {
  alert: function (title, message, buttons, options) {
    var manager = getAlertManager();
    if (!manager || typeof manager.alert !== "function") {
      return;
    }
    var constants =
      typeof manager.getConstants === "function"
        ? manager.getConstants()
        : {
            buttonClicked: "buttonClicked",
            dismissed: "dismissed",
            primaryButton: -1,
            secondaryButton: -2,
            tertiaryButton: -3,
          };
    var config = {
      title: title || "",
      message: message || "",
      cancelable: options && typeof options.cancelable === "boolean" ? options.cancelable : true,
    };
    var validButtons =
      Array.isArray(buttons) && buttons.length > 0 ? buttons.slice(0, 3) : [{ text: "OK" }];

    // Match iOS button ordering: primary = last (confirm/action), secondary = cancel/middle, tertiary = first
    var primaryBtn = validButtons[validButtons.length - 1];
    var secondaryBtn = validButtons.length >= 2 ? validButtons[validButtons.length - 2] : undefined;
    var tertiaryBtn = validButtons.length >= 3 ? validButtons[0] : undefined;

    if (primaryBtn) config.primaryButton = primaryBtn.text || "OK";
    if (secondaryBtn) config.secondaryButton = secondaryBtn.text || "Cancel";
    if (tertiaryBtn) config.tertiaryButton = tertiaryBtn.text || "";

    manager.alert(
      config,
      function (err) {
        if (err) console.warn("[T3Alert]", err);
      },
      function (action, buttonKey) {
        if (action === constants.buttonClicked) {
          if (buttonKey === constants.primaryButton) {
            if (primaryBtn && primaryBtn.onPress) primaryBtn.onPress();
          } else if (buttonKey === constants.secondaryButton) {
            if (secondaryBtn && secondaryBtn.onPress) secondaryBtn.onPress();
          } else if (buttonKey === constants.tertiaryButton) {
            if (tertiaryBtn && tertiaryBtn.onPress) tertiaryBtn.onPress();
          }
        } else if (action === constants.dismissed) {
          if (options && options.onDismiss) options.onDismiss();
        }
      },
    );
  },

  prompt: function (
    title,
    message,
    callbackOrButtons,
    _type,
    _defaultValue,
    _keyboardType,
    options,
  ) {
    if (Array.isArray(callbackOrButtons)) {
      Alert.alert(title, message, callbackOrButtons, options);
    } else {
      Alert.alert(
        title,
        message,
        [
          {
            text: "OK",
            onPress: function () {
              if (typeof callbackOrButtons === "function") callbackOrButtons("");
            },
          },
        ],
        options,
      );
    }
  },
};

exports.default = Alert;
module.exports = Alert;
module.exports.default = Alert;
