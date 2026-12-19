const React = require("react");
const { Keyboard } = require("react-native");
let KeyboardController = null;
try {
  KeyboardController = require("react-native-keyboard-controller").KeyboardController;
} catch {}

function useThreadSettingsSheetPresentation(input) {
  const editorRef = input.editorRef;
  const onPresent = input.onPresent;
  const [phase, setPhase] = React.useState("closed");
  const isActiveRef = React.useRef(false);
  const isEditorFocusedRef = React.useRef(false);
  const openingIdRef = React.useRef(0);
  const resetTimerRef = React.useRef(null);

  const clearResetTimer = function () {
    if (resetTimerRef.current !== null) {
      clearTimeout(resetTimerRef.current);
      resetTimerRef.current = null;
    }
  };

  const open = function () {
    if (isActiveRef.current) return;
    isActiveRef.current = true;
    clearResetTimer();
    setPhase("opening");
    const openingId = openingIdRef.current + 1;
    openingIdRef.current = openingId;

    try {
      if (KeyboardController && typeof KeyboardController.dismiss === "function") {
        void KeyboardController.dismiss({ animated: true });
      }
    } catch {}
    try { Keyboard.dismiss(); } catch {}
    try { editorRef && editorRef.current && editorRef.current.blur && editorRef.current.blur(); } catch {}

    requestAnimationFrame(function () {
      if (openingIdRef.current !== openingId) return;
      setPhase("visible");
      resetTimerRef.current = setTimeout(function () {
        resetTimerRef.current = null;
        isActiveRef.current = false;
      }, 600);
      try { onPresent(); } catch (err) {
        isActiveRef.current = false;
        setPhase("closed");
      }
    });
  };

  const onDismissed = function () {
    clearResetTimer();
    isActiveRef.current = false;
    setPhase("closed");
  };

  const onStackTransitionsFinished = function () {};

  const onEditorFocusChange = function (focused) {
    isEditorFocusedRef.current = Boolean(focused);
  };

  const dispose = function () {
    clearResetTimer();
    isActiveRef.current = false;
    openingIdRef.current += 1;
  };

  return {
    isActive: phase === "opening" || phase === "visible",
    keepsComposerExpanded: phase !== "closed",
    isVisible: phase === "visible",
    open: open,
    onEditorFocusChange: onEditorFocusChange,
    onDismissed: onDismissed,
    onStackTransitionsFinished: onStackTransitionsFinished,
    dispose: dispose,
  };
}

module.exports = { useThreadSettingsSheetPresentation: useThreadSettingsSheetPresentation };
