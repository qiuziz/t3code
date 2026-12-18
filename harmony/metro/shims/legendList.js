"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { FlatList } = require("react-native");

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
    listen: function (cb) {
      if (typeof cb === "function") listenersRef.current.add(cb);
      return function () {
        if (typeof cb === "function") listenersRef.current.delete(cb);
      };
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
  const startReachedFiredRef = React.useRef(false);
  const prevFirstKeyRef = React.useRef(null);
  const prevDataLenRef = React.useRef(safeData.length);
  const prevContentHeightRef = React.useRef(0);

  const resolveKey = React.useCallback(function (item, index) {
    if (typeof keyExtractor === "function") {
      try {
        return String(keyExtractor(item, index));
      } catch {}
    }
    return String(index);
  }, [keyExtractor]);

  // Reset start-reached guard when list grows (older history page prepended)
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

  React.useImperativeHandle(ref, function () {
    return {
      scrollToIndex: function (params) { try { innerRef.current && innerRef.current.scrollToIndex(params); } catch {} },
      scrollToOffset: function (params) { try { innerRef.current && innerRef.current.scrollToOffset(params); } catch {} },
      scrollToEnd: function (params) { try { innerRef.current && innerRef.current.scrollToEnd(params); } catch {} },
      scrollToItem: function (params) { try { innerRef.current && innerRef.current.scrollToItem(params); } catch {} },
      getNativeScrollRef: function () { return innerRef.current; },
      getState: function () { return scrollMetricsRef.current; },
      reportContentInset: function () {},
      scrollIndexIntoView: function (params) { try { innerRef.current && innerRef.current.scrollToIndex(params); } catch {} },
      flashScrollIndicators: function () { try { innerRef.current && innerRef.current.flashScrollIndicators && innerRef.current.flashScrollIndicators(); } catch {} },
    };
  }, []);

  const loadedKeyRef = React.useRef(null);
  const readyKeyRef = React.useRef(null);
  const onLoadRef = React.useRef(onLoad);
  const onReadyRef = React.useRef(onReady);
  onLoadRef.current = onLoad;
  onReadyRef.current = onReady;
  const currentKey = dataKey !== undefined && dataKey !== null ? String(dataKey) : "__default__";
  const hasData = safeData.length > 0;
  React.useEffect(function () {
    const token = currentKey + ":" + (hasData ? "1" : "0");
    if (loadedKeyRef.current !== token && typeof onLoadRef.current === "function") {
      loadedKeyRef.current = token;
      try { onLoadRef.current({ elapsedTimeInMs: 0 }); } catch {}
    }
    if (readyKeyRef.current !== token && typeof onReadyRef.current === "function") {
      readyKeyRef.current = token;
      try { onReadyRef.current(); } catch {}
    }
  }, [currentKey, hasData]);

  const notifyListeners = React.useCallback(function () {
    listenersRef.current.forEach(function (cb) {
      try { cb(scrollMetricsRef.current); } catch {}
    });
  }, []);

  const wrappedRenderItem = React.useCallback(function (info) {
    if (typeof renderItem !== "function") return null;
    const itemType = typeof getItemType === "function" ? getItemType(info.item, info.index) : undefined;
    return renderItem({ item: info.item, index: info.index, type: itemType, separators: info.separators });
  }, [renderItem, getItemType]);

  const wrappedOnScroll = React.useCallback(function (e) {
    try {
      const ne = e && e.nativeEvent;
      if (ne && ne.contentOffset && ne.layoutMeasurement && ne.contentSize) {
        const y = ne.contentOffset.y || 0;
        const h = ne.layoutMeasurement.height || 0;
        const ch = ne.contentSize.height || 0;
        const dist = Math.max(0, ch - (y + h));
        const endThresholdRatio = typeof maintainScrollAtEndThreshold === "number" ? maintainScrollAtEndThreshold : 0.1;
        const endThresholdPx = Math.max(24, h * endThresholdRatio);
        const startThresholdRatio = typeof onStartReachedThreshold === "number" ? onStartReachedThreshold : 0.2;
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
              try { onStartReached({ distanceFromStart: Math.max(0, y) }); } catch {}
            }
          } else if (y > startThresholdPx * 1.5) {
            startReachedFiredRef.current = false;
          }
        }
      }
    } catch {}
    if (typeof onScroll === "function") onScroll(e);
  }, [onScroll, onStartReached, onStartReachedThreshold, maintainScrollAtEndThreshold, notifyListeners]);

  const wrappedOnContentSizeChange = React.useCallback(function (w, ch) {
    const prevCh = prevContentHeightRef.current;
    prevContentHeightRef.current = ch;
    const metrics = scrollMetricsRef.current;
    scrollMetricsRef.current = {
      ...metrics,
      contentLength: ch,
      totalSize: ch,
    };
    notifyListeners();

    if (maintainVisibleContentPosition && prependedRef.current && prevCh > 0 && ch > prevCh) {
      prependedRef.current = false;
      const delta = ch - prevCh;
      const targetOffset = Math.max(0, (metrics.scroll || 0) + delta);
      try {
        innerRef.current && innerRef.current.scrollToOffset({ offset: targetOffset, animated: false });
      } catch {}
    } else if (maintainScrollAtEnd && metrics.isAtEnd && ch > prevCh) {
      try {
        innerRef.current && innerRef.current.scrollToEnd({ animated: false });
      } catch {}
    }

    if (typeof onContentSizeChange === "function") {
      onContentSizeChange(w, ch);
    }
  }, [maintainVisibleContentPosition, maintainScrollAtEnd, onContentSizeChange, notifyListeners]);

  const resolvedMaintainVisibleContentPosition =
    maintainVisibleContentPosition === true
      ? { minIndexForVisible: 0 }
      : maintainVisibleContentPosition && typeof maintainVisibleContentPosition === "object"
        ? maintainVisibleContentPosition
        : undefined;

  const resolvedContentContainerStyle = alignItemsAtEnd
    ? [{ flexGrow: 1, justifyContent: "flex-end" }, contentContainerStyle]
    : contentContainerStyle;

  return React.createElement(FlatList, {
    ...rest,
    ref: innerRef,
    data: safeData,
    renderItem: wrappedRenderItem,
    keyExtractor: keyExtractor || function (_item, index) { return String(index); },
    contentContainerStyle: resolvedContentContainerStyle,
    maintainVisibleContentPosition: resolvedMaintainVisibleContentPosition,
    onScroll: wrappedOnScroll,
    onContentSizeChange: wrappedOnContentSizeChange,
    onEndReached: onEndReached,
    scrollEventThrottle: rest.scrollEventThrottle || 16,
    removeClippedSubviews: false,
  });
});

function useViewabilityAmount(_id, _cb) {}
function useKeyboardScrollToEnd() { return { onScroll: undefined }; }

exports.LegendList = LegendList;
exports.AnimatedLegendList = LegendList;
exports.KeyboardAwareLegendList = LegendList;
exports.useViewabilityAmount = useViewabilityAmount;
exports.useKeyboardScrollToEnd = useKeyboardScrollToEnd;
exports.default = LegendList;
