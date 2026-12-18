// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  exports.installOriginalWorkspacePolling = installOriginalWorkspacePolling;
  /** Polls an already-owned *local* ABI only to notice first publication/revocation. */
  function installOriginalWorkspacePolling(data, state) {
    var stopped = false;
    var clock = null;
    var tick = () => {
      void data.poll().catch(() => change(null));
    };
    var change = next => {
      if (stopped) return;
      if (next === "active") {
        if (clock !== null) return;
        data.resume();
        tick();
        clock = setInterval(tick, 400);
      } else {
        if (clock !== null) clearInterval(clock);
        clock = null;
        data.pause();
      }
    };
    var listener = null;
    // A missing native AppState is a closed data lane, not a new App boot error.
    // Never assume that an unreported app state authorizes a paired read.
    try {
      listener = state.addEventListener("change", change);
      change(state.currentState);
    } catch {
      change(null);
    }
    return () => {
      if (stopped) return;
      stopped = true;
      if (clock !== null) clearInterval(clock);
      clock = null;
      listener?.remove();
      data.close();
    };
  }
