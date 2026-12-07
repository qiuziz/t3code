/**
 * The app's single dictation session: one engine, one owner, one recording.
 *
 * This mirrors the iOS VoiceInputSession/VoiceInputController split without
 * the environment and cloud routes: start captures the draft, stop transcribes
 * with Core Speech Kit, and the transcript replaces the captured selection.
 */

import { Context } from '@kit.AbilityKit';

import {
  IDLE_VOICE_INPUT_STATE,
  resolveVoiceTranscriptCommit,
  VOICE_RECORDING_LIMIT_SECONDS,
  VOICE_WAVEFORM_SAMPLE_COUNT,
  VoiceDraftSnapshot,
  VoiceInputErrorAction,
  VoiceInputState,
  VoiceInputTarget,
  VoiceTranscriptCommit,
} from './VoiceInputTypes';
import {
  toVoiceInputFailure,
  VoiceInputFailure,
  VoiceRecognitionEngine,
  VoiceRecognitionListener,
} from './VoiceRecognitionEngine';

export interface VoiceInputSnapshot {
  state: VoiceInputState;
  ownerKey: string;
  elapsedSeconds: number;
  levels: number[];
}

export type VoiceInputSessionListener = () => void;

function silentLevels(): number[] {
  const levels: number[] = [];
  for (let index: number = 0; index < VOICE_WAVEFORM_SAMPLE_COUNT; index += 1) {
    levels.push(0);
  }
  return levels;
}

export class VoiceInputSession {
  private static instance: VoiceInputSession | null = null;

  static shared(): VoiceInputSession {
    if (VoiceInputSession.instance === null) {
      VoiceInputSession.instance = new VoiceInputSession();
    }
    return VoiceInputSession.instance;
  }

  private state: VoiceInputState = IDLE_VOICE_INPUT_STATE;
  private ownerKey: string = '';
  private elapsedSeconds: number = 0;
  private levels: number[] = silentLevels();
  private target: VoiceInputTarget | null = null;
  private capturedDraft: VoiceDraftSnapshot | null = null;
  private engine: VoiceRecognitionEngine | null = null;
  private operationToken: number = 0;
  private limitTimer: number = -1;
  private listeners: VoiceInputSessionListener[] = [];

  subscribe(listener: VoiceInputSessionListener): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  snapshot(): VoiceInputSnapshot {
    return {
      state: this.state,
      ownerKey: this.ownerKey,
      elapsedSeconds: this.elapsedSeconds,
      levels: this.levels,
    };
  }

  isBusy(): boolean {
    return (
      this.state.phase === 'preparing' ||
      this.state.phase === 'recording' ||
      this.state.phase === 'transcribing'
    );
  }

  async start(target: VoiceInputTarget, context: Context): Promise<void> {
    if (this.state.phase !== 'idle' && this.state.phase !== 'error') {
      return;
    }
    const captured: VoiceDraftSnapshot | null = target.readDraft();
    if (captured === null) {
      this.fail('draft-unavailable', 'This draft is no longer available.', 'retry');
      return;
    }

    const token: number = ++this.operationToken;
    this.target = target;
    this.capturedDraft = captured;
    this.ownerKey = target.ownerKey;
    this.elapsedSeconds = 0;
    this.levels = silentLevels();
    this.publishState({
      phase: 'preparing',
      error: '',
      errorAction: 'none',
      errorCode: '',
    });

    const engine: VoiceRecognitionEngine = new VoiceRecognitionEngine();
    this.engine = engine;
    const listener: VoiceRecognitionListener = {
      onLevel: (level: number, elapsedSeconds: number): void => {
        if (this.isCurrent(token)) {
          this.handleLevel(level, elapsedSeconds);
        }
      },
      onInterrupted: (failure: VoiceInputFailure): void => {
        if (!this.isCurrent(token)) {
          return;
        }
        if (this.engine === engine) {
          this.engine = null;
        }
        this.failWith(failure);
      },
      onCompleted: (transcript: string): void => {
        if (!this.isCurrent(token)) {
          return;
        }
        if (this.engine === engine) {
          this.engine = null;
        }
        this.publishState({
          phase: 'transcribing',
          error: '',
          errorAction: 'none',
          errorCode: '',
        });
        this.commitTranscript(transcript);
      },
    };

    try {
      await engine.start(context, listener);
      if (!this.isCurrent(token)) {
        return;
      }
      this.publishState({
        phase: 'recording',
        error: '',
        errorAction: 'none',
        errorCode: '',
      });
    } catch (caught) {
      if (!this.isCurrent(token)) {
        return;
      }
      if (this.engine === engine) {
        this.engine = null;
      }
      this.failWith(
        toVoiceInputFailure(caught as Object, 'start-failed', 'Could not start voice recording.'),
      );
      void engine.cancel();
    }
  }

  async stop(): Promise<void> {
    if (this.state.phase !== 'recording') {
      return;
    }
    const token: number = ++this.operationToken;
    this.publishState({
      phase: 'transcribing',
      error: '',
      errorAction: 'none',
      errorCode: '',
    });
    const engine: VoiceRecognitionEngine | null = this.engine;
    if (engine === null) {
      this.fail('finish-failed', 'Could not finish voice recording.', 'retry');
      return;
    }

    try {
      const transcript: string = await engine.stop();
      if (!this.isCurrent(token)) {
        return;
      }
      if (this.engine === engine) {
        this.engine = null;
      }
      this.commitTranscript(transcript);
    } catch (caught) {
      if (!this.isCurrent(token)) {
        return;
      }
      if (this.engine === engine) {
        this.engine = null;
      }
      this.failWith(
        toVoiceInputFailure(caught as Object, 'finish-failed', 'Could not finish voice recording.'),
      );
      void engine.cancel();
    }
  }

  cancel(): void {
    if (this.state.phase === 'idle') {
      return;
    }
    this.operationToken += 1;
    const engine: VoiceRecognitionEngine | null = this.engine;
    this.engine = null;
    this.target = null;
    this.capturedDraft = null;
    this.ownerKey = '';
    this.elapsedSeconds = 0;
    this.levels = silentLevels();
    this.publishState(IDLE_VOICE_INPUT_STATE);
    if (engine !== null) {
      void engine.cancel();
    }
  }

  appMovedToBackground(): void {
    const phase: string = this.state.phase;
    if (phase !== 'preparing' && phase !== 'recording') {
      return;
    }
    this.operationToken += 1;
    const engine: VoiceRecognitionEngine | null = this.engine;
    this.engine = null;
    const message: string =
      phase === 'preparing'
        ? 'Voice input stopped when the app moved to the background.'
        : 'Voice recording was interrupted.';
    this.fail('interrupted', message, 'retry');
    if (engine !== null) {
      void engine.cancel();
    }
  }

  dispose(): void {
    this.cancel();
    this.listeners = [];
  }

  private handleLevel(level: number, elapsedSeconds: number): void {
    if (this.state.phase !== 'recording') {
      return;
    }
    const next: number[] = [];
    for (let index: number = 1; index < this.levels.length; index += 1) {
      next.push(this.levels[index]);
    }
    next.push(Math.max(0, Math.min(1, level)));
    this.levels = next;
    this.elapsedSeconds = elapsedSeconds;
    this.publish();
  }

  private commitTranscript(transcript: string): void {
    const target: VoiceInputTarget | null = this.target;
    const captured: VoiceDraftSnapshot | null = this.capturedDraft;
    if (target === null || captured === null) {
      this.fail('draft-unavailable', 'This draft is no longer available.', 'retry');
      return;
    }

    const commit: VoiceTranscriptCommit = resolveVoiceTranscriptCommit(
      captured,
      target.readDraft(),
      transcript,
    );
    if (commit.kind === 'stale') {
      this.fail(
        'draft-changed',
        'The draft changed while voice input was running. The transcript was not added.',
        'retry',
      );
      return;
    }
    if (commit.kind === 'empty') {
      this.fail('no-speech', 'No speech was detected.', 'retry');
      return;
    }

    this.target = null;
    this.capturedDraft = null;
    this.ownerKey = '';
    this.elapsedSeconds = 0;
    this.levels = silentLevels();
    try {
      target.commitDraft(commit.text, commit.cursor);
    } finally {
      this.publishState(IDLE_VOICE_INPUT_STATE);
    }
  }

  private failWith(failure: VoiceInputFailure): void {
    let action: VoiceInputErrorAction = 'retry';
    if (failure.code === 'unavailable') {
      action = 'none';
    } else if (failure.code === 'microphone-blocked') {
      action = 'settings';
    }
    this.fail(failure.code, failure.message, action);
  }

  private fail(code: string, message: string, action: VoiceInputErrorAction): void {
    this.target = null;
    this.capturedDraft = null;
    this.elapsedSeconds = 0;
    this.levels = silentLevels();
    this.publishState({
      phase: 'error',
      error: message,
      errorAction: action,
      errorCode: code,
    });
  }

  private publishState(state: VoiceInputState): void {
    this.state = state;
    if (state.phase === 'recording') {
      this.startLimitTimer();
    } else {
      this.clearLimitTimer();
    }
    this.publish();
  }

  /**
   * Core Speech Kit rejects a stream at 60 s. Counting written bytes can lag
   * wall time when the PCM pump stalls, so the stop is also scheduled by clock;
   * the 2 s margin covers draining the queued tail before the engine's cap.
   */
  private startLimitTimer(): void {
    if (this.limitTimer !== -1) {
      return;
    }
    this.limitTimer = setTimeout(() => {
      this.limitTimer = -1;
      void this.stop();
    }, (VOICE_RECORDING_LIMIT_SECONDS - 2) * 1000);
  }

  private clearLimitTimer(): void {
    if (this.limitTimer !== -1) {
      clearTimeout(this.limitTimer);
      this.limitTimer = -1;
    }
  }

  private publish(): void {
    const listeners: VoiceInputSessionListener[] = this.listeners.slice();
    for (let index: number = 0; index < listeners.length; index += 1) {
      listeners[index]();
    }
  }

  private isCurrent(token: number): boolean {
    return token === this.operationToken;
  }
}

export const voiceInputSession: VoiceInputSession = VoiceInputSession.shared();

/** True only when Core Speech Kit is present (phone/tablet API 12+, 2in1 API 13+). */
export function isVoiceInputSupported(): boolean {
  return VoiceRecognitionEngine.isSupported();
}
