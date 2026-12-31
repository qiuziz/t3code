/* oxlint-disable eslint/no-unused-vars eslint/no-unused-expressions react/refs react/memo-dependencies -- Legacy Harmony CJS FlatList shim for @legendapp/list */
"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { FlatList, Keyboard, StyleSheet } = require("react-native");

const FOLLOW_RETRY_DELAY_MS = 160;
const USER_RELEASE_SETTLE_MS = 600;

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

function endThresholdFor(height, ratio) {
  const hasExplicitRatio = typeof ratio === "number" && Number.isFinite(ratio);
  const h = height || 0;
  // Upstream LegendList keeps a 1px EDGE_POSITION_EPSILON even for an explicit 0 threshold so
  // sub-pixel clamping/rounding at the end still counts as at-end. The default keeps 0.1/24px.
  if (hasExplicitRatio) return Math.max(1, h * Math.max(0, ratio));
  return Math.max(24, h * 0.1);
}

// Minimal SharedValue<boolean> stand-in for useKeyboardScrollToEnd().freeze. The shim ignores
// `freeze` during rendering, but ThreadDetailScreen calls freeze.set(false) in error paths.
function createFreezeHandle() {
  let value = false;
  const listeners = new Set();
  const handle = {
    get value() {
      return value;
    },
    set value(next) {
      handle.set(next);
    },
    get: function () {
      return value;
    },
    set: function (next) {
      const normalized = !!next;
      if (value === normalized) return;
      value = normalized;
      listeners.forEach(function (cb) {
        try {
          cb(value);
        } catch {}
      });
    },
    addListener: function (cb) {
      if (typeof cb === "function") listeners.add(cb);
      return {
        remove: function () {
          listeners.delete(cb);
        },
      };
    },
    removeListener: function (cb) {
      listeners.delete(cb);
    },
    modify: function (modifier) {
      if (typeof modifier === "function") handle.set(modifier(value));
    },
  };
  return handle;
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
    onScrollBeginDrag,
    onScrollEndDrag,
    onMomentumScrollBegin,
    onMomentumScrollEnd,
    onLayout,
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
  const currentKey = dataKey !== undefined && dataKey !== null ? String(dataKey) : "__default__";
  const hasData = safeData.length > 0;
  const maintainEndEnabled = !!(initialScrollAtEnd || maintainScrollAtEnd);

  const startReachedFiredRef = React.useRef(false);
  const prevFirstKeyRef = React.useRef(null);
  const prevDataLenRef = React.useRef(safeData.length);
  const prevContentHeightRef = React.useRef(0);
  // Height reported by ScrollView's content layout (contentContainer padding included). RNOH's
  // native scrollToEnd stops at the last child and leaves contentContainer paddingBottom unseen.
  const layoutContentLengthRef = React.useRef(0);
  const initialScrolledKeyRef = React.useRef(null);
  // End-follow state machine. RNOH does not guarantee onMomentumScrollEnd, so following is only
  // released by a non-programmatic scroll that leaves the end, never by a transient geometry sample.
  const followingEndRef = React.useRef(maintainEndEnabled);
  // True while a programmatic scroll-to-end (v button, follow pinning) is chasing the true end.
  // It is only cleared by a user drag, reaching the end, or an explicit non-end scroll API call.
  const programmaticEndRef = React.useRef(false);
  const userInteractingRef = React.useRef(false);
  const userReleaseTimerRef = React.useRef(null);
  const followRetryTimerRef = React.useRef(null);
  // programmaticEndRef clears as soon as a landing frame reaches the currently rendered end, but a
  // virtualized feed can still render more rows afterwards. This keeps pinning growing content to
  // the end until the height settles for FOLLOW_RETRY_DELAY_MS.
  const chasingEndRef = React.useRef(false);
  const chaseSettleTimerRef = React.useRef(null);
  const loadedKeyRef = React.useRef(null);
  const readyKeyRef = React.useRef(null);
  const onLoadRef = React.useRef(onLoad);
  const onReadyRef = React.useRef(onReady);
  onLoadRef.current = onLoad;
  onReadyRef.current = onReady;

  const canFollowNow =
    !!maintainScrollAtEnd || (!!initialScrollAtEnd && initialScrolledKeyRef.current !== currentKey);
  const canFollowNowRef = React.useRef(canFollowNow);
  canFollowNowRef.current = canFollowNow;

  const clearChasingEnd = React.useCallback(function () {
    chasingEndRef.current = false;
    if (chaseSettleTimerRef.current !== null) {
      clearTimeout(chaseSettleTimerRef.current);
      chaseSettleTimerRef.current = null;
    }
  }, []);

  const markChasingEnd = React.useCallback(function () {
    chasingEndRef.current = true;
    if (chaseSettleTimerRef.current !== null) {
      clearTimeout(chaseSettleTimerRef.current);
    }
    chaseSettleTimerRef.current = setTimeout(function () {
      chaseSettleTimerRef.current = null;
      chasingEndRef.current = false;
    }, FOLLOW_RETRY_DELAY_MS);
  }, []);

  const clearFollowTimers = React.useCallback(function () {
    if (followRetryTimerRef.current !== null) {
      clearTimeout(followRetryTimerRef.current);
      followRetryTimerRef.current = null;
    }
    if (userReleaseTimerRef.current !== null) {
      clearTimeout(userReleaseTimerRef.current);
      userReleaseTimerRef.current = null;
    }
    clearChasingEnd();
    userInteractingRef.current = false;
  }, [clearChasingEnd]);

  const resolveExplicitEndOffset = React.useCallback(function () {
    const m = scrollMetricsRef.current;
    const contentLength = Math.max(m.contentLength || 0, layoutContentLengthRef.current || 0);
    const scrollLength = m.scrollLength || 0;
    if (contentLength > 0 && scrollLength > 0) {
      return Math.max(0, contentLength - scrollLength);
    }
    return null;
  }, []);

  const scrollToEndWithOffset = React.useCallback(
    function (animated) {
      const list = innerRef.current;
      if (!list) return;
      // Prefer an explicit offset computed from the padded content layout. On RNOH,
      // ScrollView.scrollToEnd aligns the last child's bottom with the viewport and stops short
      // by exactly the contentContainer paddingBottom (the composer + floating inset), which
      // leaves the final line under the composer and keeps isAtEnd=false so the v button never hides.
      const explicitOffset = resolveExplicitEndOffset();
      if (explicitOffset !== null && typeof list.scrollToOffset === "function") {
        try {
          list.scrollToOffset({ offset: explicitOffset, animated: !!animated });
          return;
        } catch {}
      }
      try {
        if (typeof list.scrollToEnd === "function") {
          list.scrollToEnd({ animated: !!animated });
        }
      } catch {}
    },
    [resolveExplicitEndOffset],
  );

  const scrollToEndProgrammatic = React.useCallback(function (animated) {
    programmaticEndRef.current = true;
    markChasingEnd();
    scrollToEndWithOffset(animated);
  }, [scrollToEndWithOffset, markChasingEnd]);

  const scheduleFollowScroll = React.useCallback(
    function () {
      if (!followingEndRef.current || !canFollowNowRef.current || userInteractingRef.current) return;
      scrollToEndProgrammatic(false);
      if (followRetryTimerRef.current === null) {
        // Rows measure in over several frames (markdown/code/images); one trailing retry pins the
        // true padded end without keeping a permanent timer alive.
        followRetryTimerRef.current = setTimeout(function () {
          followRetryTimerRef.current = null;
          if (!followingEndRef.current || !canFollowNowRef.current || userInteractingRef.current) return;
          scrollToEndProgrammatic(false);
        }, FOLLOW_RETRY_DELAY_MS);
      }
    },
    [scrollToEndProgrammatic],
  );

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
  const nudgeFollowFromPoll = React.useCallback(
    function () {
      if (!followingEndRef.current || !canFollowNowRef.current) return;
      if (userInteractingRef.current) return;
      if (programmaticEndRef.current) return;
      const m = scrollMetricsRef.current;
      if (m.contentLength > m.scrollLength && m.distanceFromEnd > 8) {
        scrollToEndProgrammatic(false);
      }
    },
    [scrollToEndProgrammatic],
  );
  React.useEffect(
    function () {
      syncEndAdjustment();
      if (!contentInsetEndAdjustment) return undefined;
      const t1 = setTimeout(syncEndAdjustment, 120);
      const t2 = setTimeout(syncEndAdjustment, 400);
      // Reanimated SharedValue updates on the UI thread never re-render this shim; sample it so
      // the FlatList bottom padding follows contentInsetEndAdjustment (composer/floating insets).
      const pollId = readsLiveEndAdjustment
        ? setInterval(function () {
            syncEndAdjustment();
            nudgeFollowFromPoll();
          }, 120)
        : null;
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
    [syncEndAdjustment, readsLiveEndAdjustment, nudgeFollowFromPoll, safeData.length, dataKey],
  );

  // A changed bottom inset (composer height / floating control) changes the padded content height.
  // If the list is still following the end, pin it to the new padded end after the style commits.
  React.useEffect(
    function () {
      if (!maintainEndEnabled) return;
      if (!followingEndRef.current || !canFollowNowRef.current) return;
      // Only react to inset changes after the list has a measured content height; the initial
      // content-size callback and the polling nudge handle the first landing.
      if (!(scrollMetricsRef.current.contentLength > 0)) return;
      scheduleFollowScroll();
    },
    [reportedBottomInset, maintainEndEnabled, scheduleFollowScroll],
  );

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

  // Reset per-thread state when the list switches to another feed key.
  React.useEffect(
    function () {
      followingEndRef.current = maintainEndEnabled;
      initialScrolledKeyRef.current = null;
      prevContentHeightRef.current = 0;
      layoutContentLengthRef.current = 0;
      userInteractingRef.current = false;
      programmaticEndRef.current = false;
      prependedRef.current = false;
      clearFollowTimers();
      scrollMetricsRef.current = {
        ...scrollMetricsRef.current,
        scroll: 0,
        contentLength: 0,
        totalSize: 0,
        distanceFromEnd: 0,
        isAtEnd: true,
        isAtStart: true,
        isFollowingEnd: maintainEndEnabled,
      };
    },
    [currentKey],
  );

  React.useEffect(
    function () {
      const token = currentKey + ":" + (hasData ? "1" : "0");
      if (loadedKeyRef.current !== token && typeof onLoadRef.current === "function") {
        loadedKeyRef.current = token;
        try {
          onLoadRef.current({ elapsedTimeInMs: 0 });
        } catch {}
      }
      const emptyReadyKey = currentKey + "#empty";
      if (!hasData && readyKeyRef.current !== emptyReadyKey && typeof onReadyRef.current === "function") {
        // Reserve a separate slot so the empty-state onReady does not suppress the data-backed
        // onReady (fallback timer / onContentSizeChange both compare against currentKey).
        readyKeyRef.current = emptyReadyKey;
        try {
          onReadyRef.current();
        } catch {}
      }
    },
    [currentKey, hasData],
  );

  // Fallback onReady for data-backed lists whose first content-size event never arrives.
  React.useEffect(
    function () {
      if (!hasData) return undefined;
      const fallback = setTimeout(function () {
        if (readyKeyRef.current === currentKey) return;
        readyKeyRef.current = currentKey;
        try {
          onReadyRef.current && onReadyRef.current();
        } catch {}
      }, 250);
      return function () {
        clearTimeout(fallback);
      };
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

  React.useImperativeHandle(
    ref,
    function () {
      return {
        scrollToIndex: function (params) {
          followingEndRef.current = false;
          clearFollowTimers();
          programmaticEndRef.current = false;
          try {
            return innerRef.current && innerRef.current.scrollToIndex(params);
          } catch {}
        },
        scrollToOffset: function (params) {
          followingEndRef.current = false;
          clearFollowTimers();
          programmaticEndRef.current = false;
          try {
            return innerRef.current && innerRef.current.scrollToOffset(params);
          } catch {}
        },
        scrollToEnd: function (params) {
          const animated = !(params && params.animated === false);
          if (maintainEndEnabled) {
            // A stale post-drag release timer must not re-mark the upcoming programmatic scroll
            // frames as user interaction and wipe followingEndRef mid-flight.
            if (userReleaseTimerRef.current !== null) {
              clearTimeout(userReleaseTimerRef.current);
              userReleaseTimerRef.current = null;
            }
            userInteractingRef.current = false;
            followingEndRef.current = true;
            programmaticEndRef.current = true;
            markChasingEnd();
            scrollToEndWithOffset(animated);
            if (followRetryTimerRef.current !== null) {
              // A retry queued by streaming follow must not fire after an explicit scrollToEnd and
              // truncate an animated scroll with an animated:false jump.
              clearTimeout(followRetryTimerRef.current);
              followRetryTimerRef.current = null;
            }
            if (!animated) {
              followRetryTimerRef.current = setTimeout(function () {
                followRetryTimerRef.current = null;
                if (programmaticEndRef.current && followingEndRef.current) {
                  scrollToEndWithOffset(false);
                }
              }, FOLLOW_RETRY_DELAY_MS);
            }
            return;
          }
          scrollToEndWithOffset(animated);
        },
        scrollToItem: function (params) {
          followingEndRef.current = false;
          clearFollowTimers();
          programmaticEndRef.current = false;
          try {
            return innerRef.current && innerRef.current.scrollToItem(params);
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
          followingEndRef.current = false;
          clearFollowTimers();
          programmaticEndRef.current = false;
          try {
            return innerRef.current && innerRef.current.scrollToIndex(params);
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
    [maintainEndEnabled, clearFollowTimers, markChasingEnd, scrollToEndWithOffset, firstKey],
  );

  const wrappedOnScroll = React.useCallback(
    function (e) {
      try {
        const ne = e && e.nativeEvent;
        if (ne && ne.contentOffset && ne.layoutMeasurement && ne.contentSize) {
          const y = ne.contentOffset.y || 0;
          const h = ne.layoutMeasurement.height || 0;
          const reportedCh = ne.contentSize.height || 0;
          const ch = Math.max(reportedCh, layoutContentLengthRef.current || 0);
          const dist = Math.max(0, ch - (y + h));
          const endThresholdPx = endThresholdFor(h, maintainScrollAtEndThreshold);
          const startThresholdRatio =
            typeof onStartReachedThreshold === "number" ? onStartReachedThreshold : 0.2;
          const startThresholdPx = Math.max(32, h * startThresholdRatio);
          const isAtEnd = y + h >= ch - endThresholdPx;
          const isAtStart = y <= 4;
          const withinProgrammatic = programmaticEndRef.current;
          const initialNotScrolled =
            !!initialScrollAtEnd && initialScrolledKeyRef.current !== currentKey;
          if (maintainEndEnabled && !initialNotScrolled && (!withinProgrammatic || userInteractingRef.current)) {
            // A real user drag always wins: a streaming content-size change or follow retry that
            // re-arms programmaticEndRef during the drag must not swallow the user's onScroll
            // frames. Residual userInteractingRef after drag release keeps clearing once at end.
            followingEndRef.current = dist <= endThresholdPx;
            if (userInteractingRef.current && dist > endThresholdPx) {
              programmaticEndRef.current = false;
            }
          }
          if (programmaticEndRef.current && !userInteractingRef.current && dist <= endThresholdPx) {
            programmaticEndRef.current = false;
          }
          scrollMetricsRef.current = {
            ...scrollMetricsRef.current,
            scroll: y,
            scrollLength: h,
            contentLength: ch,
            distanceFromEnd: dist,
            totalSize: ch,
            isAtStart: isAtStart,
            isAtEnd: isAtEnd,
            isFollowingEnd: maintainEndEnabled ? followingEndRef.current : isAtEnd,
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
      maintainEndEnabled,
      initialScrollAtEnd,
      currentKey,
      notifyListeners,
    ],
  );

  const wrappedOnContentSizeChange = React.useCallback(
    function (w, ch) {
      const prevCh = prevContentHeightRef.current;
      prevContentHeightRef.current = ch;
      layoutContentLengthRef.current = ch;
      const metrics = scrollMetricsRef.current;
      const h = metrics.scrollLength || 0;
      const y = metrics.scroll || 0;
      const hasViewport = h > 0 && ch > 0;
      const dist = hasViewport
        ? Math.max(0, ch - (y + h))
        : metrics.distanceFromEnd;
      const endThresholdPx = endThresholdFor(h, maintainScrollAtEndThreshold);
      const isAtEnd = hasViewport ? dist <= endThresholdPx : metrics.isAtEnd;
      scrollMetricsRef.current = {
        ...metrics,
        contentLength: ch,
        totalSize: ch,
        distanceFromEnd: dist,
        isAtEnd: isAtEnd,
        isFollowingEnd: maintainEndEnabled ? followingEndRef.current : isAtEnd,
      };
      notifyListeners();

      const initialPending =
        !!initialScrollAtEnd &&
        safeData.length > 0 &&
        ch > 0 &&
        initialScrolledKeyRef.current !== currentKey;
      const canAutoFollow = !!maintainScrollAtEnd || initialPending;

      if (prependedRef.current && (followingEndRef.current || !maintainVisibleContentPosition)) {
        // While pinned to the end the content-size pass below already keeps the end anchored;
        // consume the prepend marker so a later unrelated height growth is not mistaken for it.
        prependedRef.current = false;
      }
      if (
        maintainVisibleContentPosition &&
        prependedRef.current &&
        prevCh > 0 &&
        ch > prevCh &&
        !followingEndRef.current
      ) {
        prependedRef.current = false;
        const delta = ch - prevCh;
        const targetOffset = Math.max(0, (metrics.scroll || 0) + delta);
        try {
          innerRef.current &&
            innerRef.current.scrollToOffset({ offset: targetOffset, animated: false });
        } catch {}
      } else if (maintainEndEnabled && canAutoFollow && followingEndRef.current) {
        if (initialPending) initialScrolledKeyRef.current = currentKey;
        // Every content-height change while following (initial rows measuring in, streaming text,
        // bottom padding growth) re-pins the list to the true end instead of latching a stale
        // intermediate offset.
        if (ch > 0 && (initialPending || ch !== prevCh)) {
          scheduleFollowScroll();
        }
      } else if (
        (chasingEndRef.current || programmaticEndRef.current) &&
        followingEndRef.current &&
        !userInteractingRef.current &&
        ch > prevCh
      ) {
        // Virtualized long feeds only report the currently rendered window; keep pinning the
        // growing content end as more rows measure in until the true end is reached.
        markChasingEnd();
        scrollToEndWithOffset(false);
      }

      if (hasData && ch > 0 && readyKeyRef.current !== currentKey) {
        readyKeyRef.current = currentKey;
        try {
          onReadyRef.current && onReadyRef.current();
        } catch {}
      }

      if (typeof onContentSizeChange === "function") {
        onContentSizeChange(w, ch);
      }
    },
    [
      initialScrollAtEnd,
      safeData.length,
      hasData,
      currentKey,
      maintainVisibleContentPosition,
      maintainScrollAtEnd,
      maintainScrollAtEndThreshold,
      maintainEndEnabled,
      onContentSizeChange,
      notifyListeners,
      scheduleFollowScroll,
      scrollToEndWithOffset,
      markChasingEnd,
    ],
  );

  const wrappedOnLayout = React.useCallback(
    function (e) {
      try {
        const lh =
          e && e.nativeEvent && e.nativeEvent.layout ? e.nativeEvent.layout.height : 0;
        if (typeof lh === "number" && lh > 0) {
          const m = scrollMetricsRef.current;
          const ch = m.contentLength || 0;
          const y = m.scroll || 0;
          const dist = ch > 0 ? Math.max(0, ch - (y + lh)) : m.distanceFromEnd;
          const endThresholdPx = endThresholdFor(lh, maintainScrollAtEndThreshold);
          scrollMetricsRef.current = {
            ...m,
            scrollLength: lh,
            distanceFromEnd: dist,
            isAtEnd: ch > 0 ? dist <= endThresholdPx : m.isAtEnd,
            isFollowingEnd: maintainEndEnabled ? followingEndRef.current : m.isAtEnd,
          };
          notifyListeners();
        }
      } catch {}
      if (typeof onLayout === "function") onLayout(e);
    },
    [onLayout, maintainScrollAtEndThreshold, maintainEndEnabled, notifyListeners],
  );

  const wrappedOnScrollBeginDrag = React.useCallback(
    function (e) {
      if (maintainEndEnabled) {
        programmaticEndRef.current = false;
        userInteractingRef.current = true;
        clearChasingEnd();
        if (followRetryTimerRef.current !== null) {
          clearTimeout(followRetryTimerRef.current);
          followRetryTimerRef.current = null;
        }
        if (userReleaseTimerRef.current !== null) {
          clearTimeout(userReleaseTimerRef.current);
          userReleaseTimerRef.current = null;
        }
      }
      if (typeof onScrollBeginDrag === "function") onScrollBeginDrag(e);
    },
    [onScrollBeginDrag, maintainEndEnabled, clearChasingEnd],
  );
  const wrappedOnScrollEndDrag = React.useCallback(
    function (e) {
      if (maintainEndEnabled) {
        if (userReleaseTimerRef.current !== null) clearTimeout(userReleaseTimerRef.current);
        userReleaseTimerRef.current = setTimeout(function () {
          userReleaseTimerRef.current = null;
          userInteractingRef.current = false;
        }, USER_RELEASE_SETTLE_MS);
      }
      if (typeof onScrollEndDrag === "function") onScrollEndDrag(e);
    },
    [onScrollEndDrag, maintainEndEnabled],
  );
  const wrappedOnMomentumScrollBegin = React.useCallback(
    function (e) {
      if (typeof onMomentumScrollBegin === "function") onMomentumScrollBegin(e);
    },
    [onMomentumScrollBegin],
  );
  const wrappedOnMomentumScrollEnd = React.useCallback(
    function (e) {
      userInteractingRef.current = false;
      if (userReleaseTimerRef.current !== null) {
        clearTimeout(userReleaseTimerRef.current);
        userReleaseTimerRef.current = null;
      }
      if (typeof onMomentumScrollEnd === "function") onMomentumScrollEnd(e);
    },
    [onMomentumScrollEnd],
  );

  React.useEffect(
    function () {
      return function () {
        clearFollowTimers();
      };
    },
    [clearFollowTimers],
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
    onScrollBeginDrag: wrappedOnScrollBeginDrag,
    onScrollEndDrag: wrappedOnScrollEndDrag,
    onMomentumScrollBegin: wrappedOnMomentumScrollBegin,
    onMomentumScrollEnd: wrappedOnMomentumScrollEnd,
    onLayout: wrappedOnLayout,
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
function useKeyboardScrollToEnd(options) {
  const listRef = options && options.listRef;
  const freezeRef = React.useRef(null);
  if (freezeRef.current === null) freezeRef.current = createFreezeHandle();
  const freeze = options && options.freeze != null ? options.freeze : freezeRef.current;
  const scrollMessageToEnd = React.useCallback(
    async function (params) {
      const list = listRef && listRef.current;
      if (!list || typeof list.scrollToEnd !== "function") return;
      const animated = !!(params && params.animated);
      const closeKeyboard = !!(params && params.closeKeyboard);
      try {
        if (typeof freeze.set === "function") freeze.set(true);
      } catch {}
      try {
        if (closeKeyboard && Keyboard && typeof Keyboard.dismiss === "function") {
          Keyboard.dismiss();
        }
        const result = list.scrollToEnd({ animated: animated });
        if (result && typeof result.then === "function") await result;
      } finally {
        try {
          if (typeof freeze.set === "function") freeze.set(false);
        } catch {}
      }
    },
    [listRef, freeze],
  );
  return { freeze, scrollMessageToEnd };
}

exports.LegendList = LegendList;
exports.AnimatedLegendList = LegendList;
exports.KeyboardAwareLegendList = LegendList;
exports.useViewabilityAmount = useViewabilityAmount;
exports.useKeyboardScrollToEnd = useKeyboardScrollToEnd;
exports.default = LegendList;
