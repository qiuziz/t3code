"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { FlatList } = require("react-native");

const LegendList = React.forwardRef(function HarmonyLegendList(props, ref) {
  const innerRef = React.useRef(null);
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
    listen: function () { return function () {}; },
  });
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
  const {
    data,
    dataKey,
    renderItem,
    keyExtractor,
    getItemType,
    onScroll,
    onStartReached,
    onEndReached,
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
  const loadedKeyRef = React.useRef(null);
  const readyKeyRef = React.useRef(null);
  const onLoadRef = React.useRef(onLoad);
  const onReadyRef = React.useRef(onReady);
  onLoadRef.current = onLoad;
  onReadyRef.current = onReady;
  const currentKey = dataKey !== undefined && dataKey !== null ? String(dataKey) : "__default__";
  const hasData = Array.isArray(data) && data.length > 0;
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
        scrollMetricsRef.current = {
          ...scrollMetricsRef.current,
          scroll: y,
          scrollLength: h,
          contentLength: ch,
          distanceFromEnd: dist,
          isAtStart: y <= 4,
          isAtEnd: dist <= 24,
        };
      }
    } catch {}
    if (typeof onScroll === "function") onScroll(e);
  }, [onScroll]);
  return React.createElement(FlatList, {
    ...rest,
    ref: innerRef,
    data: Array.isArray(data) ? data : [],
    renderItem: wrappedRenderItem,
    keyExtractor: keyExtractor || function (_item, index) { return String(index); },
    onScroll: wrappedOnScroll,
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
