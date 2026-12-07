/**
 * Core Speech Kit + AudioCapturer wrapper for on-device dictation.
 *
 * The recognizer takes 16 kHz / mono / S16LE PCM in 640- or 1280-byte frames
 * (20 ms / 40 ms). AudioCapturer delivers arbitrary buffer sizes, so frames are
 * re-chunked here and written on a 40 ms pump. `online: 1` means offline in the
 * Core Speech Kit API; nothing leaves the device. The platform model is
 * Chinese (zh-CN) only.
 */

import { abilityAccessCtrl, Context, Permissions } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { speechRecognizer } from '@kit.CoreSpeechKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

import { normalizeVoiceInputDecibels, VOICE_RECORDING_LIMIT_SECONDS } from './VoiceInputTypes';

const DOMAIN: number = 0x0000;
const TAG: string = 'T3Voice';

const SAMPLE_RATE: number = 16000;
const BYTES_PER_SECOND: number = SAMPLE_RATE * 2;
const FRAME_BYTES: number = 1280;
const FRAME_INTERVAL_MS: number = 40;
const MAX_QUEUED_FRAMES: number = 50;
const START_TIMEOUT_MS: number = 5000;
const FINISH_TIMEOUT_MS: number = 10000;

/**
 * The engine rejects a stream once it reaches 60,000 ms (1002200003). Keep one
 * second of headroom so draining the backlog after the user confirms can never
 * push the stream over the engine's limit.
 */
const MAX_AUDIO_BYTES: number = BYTES_PER_SECOND * (VOICE_RECORDING_LIMIT_SECONDS - 1);
/** Below this frame RMS the microphone is not picking up speech, only the floor. */
const SILENT_DECIBELS: number = -45;
/** Finish must not spend seconds replaying stale backlog; keep the tail bounded. */
const DRAIN_BUDGET_MS: number = 800;
const DIAG_TICK_FRAMES: number = 25;

const MICROPHONE_PERMISSION: Permissions = 'ohos.permission.MICROPHONE';

type EnginePhase = 'idle' | 'preparing' | 'recording' | 'finishing' | 'closed';

/** A failure the session can render without knowing about platform errors. */
export class VoiceInputFailure extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

export interface VoiceRecognitionListener {
  /** Level is 0..1; elapsed is whole seconds and never exceeds the limit. */
  onLevel: (level: number, elapsedSeconds: number) => void;
  /** The engine ended without the user confirming (focus loss, system error). */
  onInterrupted: (failure: VoiceInputFailure) => void;
  /** The engine completed on its own; the transcript is already final. */
  onCompleted: (transcript: string) => void;
}

function failureForCode(errorCode: number): VoiceInputFailure {
  switch (errorCode) {
    case 1002200002:
      return new VoiceInputFailure('start-failed', 'Could not start voice recording.');
    case 1002200003:
      return new VoiceInputFailure('finish-failed', 'Voice recording is too long.');
    case 1002200006:
      return new VoiceInputFailure('start-failed', 'Voice input is not ready yet. Try again.');
    case 1002200011:
      return new VoiceInputFailure('transcription-failed', 'Voice recognition failed.');
    case 1002200012:
      return new VoiceInputFailure('microphone-blocked', 'Microphone access is required for voice input.');
    default:
      return new VoiceInputFailure('transcription-failed', 'Voice recognition failed.');
  }
}

export function toVoiceInputFailure(
  caught: Object,
  fallbackCode: string,
  fallbackMessage: string,
): VoiceInputFailure {
  const failure: VoiceInputFailure = caught as VoiceInputFailure;
  if (
    failure !== null &&
    failure !== undefined &&
    typeof failure.code === 'string' &&
    typeof failure.message === 'string' &&
    failure.message.length > 0
  ) {
    return failure;
  }
  return new VoiceInputFailure(fallbackCode, fallbackMessage);
}

export class VoiceRecognitionEngine {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private capturer: audio.AudioCapturer | null = null;
  private listener: VoiceRecognitionListener | null = null;
  private sessionId: string = '';
  private phase: EnginePhase = 'idle';
  private released: boolean = false;

  private frame: Uint8Array = new Uint8Array(FRAME_BYTES);
  private frameLength: number = 0;
  private queue: Uint8Array[] = [];
  private pumpTimer: number = -1;

  private bytesWritten: number = 0;
  private frameCount: number = 0;
  private lastReportedElapsed: number = 0;

  private finalSegments: string[] = [];
  private partialTranscript: string = '';

  private startedAtMs: number = 0;
  private finishStartedAtMs: number = 0;
  private finishLatencyMs: number = -1;
  private captureChunks: number = 0;
  private captureBytes: number = 0;
  private captureChunkMax: number = 0;
  private peakDecibels: number = -120;
  private silentFrames: number = 0;
  private droppedFrames: number = 0;
  private limitDrops: number = 0;
  private resultCount: number = 0;
  private finalResultCount: number = 0;
  private transcriptChars: number = 0;
  private firstResultMs: number = -1;
  private lastEventCode: number = -1;
  private engineOverrun: boolean = false;
  private lastErrorCode: number = 0;
  private diagnosticsLogged: boolean = false;

  private startTimer: number = -1;
  private finishTimer: number = -1;
  private startFailure: VoiceInputFailure | null = null;
  private startResolve: (() => void) | null = null;
  private startReject: ((failure: VoiceInputFailure) => void) | null = null;
  private finishResolve: ((transcript: string) => void) | null = null;
  private finishReject: ((failure: VoiceInputFailure) => void) | null = null;

  static isSupported(): boolean {
    return canIUse('SystemCapability.AI.SpeechRecognizer');
  }

  private ensureStartupActive(): void {
    const failure: VoiceInputFailure | null = this.startFailure;
    if (failure !== null) {
      throw failure;
    }
    if (this.phase === 'closed' || this.released) {
      throw new VoiceInputFailure('interrupted', 'Voice input was cancelled.');
    }
  }

  async start(context: Context, listener: VoiceRecognitionListener): Promise<void> {
    if (!VoiceRecognitionEngine.isSupported()) {
      throw new VoiceInputFailure('unavailable', 'Voice input is not available on this device.');
    }

    this.listener = listener;
    this.phase = 'preparing';
    this.sessionId = `t3_${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    this.finalSegments = [];
    this.partialTranscript = '';
    this.bytesWritten = 0;
    this.frameCount = 0;
    this.lastReportedElapsed = 0;
    this.startedAtMs = Date.now();
    this.finishStartedAtMs = 0;
    this.finishLatencyMs = -1;
    this.captureChunks = 0;
    this.captureBytes = 0;
    this.captureChunkMax = 0;
    this.peakDecibels = -120;
    this.silentFrames = 0;
    this.droppedFrames = 0;
    this.limitDrops = 0;
    this.resultCount = 0;
    this.finalResultCount = 0;
    this.transcriptChars = 0;
    this.firstResultMs = -1;
    this.lastEventCode = -1;
    this.engineOverrun = false;
    this.lastErrorCode = 0;
    this.diagnosticsLogged = false;
    this.startFailure = null;

    const granted: boolean = await this.requestMicrophonePermission(context);
    if (!granted) {
      this.phase = 'closed';
      throw new VoiceInputFailure(
        'microphone-blocked',
        'Microphone access is required for voice input.',
      );
    }
    this.ensureStartupActive();

    try {
      const extraParams: Record<string, Object> = {
        'locate': 'CN',
        // Long mode does not end on a VAD pause; the user confirms with finish().
        'recognizerMode': 'long',
      };
      const createParams: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams: extraParams,
      };
      this.engine = await speechRecognizer.createEngine(createParams);
      this.ensureStartupActive();
      this.attachListener();

      const startPromise = new Promise<void>((resolve, reject) => {
        this.startResolve = (): void => {
          resolve();
        };
        this.startReject = (failure: VoiceInputFailure): void => {
          reject(failure);
        };
      });
      const audioInfo: speechRecognizer.AudioInfo = {
        audioType: 'pcm',
        sampleRate: SAMPLE_RATE,
        soundChannel: 1,
        sampleBit: 16,
      };
      const listenExtraParams: Record<string, Object> = {
        'recognitionMode': 1,
        'maxAudioDuration': VOICE_RECORDING_LIMIT_SECONDS * 1000,
      };
      const listenParams: speechRecognizer.StartParams = {
        sessionId: this.sessionId,
        audioInfo: audioInfo,
        extraParams: listenExtraParams,
      };
      this.engine.startListening(listenParams);
      this.startTimer = setTimeout(() => {
        this.startTimer = -1;
        this.rejectStart(new VoiceInputFailure('start-failed', 'Could not start voice recording.'));
      }, START_TIMEOUT_MS);

      await startPromise;
      this.ensureStartupActive();
      await this.startCapturer();
      this.ensureStartupActive();
      this.phase = 'recording';
      this.tryEnqueueFixturePcm(context);
      this.pumpTimer = setInterval(() => {
        this.pump();
      }, FRAME_INTERVAL_MS);
      hilog.info(
        DOMAIN,
        TAG,
        'diag start session=%{public}s mode=long maxMs=%{public}d budgetBytes=%{public}d',
        this.sessionId,
        VOICE_RECORDING_LIMIT_SECONDS * 1000,
        MAX_AUDIO_BYTES,
      );
    } catch (caught) {
      const failure: VoiceInputFailure = this.startFailure !== null
        ? this.startFailure
        : toVoiceInputFailure(
            caught as Object,
            'start-failed',
            'Could not start voice recording.',
          );
      await this.stopCapturer();
      this.logDiagnostics('start-failed');
      if (this.released) {
        if (this.engine !== null) {
          try {
            this.engine.shutdown();
          } catch (_caught) {
            // Already shut down by the cancellation that raced this start.
          }
          this.engine = null;
        }
        throw failure;
      }
      await this.cancel();
      throw failure;
    }
  }

  async stop(): Promise<string> {
    if (this.phase !== 'recording') {
      throw new VoiceInputFailure('finish-failed', 'Could not finish voice recording.');
    }
    this.phase = 'finishing';
    this.clearPump();

    await this.stopCapturer();
    // Replay only what the engine can still accept within the session budget and
    // within a bounded wait, so finish stays ahead of the 60 s engine limit.
    const drainDeadline: number = Date.now() + DRAIN_BUDGET_MS;
    while (
      this.queue.length > 0 &&
      Date.now() < drainDeadline &&
      this.hasAudioBudget(FRAME_BYTES)
    ) {
      const queued: Uint8Array | undefined = this.queue.shift();
      if (queued !== undefined && !this.writeFrame(queued)) {
        await this.cancel();
        throw new VoiceInputFailure('finish-failed', 'Could not finish voice recording.');
      }
      await this.sleep(FRAME_INTERVAL_MS);
    }
    if (this.queue.length > 0) {
      this.limitDrops += this.queue.length;
      this.queue = [];
    }
    if (this.frameLength > 0) {
      const tail: Uint8Array = new Uint8Array(FRAME_BYTES);
      tail.set(this.frame.subarray(0, this.frameLength), 0);
      this.frameLength = 0;
      if (this.hasAudioBudget(tail.length)) {
        if (!this.writeFrame(tail)) {
          await this.cancel();
          throw new VoiceInputFailure('finish-failed', 'Could not finish voice recording.');
        }
        await this.sleep(FRAME_INTERVAL_MS);
      } else {
        this.limitDrops += 1;
      }
    }

    if (this.engine === null) {
      await this.cancel();
      throw new VoiceInputFailure('finish-failed', 'Could not finish voice recording.');
    }
    const finishPromise = new Promise<string>((resolve, reject) => {
      this.finishResolve = (transcript: string): void => {
        resolve(transcript);
      };
      this.finishReject = (failure: VoiceInputFailure): void => {
        reject(failure);
      };
    });
    this.finishStartedAtMs = Date.now();
    this.finishTimer = setTimeout(() => {
      this.finishTimer = -1;
      this.rejectFinish(new VoiceInputFailure('finish-failed', 'Could not finish voice recording.'));
    }, FINISH_TIMEOUT_MS);
    try {
      this.engine.finish(this.sessionId);
    } catch (caught) {
      this.rejectFinish(
        toVoiceInputFailure(caught as Object, 'finish-failed', 'Could not finish voice recording.'),
      );
    }

    let transcript: string = '';
    try {
      transcript = await finishPromise;
    } catch (caught) {
      this.finishLatencyMs = Date.now() - this.finishStartedAtMs;
      this.logDiagnostics('finish-failed');
      throw toVoiceInputFailure(caught as Object, 'finish-failed', 'Could not finish voice recording.');
    }
    this.transcriptChars = transcript.length;
    this.finishLatencyMs = Date.now() - this.finishStartedAtMs;
    this.phase = 'closed';
    this.logDiagnostics('finished');
    await this.release();
    return transcript;
  }

  cancel(): Promise<void> {
    return this.cancelInternal();
  }

  private async cancelInternal(): Promise<void> {
    if (this.released) {
      return;
    }
    this.phase = 'closed';
    this.clearPump();
    this.rejectStart(new VoiceInputFailure('interrupted', 'Voice input was cancelled.'));
    this.rejectFinish(new VoiceInputFailure('interrupted', 'Voice input was cancelled.'));
    if (this.engine !== null) {
      try {
        this.engine.cancel(this.sessionId);
      } catch (_caught) {
        // Cancelling a session that already completed is expected; release below.
      }
    }
    this.logDiagnostics('cancelled');
    await this.release();
  }

  private async release(): Promise<void> {
    if (this.released) {
      return;
    }
    this.released = true;
    this.clearPump();
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer);
      this.startTimer = -1;
    }
    if (this.finishTimer !== -1) {
      clearTimeout(this.finishTimer);
      this.finishTimer = -1;
    }
    this.startResolve = null;
    this.startReject = null;
    this.startFailure = null;
    this.finishResolve = null;
    this.finishReject = null;
    await this.stopCapturer();
    if (this.engine !== null) {
      try {
        this.engine.shutdown();
      } catch (_caught) {
        // The engine may already be gone after an interruption.
      }
      this.engine = null;
    }
    this.listener = null;
    this.queue = [];
    this.frame = new Uint8Array(FRAME_BYTES);
    this.frameLength = 0;
  }

  private async requestMicrophonePermission(context: Context): Promise<boolean> {
    try {
      const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const result = await manager.requestPermissionsFromUser(context, [MICROPHONE_PERMISSION]);
      return (
        result.authResults.length > 0 &&
        result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED
      );
    } catch (caught) {
      const error: BusinessError = caught as BusinessError;
      hilog.error(
        DOMAIN,
        TAG,
        'microphone permission request failed code=%{public}d message=%{public}s',
        error.code,
        error.message,
      );
      return false;
    }
  }

  private attachListener(): void {
    if (this.engine === null) {
      return;
    }
    const listener: speechRecognizer.RecognitionListener = {
      onStart: (sessionId: string, _eventMessage: string): void => {
        if (sessionId === this.sessionId) {
          this.resolveStart();
        }
      },
      onEvent: (sessionId: string, eventCode: number, _eventMessage: string): void => {
        if (sessionId === this.sessionId) {
          this.lastEventCode = eventCode;
        }
      },
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void => {
        if (sessionId !== this.sessionId) {
          return;
        }
        this.resultCount += 1;
        if (this.firstResultMs === -1) {
          this.firstResultMs = Date.now() - this.startedAtMs;
        }
        if (result.result.length === 0) {
          return;
        }
        // Long mode finalizes one clause at a time; keep every final clause.
        if (result.isFinal) {
          this.finalResultCount += 1;
          this.finalSegments.push(result.result);
          this.partialTranscript = '';
        } else {
          this.partialTranscript = result.result;
        }
      },
      onComplete: (sessionId: string, _eventMessage: string): void => {
        if (sessionId === this.sessionId) {
          this.handleComplete();
        }
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string): void => {
        if (sessionId === this.sessionId) {
          this.handleEngineError(errorCode, errorMessage);
        }
      },
    };
    this.engine.setListener(listener);
  }

  private async startCapturer(): Promise<void> {
    const options: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
      },
      capturerInfo: {
        source: audio.SourceType.SOURCE_TYPE_VOICE_RECOGNITION,
        capturerFlags: 0,
      },
    };
    const capturer: audio.AudioCapturer = await audio.createAudioCapturer(options);
    if (this.phase === 'closed' || this.released) {
      try {
        await capturer.release();
      } catch (_caught) {
        // The cancellation that raced this start already released it.
      }
      throw new VoiceInputFailure('interrupted', 'Voice input was cancelled.');
    }
    this.capturer = capturer;
    capturer.on('readData', (buffer: ArrayBuffer): void => {
      this.captureChunks += 1;
      this.captureBytes += buffer.byteLength;
      if (buffer.byteLength > this.captureChunkMax) {
        this.captureChunkMax = buffer.byteLength;
      }
      if (this.captureChunks === 1) {
        hilog.info(DOMAIN, TAG, 'diag capture first-chunk bytes=%{public}d', buffer.byteLength);
      }
      this.handleAudio(buffer);
    });
    capturer.on('audioInterrupt', (event: audio.InterruptEvent): void => {
      if (event.eventType === audio.InterruptType.INTERRUPT_TYPE_BEGIN) {
        this.handleInterruption();
      }
    });
    await capturer.start();
  }

  private async stopCapturer(): Promise<void> {
    const capturer: audio.AudioCapturer | null = this.capturer;
    this.capturer = null;
    if (capturer === null) {
      return;
    }
    try {
      capturer.off('readData');
    } catch (_caught) {
      // Already released.
    }
    try {
      capturer.off('audioInterrupt');
    } catch (_caught) {
      // Already released.
    }
    try {
      await capturer.stop();
    } catch (_caught) {
      // The capturer may not have reached the running state.
    }
    try {
      await capturer.release();
    } catch (_caught) {
      // Released by the system after an interruption.
    }
  }


  private tryEnqueueFixturePcm(context: Context): void {
    const enabled: boolean | undefined = AppStorage.get<boolean>('t3VoiceQaFixture');
    if (enabled !== true) {
      return;
    }
    try {
      const raw: Uint8Array = context.resourceManager.getRawFileContentSync('voice_fixture_zh.pcm');
      if (raw.length <= 0 || raw.length > MAX_AUDIO_BYTES) {
        return;
      }
      let offset: number = 0;
      let frames: number = 0;
      while (offset + FRAME_BYTES <= raw.length) {
        if (this.queue.length >= MAX_QUEUED_FRAMES) {
          break;
        }
        this.queue.push(raw.slice(offset, offset + FRAME_BYTES));
        offset += FRAME_BYTES;
        frames += 1;
      }
      hilog.info(DOMAIN, TAG, 'fixture pcm enqueued frames=%{public}d bytes=%{public}d', frames, raw.length);
    } catch (caught) {
      hilog.warn(DOMAIN, TAG, 'fixture pcm skipped %{public}s', JSON.stringify(caught));
    }
  }

  private handleAudio(buffer: ArrayBuffer): void {
    if (this.phase !== 'recording') {
      return;
    }
    const incoming: Uint8Array = new Uint8Array(buffer);
    let offset: number = 0;
    while (offset < incoming.length) {
      const take: number = Math.min(FRAME_BYTES - this.frameLength, incoming.length - offset);
      this.frame.set(incoming.subarray(offset, offset + take), this.frameLength);
      this.frameLength += take;
      offset += take;
      if (this.frameLength === FRAME_BYTES) {
        if (this.queue.length >= MAX_QUEUED_FRAMES) {
          this.queue.shift();
          this.droppedFrames += 1;
        }
        this.queue.push(this.frame.slice());
        this.frame = new Uint8Array(FRAME_BYTES);
        this.frameLength = 0;
      }
    }
  }

  private pump(): void {
    if (this.phase !== 'recording') {
      return;
    }
    if (!this.hasAudioBudget(FRAME_BYTES)) {
      this.dropQueuedForBudget();
      return;
    }
    const frame: Uint8Array | undefined = this.queue.shift();
    if (frame === undefined) {
      return;
    }
    if (!this.writeFrame(frame)) {
      this.failRecording(
        new VoiceInputFailure('transcription-failed', 'Voice recognition failed.'),
      );
    }
  }

  private hasAudioBudget(bytes: number): boolean {
    return this.bytesWritten + bytes <= MAX_AUDIO_BYTES;
  }

  private dropQueuedForBudget(): void {
    const dropped: number = this.queue.length;
    if (dropped === 0) {
      return;
    }
    this.queue = [];
    const firstDrop: boolean = this.limitDrops === 0;
    this.limitDrops += dropped;
    if (firstDrop) {
      hilog.info(DOMAIN, TAG, 'diag audio budget reached wroteBytes=%{public}d', this.bytesWritten);
    }
  }

  private writeFrame(frame: Uint8Array): boolean {
    if (this.engine === null) {
      return false;
    }
    if (!this.hasAudioBudget(frame.length)) {
      this.limitDrops += 1;
      return true;
    }
    try {
      this.engine.writeAudio(this.sessionId, frame);
    } catch (caught) {
      const error: BusinessError = caught as BusinessError;
      hilog.error(
        DOMAIN,
        TAG,
        'writeAudio failed code=%{public}d message=%{public}s',
        error.code,
        error.message,
      );
      return false;
    }

    this.bytesWritten += frame.length;
    this.frameCount += 1;
    const decibels: number = this.decibelsFor(frame);
    if (decibels > this.peakDecibels) {
      this.peakDecibels = decibels;
    }
    if (decibels < SILENT_DECIBELS) {
      this.silentFrames += 1;
    }
    const elapsed: number = Math.min(
      VOICE_RECORDING_LIMIT_SECONDS,
      Math.floor(this.bytesWritten / BYTES_PER_SECOND),
    );
    if (this.frameCount % 2 === 0 || elapsed !== this.lastReportedElapsed) {
      this.lastReportedElapsed = elapsed;
      if (this.listener !== null) {
        this.listener.onLevel(normalizeVoiceInputDecibels(decibels), elapsed);
      }
    }
    if (this.frameCount % DIAG_TICK_FRAMES === 0) {
      hilog.debug(
        DOMAIN,
        TAG,
        'diag tick t=%{public}dms rms=%{public}ddB peak=%{public}ddB quiet=%{public}d q=%{public}d drop=%{public}d results=%{public}d',
        elapsed * 1000,
        Math.round(decibels),
        Math.round(this.peakDecibels),
        this.silentFrames,
        this.queue.length,
        this.droppedFrames,
        this.resultCount,
      );
    }
    return true;
  }

  private decibelsFor(frame: Uint8Array): number {
    const samples: Int16Array = new Int16Array(
      frame.buffer,
      frame.byteOffset,
      frame.byteLength / 2,
    );
    let sum: number = 0;
    for (let index: number = 0; index < samples.length; index += 1) {
      const sample: number = samples[index] / 32768;
      sum += sample * sample;
    }
    const rms: number = Math.sqrt(sum / samples.length);
    return rms > 0.000001 ? 20 * Math.log(rms) / Math.LN10 : -60;
  }

  private currentTranscript(): string {
    let text: string = '';
    for (let index: number = 0; index < this.finalSegments.length; index += 1) {
      text += this.finalSegments[index];
    }
    return text.length > 0 ? text : this.partialTranscript;
  }

  /**
   * One bounded, numeric-only line per session. It separates the failure modes
   * that otherwise all surface as "No speech was detected": no PCM reaching the
   * engine, PCM that is only microphone floor, and PCM the engine ignored.
   */
  private logDiagnostics(outcome: string): void {
    if (this.diagnosticsLogged || this.startedAtMs === 0) {
      return;
    }
    this.diagnosticsLogged = true;
    hilog.info(
      DOMAIN,
      TAG,
      'diag end outcome=%{public}s verdict=%{public}s dur=%{public}dms pcm=%{public}d/%{public}d/%{public}d peak=%{public}ddB quiet=%{public}d/%{public}d qdrop=%{public}d bdrop=%{public}d wrote=%{public}d res=%{public}d/%{public}d chars=%{public}d first=%{public}dms fin=%{public}dms ev=%{public}d err=%{public}d',
      outcome,
      this.resolveVerdict(outcome),
      Date.now() - this.startedAtMs,
      this.captureChunks,
      this.captureBytes,
      this.captureChunkMax,
      Math.round(this.peakDecibels),
      this.silentFrames,
      this.frameCount,
      this.droppedFrames,
      this.limitDrops,
      this.bytesWritten,
      this.resultCount,
      this.finalResultCount,
      this.transcriptChars,
      this.firstResultMs,
      this.finishLatencyMs,
      this.lastEventCode,
      this.lastErrorCode,
    );
  }

  private resolveVerdict(outcome: string): string {
    if (this.engineOverrun) {
      return 'audio-overrun';
    }
    if (outcome === 'cancelled') {
      return 'cancelled';
    }
    if (this.captureBytes === 0) {
      return 'no-pcm';
    }
    if (this.peakDecibels < SILENT_DECIBELS) {
      return 'mic-silent';
    }
    if (this.resultCount === 0) {
      return 'engine-no-result';
    }
    if (this.transcriptChars === 0) {
      return this.finalResultCount === 0 ? 'no-final-result' : 'empty-transcript';
    }
    return 'ok';
  }

  private handleComplete(): void {
    if (this.phase === 'finishing') {
      this.resolveFinish(this.currentTranscript());
      return;
    }
    if (this.phase === 'recording') {
      // Should not happen in long mode, but never strand the UI on an early end.
      const transcript: string = this.currentTranscript();
      this.transcriptChars = transcript.length;
      this.phase = 'closed';
      try {
        if (this.listener !== null) {
          this.listener.onCompleted(transcript);
        }
      } finally {
        this.logDiagnostics('auto-complete');
        void this.release();
      }
    }
  }

  private handleEngineError(errorCode: number, errorMessage: string): void {
    const failure: VoiceInputFailure = failureForCode(errorCode);
    this.lastErrorCode = errorCode;
    if (errorCode === 1002200003) {
      this.engineOverrun = true;
    }
    hilog.error(
      DOMAIN,
      TAG,
      'speech error code=%{public}d message=%{public}s',
      errorCode,
      errorMessage,
    );
    if (this.phase === 'preparing') {
      this.rejectStart(failure);
      return;
    }
    if (this.phase === 'finishing') {
      this.rejectFinish(failure);
      return;
    }
    if (this.phase === 'recording') {
      this.failRecording(failure);
    }
  }

  private handleInterruption(): void {
    this.failRecording(new VoiceInputFailure('interrupted', 'Voice recording was interrupted.'));
  }

  private failRecording(failure: VoiceInputFailure): void {
    if (this.phase !== 'recording') {
      return;
    }
    this.phase = 'closed';
    try {
      if (this.listener !== null) {
        this.listener.onInterrupted(failure);
      }
    } finally {
      this.logDiagnostics('failed');
      void this.cancelInternal();
    }
  }

  private resolveStart(): void {
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer);
      this.startTimer = -1;
    }
    const resolve: (() => void) | null = this.startResolve;
    this.startResolve = null;
    this.startReject = null;
    if (resolve !== null) {
      resolve();
    }
  }

  private rejectStart(failure: VoiceInputFailure): void {
    if (this.startTimer !== -1) {
      clearTimeout(this.startTimer);
      this.startTimer = -1;
    }
    const reject: ((failure: VoiceInputFailure) => void) | null = this.startReject;
    this.startResolve = null;
    this.startReject = null;
    if (reject !== null) {
      reject(failure);
    } else {
      this.startFailure = failure;
    }
  }

  private resolveFinish(transcript: string): void {
    if (this.finishTimer !== -1) {
      clearTimeout(this.finishTimer);
      this.finishTimer = -1;
    }
    const resolve: ((transcript: string) => void) | null = this.finishResolve;
    this.finishResolve = null;
    this.finishReject = null;
    if (resolve !== null) {
      resolve(transcript);
    }
  }

  private rejectFinish(failure: VoiceInputFailure): void {
    if (this.finishTimer !== -1) {
      clearTimeout(this.finishTimer);
      this.finishTimer = -1;
    }
    const reject: ((failure: VoiceInputFailure) => void) | null = this.finishReject;
    this.finishResolve = null;
    this.finishReject = null;
    if (reject !== null) {
      reject(failure);
    }
  }

  private clearPump(): void {
    if (this.pumpTimer !== -1) {
      clearInterval(this.pumpTimer);
      this.pumpTimer = -1;
    }
  }

  private sleep(milliseconds: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, milliseconds);
    });
  }
}
