# T3 Code Harmony 0.2.20 (versionCode 1000122) Parity Changes

## 1. Switch 51x31 Override Fix (`apply-harmony-metro.cjs` & `Switch.harmony.js`)

- **Official iOS / RN sources**: `react-native/Libraries/Components/Switch/Switch.js`, `RCTSwitchShadowNode` (iOS `UISwitch` intrinsicContentSize 51x31pt), `apps/mobile/src/components/ui/ThemedSwitch.tsx`
- **Root cause found in 0.2.19**: `stripExt()` in `harmony/metro/apply-harmony-metro.cjs` used `/\.(harmony|ios|android|native|web)?\.(js|jsx|ts|tsx|mjs|cjs)$/` (requiring two dots), so plain `Libraries/Components/Switch/Switch.js` never matched `RNOH_FILE_OVERRIDES`, leaving RNOH `SwitchComponentInstance` at 0x0.
- **Changes**:
  - Explicitly intercepted `Libraries/Components/Switch/Switch.js` in `harmony/metro/apply-harmony-metro.cjs` to resolve to `harmony/metro/rnoh-088/Switch.harmony.js`.
  - Set `{ width: 51, height: 31, minWidth: 51, minHeight: 31 }` and verifiable marker `T3HarmonySwitch51x31` in `Switch.harmony.js`.

## 2. NATIVE-45 Read-Only Speech Locale Diagnostic Log

- **Official iOS / RN sources**: `apps/mobile/modules/t3-voice-transcription/ios/T3VoiceTranscriptionModule.swift`
- **Changes**:
  - Added read-only `hilog.info` (`T3Voice`) in `OriginalT3VoiceTranscriptionModule.isAppleSpeechAvailable()` logging the resolved BCP-47 speech locale without triggering audio recording.
