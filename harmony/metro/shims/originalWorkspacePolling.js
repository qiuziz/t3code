// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  exports.installOriginalWorkspacePolling = installOriginalWorkspacePolling;
  /** Polls an already-owned *local* ABI only to notice first publication/revocation. */
  function installOriginalWorkspacePolling(data, state) {
    var stopped = false;
    var active = false;
    var clock = null;
    var schedule = delayMs => {
      if (stopped || !active) return;
      if (clock !== null) clearTimeout(clock);
      clock = setTimeout(tick, delayMs);
    };
    var tick = () => {
      clock = null;
      if (stopped || !active) return;
      void data.poll().then(
        ready => schedule(ready ? 2000 : 400),
        () => change(null)
      );
    };
    var change = next => {
      if (stopped) return;
      if (next === "active") {
        if (active) return;
        active = true;
        data.resume();
        tick();
      } else {
        active = false;
        if (clock !== null) clearTimeout(clock);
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
      if (clock !== null) clearTimeout(clock);
      clock = null;
      listener?.remove();
      data.close();
    };
  }
