/* oxlint-disable eslint/no-unused-vars eslint/no-unused-expressions react/refs react/memo-dependencies -- Legacy Harmony CJS FlatList shim for @legendapp/list */
"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { FlatList, Keyboard, StyleSheet } = require("react-native");

function readInsetNumber(src) {
  if (typeof src === "number" && Number.isFinite(src) && src > 0) return src;
  if (src && typeof src === "object") {
    if (typeof src.get === "function") {
      try {
        const v = src.get();
        if (typeof v === "number" && Number.isFinite(v) && v > 0) return v;
      } catch {}
    }
    if (typeof src.value === "number" && Number.isFinite(src.value) && src.value > 0) {
      return src.value;
    }
  }
  return 0;
}

const LegendList = React.forwardRef(function HarmonyLegendList(props, ref) {
  const innerRef = React.useRef(null);
  const listenersRef = React.useRef(new Set());
  const scrollMetricsRef = React.useRef({
    scroll: 0,
    scrollLength: 0,
    contentLength: 0,
    distanceFromEnd: 0,
    isAtEnd: true,
    isAtStart: true,
    isFollowingEnd: true,
    totalSize: 0,
    footerSize: 0,
    headerSize: 0,
    data: [],
    startBuffered: 0,
    endBuffered: -1,
    sizes: new Map(),
    indexByKey: function () {
      return undefined;
    },
    positionAtIndex: function () {
      return undefined;
    },
    positionByKey: function () {
      return undefined;
    },
    sizeAtIndex: function () {
      return 0;
    },
    elementAtIndex: function () {
      return undefined;
    },
    listenToPosition: function () {
      return function () {};
    },
    listen: function (keyOrCb, maybeCb) {
      var fn =
        typeof keyOrCb === "function" ? keyOrCb : typeof maybeCb === "function" ? maybeCb : null;
      if (fn) {
        listenersRef.current.add(fn);
        return function () {
          listenersRef.current.delete(fn);
        };
      }
      return function () {};
    },
  });

  const {
    data,
    dataKey,
    renderItem,
    keyExtractor,
    getItemType,
    onScroll,
    onStartReached,
    onStartReachedThreshold,
    onEndReached,
    onContentSizeChange,
    contentContainerStyle,
    estimatedItemSize,
    getEstimatedItemSize,
    getFixedItemSize,
    estimatedListSize,
    recycleItems,
    maintainScrollAtEnd,
    maintainScrollAtEndThreshold,
    maintainVisibleContentPosition,
    alignItemsAtEnd,
    initialScrollAtEnd,
    waitForInitialLayout,
    drawDistance,
    suggestEstimatedItemSize,
    enableAverages,
    renderScrollComponent,
    ScrollViewComponent,
    applyWorkaroundForContentInsetHitTestBug,
    anchoredEndSpace,
    contentInsetEndAdjustment,
    keyboardOffset,
    freeze,
    alwaysRender,
    scrollsChildToFocus,
    keyboardLiftBehavior,
    scrollToOverflowEnabled,
    onItemSizeChanged,
    onLoad,
    onReady,
    ...rest
  } = props;

  const safeData = Array.isArray(data) ? data : [];
  const [reportedBottomInset, setReportedBottomInset] = React.useState(function () {
    return readInsetNumber(contentInsetEndAdjustment);
  });
  const [reportedTopInset, setReportedTopInset] = React.useState(0);
  const syncEndAdjustment = React.useCallback(
    function () {
      const next = readInsetNumber(contentInsetEndAdjustment);
      setReportedBottomInset(function (prev) {
        return Math.abs(prev - next) >= 1 ? next : prev;
      });
    },
    [contentInsetEndAdjustment],
  );
  const readsLiveEndAdjustment =
    contentInsetEndAdjustment !== null &&
    typeof contentInsetEndAdjustment === "object" &&
    (typeof contentInsetEndAdjustment.get === "function" ||
      "value" in contentInsetEndAdjustment);
  React.useEffect(
    function () {
      syncEndAdjustment();
      if (!contentInsetEndAdjustment) return undefined;
      const t1 = setTimeout(syncEndAdjustment, 120);
      const t2 = setTimeout(syncEndAdjustment, 400);
      // Reanimated SharedValue updates on the UI thread never re-render this shim; sample it so
      // the FlatList bottom padding follows contentInsetEndAdjustment (composer/floating insets).
      const pollId = readsLiveEndAdjustment ? setInterval(syncEndAdjustment, 120) : null;
      let subShow = null;
      let subHide = null;
      try {
        if (Keyboard && typeof Keyboard.addListener === "function") {
          subShow = Keyboard.addListener("keyboardDidShow", syncEndAdjustment);
          subHide = Keyboard.addListener("keyboardDidHide", syncEndAdjustment);
        }
      } catch {}
      return function () {
        clearTimeout(t1);
        clearTimeout(t2);
        if (pollId !== null) clearInterval(pollId);
        try {
          subShow && subShow.remove && subShow.remove();
        } catch {}
        try {
          subHide && subHide.remove && subHide.remove();
        } catch {}
      };
    },
    [syncEndAdjustment, safeData.length, dataKey],
  );
  const startReachedFiredRef = React.useRef(false);
  const prevFirstKeyRef = React.useRef(null);
  const prevDataLenRef = React.useRef(safeData.length);
  const prevContentHeightRef = React.useRef(0);
  const initialScrolledKeyRef = React.useRef(null);

  const resolveKey = React.useCallback(
    function (item, index) {
      if (typeof keyExtractor === "function") {
        try {
          return String(keyExtractor(item, index));
        } catch {}
      }
      return String(index);
    },
    [keyExtractor],
  );

  // Reset start-reached guard when list grows (older history page prepended)
  scrollMetricsRef.current.data = safeData;
  const firstKey = safeData.length > 0 ? resolveKey(safeData[0], 0) : null;
  const prependedRef = React.useRef(false);
  if (
    safeData.length > prevDataLenRef.current &&
    prevFirstKeyRef.current !== null &&
    firstKey !== prevFirstKeyRef.current
  ) {
    prependedRef.current = true;
    startReachedFiredRef.current = false;
  } else if (safeData.length !== prevDataLenRef.current) {
    startReachedFiredRef.current = false;
  }
  prevFirstKeyRef.current = firstKey;
  prevDataLenRef.current = safeData.length;

  React.useImperativeHandle(
    ref,
    function () {
      return {
        scrollToIndex: function (params) {
          try {
            innerRef.current && innerRef.current.scrollToIndex(params);
          } catch {}
        },
        scrollToOffset: function (params) {
          try {
            innerRef.current && innerRef.current.scrollToOffset(params);
          } catch {}
        },
        scrollToEnd: function (params) {
          try {
            innerRef.current && innerRef.current.scrollToEnd(params);
          } catch {}
        },
        scrollToItem: function (params) {
          try {
            innerRef.current && innerRef.current.scrollToItem(params);
          } catch {}
        },
        getNativeScrollRef: function () {
          return innerRef.current;
        },
        getState: function () {
          return scrollMetricsRef.current;
        },
        anchorVisibleContent: function (opts) {
          var key =
            opts && opts.key != null ? String(opts.key) : firstKey != null ? String(firstKey) : "";
          return {
            key: key,
            index: 0,
            offset: scrollMetricsRef.current.scroll || 0,
          };
        },
        cancelScroll: function () {},
        releaseAnchor: function () {},
        setItemSize: function (key, size) {
          if (
            key != null &&
            size &&
            typeof size.height === "number" &&
            Number.isFinite(size.height)
          ) {
            scrollMetricsRef.current.sizes.set(String(key), size.height);
          }
        },
        reportContentInset: function (inset) {
          if (!inset || typeof inset !== "object") return;
          if (
            typeof inset.bottom === "number" &&
            Number.isFinite(inset.bottom) &&
            inset.bottom >= 0
          ) {
            setReportedBottomInset(function (prev) {
              return Math.abs(prev - inset.bottom) >= 1 ? inset.bottom : prev;
            });
          }
          if (typeof inset.top === "number" && Number.isFinite(inset.top) && inset.top >= 0) {
            setReportedTopInset(function (prev) {
              return Math.abs(prev - inset.top) >= 1 ? inset.top : prev;
            });
          }
        },
        scrollIndexIntoView: function (params) {
          try {
            innerRef.current && innerRef.current.scrollToIndex(params);
          } catch {}
        },
        flashScrollIndicators: function () {
          try {
            innerRef.current &&
              innerRef.current.flashScrollIndicators &&
              innerRef.current.flashScrollIndicators();
          } catch {}
        },
      };
    },
    [],
  );

  const loadedKeyRef = React.useRef(null);
  const readyKeyRef = React.useRef(null);
  const onLoadRef = React.useRef(onLoad);
  const onReadyRef = React.useRef(onReady);
  onLoadRef.current = onLoad;
  onReadyRef.current = onReady;
  const currentKey = dataKey !== undefined && dataKey !== null ? String(dataKey) : "__default__";
  const hasData = safeData.length > 0;
  React.useEffect(
    function () {
      const token = currentKey + ":" + (hasData ? "1" : "0");
      if (loadedKeyRef.current !== token && typeof onLoadRef.current === "function") {
        loadedKeyRef.current = token;
        try {
          onLoadRef.current({ elapsedTimeInMs: 0 });
        } catch {}
      }
      if (readyKeyRef.current !== token && typeof onReadyRef.current === "function") {
        readyKeyRef.current = token;
        try {
          onReadyRef.current();
        } catch {}
      }
    },
    [currentKey, hasData],
  );

  const notifyListeners = React.useCallback(function () {
    listenersRef.current.forEach(function (cb) {
      try {
        cb(scrollMetricsRef.current);
      } catch {}
    });
  }, []);

  const wrappedRenderItem = React.useCallback(
    function (info) {
      if (typeof renderItem !== "function") return null;
      const itemType =
        typeof getItemType === "function" ? getItemType(info.item, info.index) : undefined;
      return renderItem({
        item: info.item,
        index: info.index,
        type: itemType,
        separators: info.separators,
      });
    },
    [renderItem, getItemType],
  );

  const wrappedOnScroll = React.useCallback(
    function (e) {
      try {
        const ne = e && e.nativeEvent;
        if (ne && ne.contentOffset && ne.layoutMeasurement && ne.contentSize) {
          const y = ne.contentOffset.y || 0;
          const h = ne.layoutMeasurement.height || 0;
          const ch = ne.contentSize.height || 0;
          const dist = Math.max(0, ch - (y + h));
          const endThresholdRatio =
            typeof maintainScrollAtEndThreshold === "number" ? maintainScrollAtEndThreshold : 0.1;
          const endThresholdPx = Math.max(24, h * endThresholdRatio);
          const startThresholdRatio =
            typeof onStartReachedThreshold === "number" ? onStartReachedThreshold : 0.2;
          const startThresholdPx = Math.max(32, h * startThresholdRatio);
          const isAtEnd = y + h >= ch - endThresholdPx;
          const isAtStart = y <= 4;

          scrollMetricsRef.current = {
            ...scrollMetricsRef.current,
            scroll: y,
            scrollLength: h,
            contentLength: ch,
            distanceFromEnd: dist,
            totalSize: ch,
            isAtStart: isAtStart,
            isAtEnd: isAtEnd,
            isFollowingEnd: isAtEnd,
          };
          notifyListeners();

          if (typeof onStartReached === "function" && ch > h) {
            if (y <= startThresholdPx) {
              if (!startReachedFiredRef.current) {
                startReachedFiredRef.current = true;
                try {
                  onStartReached({ distanceFromStart: Math.max(0, y) });
                } catch {}
              }
            } else if (y > startThresholdPx * 1.5) {
              startReachedFiredRef.current = false;
            }
          }
        }
      } catch {}
      if (typeof onScroll === "function") onScroll(e);
    },
    [
      onScroll,
      onStartReached,
      onStartReachedThreshold,
      maintainScrollAtEndThreshold,
      notifyListeners,
    ],
  );

  const wrappedOnContentSizeChange = React.useCallback(
    function (w, ch) {
      const prevCh = prevContentHeightRef.current;
      prevContentHeightRef.current = ch;
      const metrics = scrollMetricsRef.current;
      scrollMetricsRef.current = {
        ...metrics,
        contentLength: ch,
        totalSize: ch,
      };
      notifyListeners();

      if (
        initialScrollAtEnd &&
        safeData.length > 0 &&
        ch > 0 &&
        initialScrolledKeyRef.current !== currentKey
      ) {
        initialScrolledKeyRef.current = currentKey;
        try {
          innerRef.current && innerRef.current.scrollToEnd({ animated: false });
        } catch {}
      } else if (
        maintainVisibleContentPosition &&
        prependedRef.current &&
        prevCh > 0 &&
        ch > prevCh
      ) {
        prependedRef.current = false;
        const delta = ch - prevCh;
        const targetOffset = Math.max(0, (metrics.scroll || 0) + delta);
        try {
          innerRef.current &&
            innerRef.current.scrollToOffset({ offset: targetOffset, animated: false });
        } catch {}
      } else if (maintainScrollAtEnd && metrics.isAtEnd && ch > prevCh) {
        try {
          innerRef.current && innerRef.current.scrollToEnd({ animated: false });
        } catch {}
      }

      if (typeof onContentSizeChange === "function") {
        onContentSizeChange(w, ch);
      }
    },
    [
      initialScrollAtEnd,
      safeData.length,
      currentKey,
      maintainVisibleContentPosition,
      maintainScrollAtEnd,
      onContentSizeChange,
      notifyListeners,
    ],
  );

  const resolvedMaintainVisibleContentPosition =
    maintainVisibleContentPosition === true
      ? { minIndexForVisible: 0 }
      : maintainVisibleContentPosition && typeof maintainVisibleContentPosition === "object"
        ? maintainVisibleContentPosition
        : undefined;

  const propContentInset =
    rest && rest.contentInset && typeof rest.contentInset === "object" ? rest.contentInset : null;
  const endAdjNow = readInsetNumber(contentInsetEndAdjustment);
  const propBottomInset =
    propContentInset &&
    typeof propContentInset.bottom === "number" &&
    Number.isFinite(propContentInset.bottom)
      ? Math.max(0, propContentInset.bottom)
      : 0;
  const propTopInset =
    propContentInset &&
    typeof propContentInset.top === "number" &&
    Number.isFinite(propContentInset.top)
      ? Math.max(0, propContentInset.top)
      : 0;
  const keyboardBottomOffset =
    typeof keyboardOffset === "number" && Number.isFinite(keyboardOffset) && keyboardOffset > 0
      ? keyboardOffset
      : 0;
  const anchoredSpace =
    typeof anchoredEndSpace === "number" &&
    Number.isFinite(anchoredEndSpace) &&
    anchoredEndSpace > 0
      ? anchoredEndSpace
      : 0;
  const effectiveBottomInset = Math.max(
    reportedBottomInset,
    endAdjNow,
    propBottomInset,
    keyboardBottomOffset,
    anchoredSpace,
  );
  const effectiveTopInset = Math.max(reportedTopInset, propTopInset);
  const flatContentStyle = contentContainerStyle ? StyleSheet.flatten(contentContainerStyle) : null;
  const basePaddingBottom =
    flatContentStyle && typeof flatContentStyle.paddingBottom === "number"
      ? flatContentStyle.paddingBottom
      : 0;
  const basePaddingTop =
    flatContentStyle && typeof flatContentStyle.paddingTop === "number"
      ? flatContentStyle.paddingTop
      : 0;
  const insetStyle =
    effectiveBottomInset > 0 || effectiveTopInset > 0
      ? {
          ...(effectiveBottomInset > 0
            ? { paddingBottom: basePaddingBottom + effectiveBottomInset }
            : null),
          ...(effectiveTopInset > 0 ? { paddingTop: basePaddingTop + effectiveTopInset } : null),
        }
      : null;

  const resolvedContentContainerStyle = alignItemsAtEnd
    ? [{ flexGrow: 1, justifyContent: "flex-end" }, contentContainerStyle, insetStyle]
    : insetStyle
      ? [contentContainerStyle, insetStyle]
      : contentContainerStyle;

  return React.createElement(FlatList, {
    ...rest,
    ref: innerRef,
    data: safeData,
    renderItem: wrappedRenderItem,
    keyExtractor:
      keyExtractor ||
      function (_item, index) {
        return String(index);
      },
    contentContainerStyle: resolvedContentContainerStyle,
    maintainVisibleContentPosition: resolvedMaintainVisibleContentPosition,
    onScroll: wrappedOnScroll,
    onContentSizeChange: wrappedOnContentSizeChange,
    onEndReached: onEndReached,
    scrollEventThrottle: rest.scrollEventThrottle || 16,
    removeClippedSubviews: false,
    onScrollToIndexFailed:
      rest.onScrollToIndexFailed ||
      function (info) {
        try {
          const est =
            (info && typeof info.averageItemLength === "number" ? info.averageItemLength : 72) *
            (info && typeof info.index === "number" ? info.index : 0);
          innerRef.current &&
            innerRef.current.scrollToOffset({ offset: Math.max(0, est), animated: false });
        } catch {}
      },
  });
});

function useViewabilityAmount(_id, _cb) {}
function useKeyboardScrollToEnd() {
  return { onScroll: undefined };
}

exports.LegendList = LegendList;
exports.AnimatedLegendList = LegendList;
exports.KeyboardAwareLegendList = LegendList;
exports.useViewabilityAmount = useViewabilityAmount;
exports.useKeyboardScrollToEnd = useKeyboardScrollToEnd;
exports.default = LegendList;
