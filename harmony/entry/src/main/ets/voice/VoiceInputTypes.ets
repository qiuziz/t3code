/**
 * State, copy and draft insertion for on-device dictation.
 *
 * The flow mirrors apps/mobile/src/features/voice-input: capture the draft and
 * its selection when recording starts, then replace that captured selection
 * once the transcript arrives. Core Speech Kit is offline Chinese only, so the
 * language is fixed to zh-CN and there is no cloud/environment route.
 */

/**
 * Core Speech Kit rejects a single stream after 60s: error 1002200003 says the
 * audio exceeded the supported length and recommends staying within 60,000 ms.
 * The iOS app records for up to 5 minutes; this platform caps a session sooner.
 */
export const VOICE_RECORDING_LIMIT_SECONDS: number = 60;
export const VOICE_WAVEFORM_SAMPLE_COUNT: number = 8;

export type VoiceInputPhase = 'idle' | 'preparing' | 'recording' | 'transcribing' | 'error';
export type VoiceInputErrorAction = 'retry' | 'settings' | 'none';
export type VoiceInputErrorCode =
  | 'microphone-blocked'
  | 'draft-unavailable'
  | 'unavailable'
  | 'start-failed'
  | 'interrupted'
  | 'finish-failed'
  | 'transcription-failed'
  | 'draft-changed'
  | 'no-speech'
  | 'language-unsupported'
  | 'already-recording';

export interface VoiceInputState {
  phase: VoiceInputPhase;
  error: string;
  errorAction: VoiceInputErrorAction;
  errorCode: string;
}

export const IDLE_VOICE_INPUT_STATE: VoiceInputState = {
  phase: 'idle',
  error: '',
  errorAction: 'none',
  errorCode: '',
};

export interface VoiceTextSelection {
  start: number;
  end: number;
}

export interface VoiceDraftSnapshot {
  ownerKey: string;
  text: string;
  selectionStart: number;
  selectionEnd: number;
}

export interface VoiceInputTarget {
  ownerKey: string;
  readDraft: () => VoiceDraftSnapshot | null;
  commitDraft: (text: string, cursor: number) => void;
}

export type VoiceLeadingAction = 'cancel' | 'none';
export type VoiceTrailingAction = 'mic' | 'confirm';
export type VoiceStatusKind = 'active' | 'error' | 'none';

export interface VoiceComposerPresentation {
  leadingAction: VoiceLeadingAction;
  trailingAction: VoiceTrailingAction;
  showsSend: boolean;
  statusKind: VoiceStatusKind;
  statusLabel: string;
  confirmationEnabled: boolean;
}

/** Same phase-to-controls mapping as voiceInputPresentation.ts on iOS. */
export function resolveVoiceComposerPresentation(
  state: VoiceInputState,
  elapsedSeconds: number,
): VoiceComposerPresentation {
  switch (state.phase) {
    case 'preparing':
      return {
        leadingAction: 'cancel',
        trailingAction: 'confirm',
        showsSend: false,
        statusKind: 'active',
        statusLabel: 'Preparing',
        confirmationEnabled: false,
      };
    case 'recording': {
      const seconds: number = Math.max(0, Math.floor(elapsedSeconds));
      const minutes: number = Math.floor(seconds / 60);
      const remainder: number = seconds % 60;
      return {
        leadingAction: 'cancel',
        trailingAction: 'confirm',
        showsSend: false,
        statusKind: 'active',
        statusLabel: `Recording ${minutes}:${remainder < 10 ? '0' : ''}${remainder}`,
        confirmationEnabled: true,
      };
    }
    case 'transcribing':
      return {
        leadingAction: 'cancel',
        trailingAction: 'confirm',
        showsSend: false,
        statusKind: 'active',
        statusLabel: 'Transcribing',
        confirmationEnabled: false,
      };
    case 'error':
      return {
        leadingAction: 'none',
        trailingAction: 'mic',
        showsSend: true,
        statusKind: 'error',
        statusLabel: state.error,
        confirmationEnabled: false,
      };
    case 'idle':
    default:
      return {
        leadingAction: 'none',
        trailingAction: 'mic',
        showsSend: true,
        statusKind: 'none',
        statusLabel: '',
        confirmationEnabled: false,
      };
  }
}

export type VoiceTranscriptCommitKind = 'commit' | 'stale' | 'empty';

export interface VoiceTranscriptCommit {
  kind: VoiceTranscriptCommitKind;
  text: string;
  cursor: number;
}

function clamp(value: number, minimum: number, maximum: number): number {
  return Math.max(minimum, Math.min(maximum, value));
}

/**
 * iOS refuses to insert when the draft text changed while dictating; only a
 * selection change is ignored because the captured selection is authoritative.
 */
export function resolveVoiceTranscriptCommit(
  captured: VoiceDraftSnapshot,
  current: VoiceDraftSnapshot | null,
  transcript: string,
): VoiceTranscriptCommit {
  if (current === null || current.ownerKey !== captured.ownerKey || current.text !== captured.text) {
    return { kind: 'stale', text: captured.text, cursor: captured.selectionStart };
  }

  const replacement: string = transcript.trim();
  if (replacement.length === 0) {
    return { kind: 'empty', text: current.text, cursor: captured.selectionStart };
  }

  const start: number = clamp(captured.selectionStart, 0, current.text.length);
  const end: number = clamp(captured.selectionEnd, start, current.text.length);
  const text: string =
    current.text.substring(0, start) + replacement + current.text.substring(end);
  return { kind: 'commit', text: text, cursor: start + replacement.length };
}

const NOISE_FLOOR_DECIBELS: number = -60;
const NOISE_FLOOR_AMPLITUDE: number = 0.001;

/** Same curve as voiceInputMetering.ts, fed with PCM RMS decibels. */
export function normalizeVoiceInputDecibels(decibels: number): number {
  if (decibels <= NOISE_FLOOR_DECIBELS) {
    return 0;
  }
  if (decibels >= 0) {
    return 1;
  }
  const amplitude: number = Math.pow(10, decibels / 20);
  return Math.sqrt((amplitude - NOISE_FLOOR_AMPLITUDE) / (1 - NOISE_FLOOR_AMPLITUDE));
}
