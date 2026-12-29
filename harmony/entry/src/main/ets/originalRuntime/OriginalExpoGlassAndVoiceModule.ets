import { fileIo } from "@kit.CoreFileKit";
import { speechRecognizer } from "@kit.CoreSpeechKit";
import { i18n } from "@kit.LocalizationKit";
import { hilog } from "@kit.PerformanceAnalysisKit";
import { UITurboModule, UITurboModuleContext } from "@rnoh/react-native-openharmony";

interface ExpoGlassConstants {
  isLiquidGlassAvailable: boolean;
  isGlassEffectAPIAvailable: boolean;
}

interface ResolvedSpeechLocale {
  language: string;
  locate: string;
}

interface CreatedSpeechEngine {
  engine: speechRecognizer.SpeechRecognitionEngine;
  resolvedLanguage: string;
}

const SAMPLE_RATE: number = 16000;
const FRAME_BYTES: number = 1280; // 40ms @ 16kHz mono S16LE
const MAX_TRANSCRIBE_BYTES: number = SAMPLE_RATE * 2 * 59; // CoreSpeechKit <60s limit
const TRANSCRIBE_TIMEOUT_MS: number = 15000;

function stripFileScheme(uri: string): string {
  if (!uri) return "";
  if (uri.startsWith("file://")) {
    const rest = uri.slice("file://".length);
    if (rest.startsWith("/")) {
      return rest;
    }
    const slash = rest.indexOf("/");
    return slash >= 0 ? rest.slice(slash) : rest;
  }
  return uri;
}

function readPcmPayloadFromWav(filePath: string): Uint8Array {
  const stat = fileIo.statSync(filePath);
  const totalSize = stat.size;
  if (totalSize <= 0) {
    return new Uint8Array(0);
  }
  const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
  try {
    const rawBuf = new ArrayBuffer(totalSize);
    const bytesRead = fileIo.readSync(file.fd, rawBuf, { offset: 0, length: totalSize });
    const bytes = new Uint8Array(rawBuf, 0, bytesRead);
    // Detect standard RIFF/WAVE header and locate "data" chunk.
    if (
      bytes.byteLength >= 44 &&
      bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x41 && bytes[10] === 0x56 && bytes[11] === 0x45
    ) {
      let offset = 12;
      const view = new DataView(rawBuf, 0, bytesRead);
      while (offset + 8 <= bytesRead) {
        const isData =
          bytes[offset] === 0x64 &&
          bytes[offset + 1] === 0x61 &&
          bytes[offset + 2] === 0x74 &&
          bytes[offset + 3] === 0x61;
        const chunkSize = view.getUint32(offset + 4, true);
        if (isData) {
          const start = offset + 8;
          const end = Math.min(bytesRead, start + chunkSize);
          return bytes.subarray(start, end);
        }
        offset += 8 + chunkSize + (chunkSize % 2);
      }
      return bytes.subarray(44);
    }
    return bytes;
  } finally {
    fileIo.closeSync(file);
  }
}

class OriginalExpoGlassEffectModule extends UITurboModule {
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  getConstants(): ExpoGlassConstants {
    return {
      isLiquidGlassAvailable: true,
      isGlassEffectAPIAvailable: true,
    };
  }
}

class OriginalT3VoiceTranscriptionModule extends UITurboModule {
  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  isAppleSpeechAvailable(): boolean {
    try {
      const resolved = this.resolveSpeechLocale("");
      hilog.info(0x0000, "T3Voice", "NATIVE-45 speech locale resolved=%{public}s locate=%{public}s", resolved.language, resolved.locate);
      return typeof speechRecognizer?.createEngine === "function";
    } catch (_) {
      return false;
    }
  }

  private resolveSpeechLocale(requestedLocale: string): ResolvedSpeechLocale {
    let raw = typeof requestedLocale === "string" ? requestedLocale.trim() : "";
    if (!raw) {
      try {
        raw = i18n.System.getSystemLocale() || "";
      } catch (_) {
        raw = "";
      }
    }
    const normalized = raw.replace(/_/g, "-");
    const parts = normalized.split("-").filter((p: string) => p.length > 0);
    const lang = (parts[0] || "zh").toLowerCase();
    const region = parts.length > 1 ? parts[parts.length - 1].toUpperCase() : (lang === "zh" ? "CN" : "US");
    const language = `${lang}-${region}`;
    return { language, locate: region };
  }

  private async createSpeechEngineForLocale(requestedLocale: string): Promise<CreatedSpeechEngine> {
    const resolved = this.resolveSpeechLocale(requestedLocale);
    try {
      const extraParams: Record<string, Object> = {
        "locate": resolved.locate,
        "recognizerMode": "long",
      };
      const engine = await speechRecognizer.createEngine({
        language: resolved.language,
        online: 1,
        extraParams: extraParams,
      });
      return { engine, resolvedLanguage: resolved.language };
    } catch (primaryErr) {
      if (resolved.language === "zh-CN") {
        throw primaryErr as Error;
      }
      const fallbackExtra: Record<string, Object> = {
        "locate": "CN",
        "recognizerMode": "long",
      };
      const fallbackEngine = await speechRecognizer.createEngine({
        language: "zh-CN",
        online: 1,
        extraParams: fallbackExtra,
      });
      return { engine: fallbackEngine, resolvedLanguage: "zh-CN" };
    }
  }

  async prepareAppleSpeech(locale: string): Promise<string | null> {
    if (!this.isAppleSpeechAvailable()) {
      return null;
    }
    let engine: speechRecognizer.SpeechRecognitionEngine | null = null;
    try {
      const created = await this.createSpeechEngineForLocale(locale);
      engine = created.engine;
      return created.resolvedLanguage;
    } catch (_) {
      return null;
    } finally {
      if (engine !== null) {
        try {
          engine.shutdown();
        } catch (_) {}
      }
    }
  }

  async transcribeWithAppleSpeech(uri: string, locale: string): Promise<string> {
    const localPath = stripFileScheme(uri);
    if (!localPath) {
      throw new Error("Empty recording URI");
    }
    const pcm = readPcmPayloadFromWav(localPath);
    if (pcm.byteLength === 0) {
      return "";
    }

    const created = await this.createSpeechEngineForLocale(locale);
    const engine = created.engine;
    const sessionId = `t3_rn_${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    const finalSegments: string[] = [];
    let partialTranscript = "";

    try {
      const transcript = await new Promise<string>((resolve, reject) => {
        let settled = false;
        const timer = setTimeout(() => {
          if (!settled) {
            settled = true;
            const joined = (finalSegments.join("") + partialTranscript).trim();
            resolve(joined);
          }
        }, TRANSCRIBE_TIMEOUT_MS);

        const done = (text: string): void => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          resolve(text.trim());
        };
        const fail = (err: Error): void => {
          if (settled) return;
          settled = true;
          clearTimeout(timer);
          reject(err);
        };

        const listener: speechRecognizer.RecognitionListener = {
          onStart: (_sid: string, _eventMessage: string): void => {
            try {
              const limit = Math.min(pcm.byteLength, MAX_TRANSCRIBE_BYTES);
              for (let offset = 0; offset < limit; offset += FRAME_BYTES) {
                const end = Math.min(limit, offset + FRAME_BYTES);
                const chunk = pcm.slice(offset, end);
                engine.writeAudio(sessionId, chunk);
              }
              engine.finish(sessionId);
            } catch (writeErr) {
              fail(new Error(`Voice audio write failed: ${String(writeErr)}`));
            }
          },
          onEvent: (_sid: string, _eventCode: number, _eventMessage: string): void => {},
          onResult: (_sid: string, result: speechRecognizer.SpeechRecognitionResult): void => {
            const text = typeof result?.result === "string" ? result.result : "";
            if (result?.isFinal) {
              if (text.length > 0) {
                finalSegments.push(text);
              }
              partialTranscript = "";
            } else {
              partialTranscript = text;
            }
          },
          onComplete: (_sid: string, _eventMessage: string): void => {
            done(finalSegments.join("") + partialTranscript);
          },
          onError: (_sid: string, errorCode: number, errorMessage: string): void => {
            const fallback = (finalSegments.join("") + partialTranscript).trim();
            if (fallback.length > 0) {
              done(fallback);
            } else {
              fail(new Error(`CoreSpeechKit error ${errorCode}: ${errorMessage}`));
            }
          },
        };

        engine.setListener(listener);
        const audioInfo: speechRecognizer.AudioInfo = {
          audioType: "pcm",
          sampleRate: SAMPLE_RATE,
          soundChannel: 1,
          sampleBit: 16,
        };
        const listenExtraParams: Record<string, Object> = {
          "recognitionMode": 1,
          "maxAudioDuration": 59000,
        };
        const startParams: speechRecognizer.StartParams = {
          sessionId: sessionId,
          audioInfo: audioInfo,
          extraParams: listenExtraParams,
        };
        engine.startListening(startParams);
      });
      return transcript;
    } finally {
      try {
        engine.shutdown();
      } catch (_) {}
    }
  }

  async decodeRecording(uri: string): Promise<ArrayBuffer> {
    const localPath = stripFileScheme(uri);
    if (!localPath) {
      return new ArrayBuffer(0);
    }
    try {
      const pcm = readPcmPayloadFromWav(localPath);
      const sampleCount = Math.floor(pcm.byteLength / 2);
      if (sampleCount <= 0) {
        return new ArrayBuffer(0);
      }
      const view = new DataView(pcm.buffer, pcm.byteOffset, sampleCount * 2);
      const floats = new Float32Array(sampleCount);
      for (let i = 0; i < sampleCount; i++) {
        floats[i] = view.getInt16(i * 2, true) / 32768.0;
      }
      return floats.buffer;
    } catch (_) {
      return new ArrayBuffer(0);
    }
  }
}

export function createOriginalExpoGlassEffectModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoGlassEffectModule(ctx);
}

export function createOriginalT3VoiceTranscriptionModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3VoiceTranscriptionModule(ctx);
}
