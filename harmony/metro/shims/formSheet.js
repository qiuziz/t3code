/* oxlint-disable react/refs react/memo-dependencies -- Harmony CJS Modal shim for react-native-screens FormSheet */
"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.SheetBase = SheetBase;

var React = require("react");
var RN = require("react-native");

function resolveSheetHeightPercent(detents, initialDetentIndex) {
  if (!Array.isArray(detents) || detents.length === 0) return "88%";
  var idx =
    initialDetentIndex === "last"
      ? detents.length - 1
      : typeof initialDetentIndex === "number" &&
          initialDetentIndex >= 0 &&
          initialDetentIndex < detents.length
        ? initialDetentIndex
        : 0;
  var raw = detents[idx];
  var num = typeof raw === "number" ? raw : raw === "large" ? 0.92 : raw === "medium" ? 0.6 : 0.88;
  if (!Number.isFinite(num) || num <= 0) return "88%";
  if (num > 1) num = 0.92;
  return Math.round(Math.max(0.35, Math.min(0.95, num)) * 100) + "%";
}

function SheetBase(props) {
  var isOpen = Boolean(props.isOpen);
  var onDismiss = props.onDismiss;
  var onNativeDismiss = props.onNativeDismiss;
  var onWillAppear = props.onWillAppear;
  var onDidAppear = props.onDidAppear;
  var onWillDisappear = props.onWillDisappear;
  var onDidDisappear = props.onDidDisappear;
  var preventNativeDismiss = Boolean(props.preventNativeDismiss);
  var onNativeDismissPrevented = props.onNativeDismissPrevented;
  var detents = props.detents;
  var initialDetentIndex = props.initialDetentIndex;
  var prefersGrabberVisible = props.prefersGrabberVisible;
  var preferredCornerRadius =
    typeof props.preferredCornerRadius === "number" ? props.preferredCornerRadius : 28;
  var flatContainer = RN.StyleSheet.flatten(props.nativeContainerStyle) || {};
  var colorScheme =
    RN.Appearance && typeof RN.Appearance.getColorScheme === "function"
      ? RN.Appearance.getColorScheme()
      : "light";
  var sheetBg = flatContainer.backgroundColor || (colorScheme === "dark" ? "#161618" : "#FFFFFF");

  var dismissedRef = React.useRef(false);
  var prevOpenRef = React.useRef(false);

  React.useEffect(
    function () {
      if (isOpen && !prevOpenRef.current) {
        dismissedRef.current = false;
        if (typeof onWillAppear === "function") onWillAppear({ nativeEvent: {} });
        if (typeof onDidAppear === "function") onDidAppear({ nativeEvent: {} });
      } else if (!isOpen && prevOpenRef.current && !dismissedRef.current) {
        dismissedRef.current = true;
        if (typeof onWillDisappear === "function") onWillDisappear({ nativeEvent: {} });
        if (typeof onDidDisappear === "function") onDidDisappear({ nativeEvent: {} });
        if (typeof onDismiss === "function") onDismiss({ nativeEvent: {} });
      }
      prevOpenRef.current = isOpen;
    },
    [isOpen, onDismiss, onWillAppear, onDidAppear, onWillDisappear, onDidDisappear],
  );

  var handleUserDismiss = React.useCallback(
    function () {
      if (preventNativeDismiss) {
        if (typeof onNativeDismissPrevented === "function")
          onNativeDismissPrevented({ nativeEvent: {} });
        return;
      }
      if (dismissedRef.current) return;
      dismissedRef.current = true;
      if (typeof onWillDisappear === "function") onWillDisappear({ nativeEvent: {} });
      if (typeof onNativeDismiss === "function") onNativeDismiss({ nativeEvent: {} });
      if (typeof onDidDisappear === "function") onDidDisappear({ nativeEvent: {} });
      if (typeof onDismiss === "function") onDismiss({ nativeEvent: {} });
    },
    [
      preventNativeDismiss,
      onNativeDismissPrevented,
      onNativeDismiss,
      onDismiss,
      onWillDisappear,
      onDidDisappear,
    ],
  );

  if (!isOpen) {
    return null;
  }

  var heightPct = resolveSheetHeightPercent(detents, initialDetentIndex);

  return React.createElement(
    RN.Modal,
    {
      visible: true,
      transparent: true,
      animationType: "slide",
      statusBarTranslucent: true,
      onRequestClose: handleUserDismiss,
    },
    React.createElement(
      RN.View,
      { style: styles.root },
      React.createElement(RN.Pressable, {
        accessibilityLabel: "Dismiss sheet",
        style: styles.scrim,
        onPress: handleUserDismiss,
      }),
      React.createElement(
        RN.View,
        {
          style: [
            styles.sheet,
            {
              height: heightPct,
              backgroundColor: sheetBg,
              borderTopLeftRadius: preferredCornerRadius,
              borderTopRightRadius: preferredCornerRadius,
            },
          ],
        },
        prefersGrabberVisible !== false
          ? React.createElement(
              RN.View,
              { style: styles.grabberWrap },
              React.createElement(RN.View, { style: styles.grabber }),
            )
          : null,
        React.createElement(RN.View, { style: styles.body }, props.children),
      ),
    ),
  );
}

var styles = RN.StyleSheet.create({
  root: {
    flex: 1,
    justifyContent: "flex-end",
  },
  scrim: {
    position: "absolute",
    top: 0,
    left: 0,
    right: 0,
    bottom: 0,
    backgroundColor: "rgba(0,0,0,0.4)",
  },
  sheet: {
    width: "100%",
    overflow: "hidden",
    shadowColor: "#000",
    shadowOffset: { width: 0, height: -4 },
    shadowOpacity: 0.16,
    shadowRadius: 12,
  },
  grabberWrap: {
    alignItems: "center",
    paddingTop: 10,
    paddingBottom: 6,
  },
  grabber: {
    width: 36,
    height: 5,
    borderRadius: 2.5,
    backgroundColor: "rgba(128,128,128,0.4)",
  },
  body: {
    flex: 1,
  },
});
