import { abilityAccessCtrl, bundleManager, common, Permissions } from "@kit.AbilityKit";
import { audio } from "@kit.AudioKit";
import { media } from "@kit.MediaKit";
import { fileIo } from "@kit.CoreFileKit";
import { UITurboModule, UITurboModuleContext } from "@rnoh/react-native-openharmony";

interface AudioPermissionResponse {
  status: string;
  granted: boolean;
  canAskAgain: boolean;
  expires: string;
}

interface RecorderEntry {
  capturer: audio.AudioCapturer;
  fd: number;
  filePath: string;
  uri: string;
  pcmBytesWritten: number;
  paused: boolean;
  released: boolean;
}

const WAV_HEADER_BYTES: number = 44;
const RECORDER_SAMPLE_RATE: number = 16000;
const RECORDER_CHANNELS: number = 1;
const RECORDER_BITS_PER_SAMPLE: number = 16;

function makePermission(granted: boolean, canAskAgain: boolean): AudioPermissionResponse {
  return {
    status: granted ? "granted" : "denied",
    granted: granted,
    canAskAgain: canAskAgain,
    expires: "never",
  };
}

function buildWavHeader(pcmDataBytes: number): ArrayBuffer {
  const header = new ArrayBuffer(WAV_HEADER_BYTES);
  const view = new DataView(header);
  const byteRate = RECORDER_SAMPLE_RATE * RECORDER_CHANNELS * (RECORDER_BITS_PER_SAMPLE / 8);
  const blockAlign = RECORDER_CHANNELS * (RECORDER_BITS_PER_SAMPLE / 8);
  const riffSize = 36 + Math.max(0, pcmDataBytes);

  // "RIFF"
  view.setUint8(0, 0x52);
  view.setUint8(1, 0x49);
  view.setUint8(2, 0x46);
  view.setUint8(3, 0x46);
  view.setUint32(4, riffSize, true);
  // "WAVE"
  view.setUint8(8, 0x57);
  view.setUint8(9, 0x41);
  view.setUint8(10, 0x56);
  view.setUint8(11, 0x45);
  // "fmt "
  view.setUint8(12, 0x66);
  view.setUint8(13, 0x6d);
  view.setUint8(14, 0x74);
  view.setUint8(15, 0x20);
  view.setUint32(16, 16, true); // PCM chunk size
  view.setUint16(20, 1, true); // AudioFormat = 1 (PCM)
  view.setUint16(22, RECORDER_CHANNELS, true);
  view.setUint32(24, RECORDER_SAMPLE_RATE, true);
  view.setUint32(28, byteRate, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, RECORDER_BITS_PER_SAMPLE, true);
  // "data"
  view.setUint8(36, 0x64);
  view.setUint8(37, 0x61);
  view.setUint8(38, 0x74);
  view.setUint8(39, 0x61);
  view.setUint32(40, Math.max(0, pcmDataBytes), true);
  return header;
}

class OriginalExpoAudioModule extends UITurboModule {
  private players: Map<string, media.AVPlayer> = new Map();
  private recorders: Map<string, RecorderEntry> = new Map();

  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  setAudioSessionOwner(_owned: boolean): void {}

  async setIsAudioActiveAsync(_active: boolean): Promise<void> {
    return;
  }

  async setAudioModeAsync(_mode?: Object): Promise<void> {
    return;
  }

  async getRecordingPermissionsAsync(): Promise<AudioPermissionResponse> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = bundleInfo.appInfo.accessTokenId;
      const grantStatus = atManager.checkAccessTokenSync(tokenId, "ohos.permission.MICROPHONE" as Permissions);
      return makePermission(grantStatus === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED, true);
    } catch (_err) {
      return makePermission(false, true);
    }
  }

  async requestRecordingPermissionsAsync(): Promise<AudioPermissionResponse> {
    try {
      const current = await this.getRecordingPermissionsAsync();
      if (current.granted) {
        return current;
      }
      const uiAbilityCtx = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
      if (!uiAbilityCtx) {
        return makePermission(false, true);
      }
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(uiAbilityCtx, ["ohos.permission.MICROPHONE" as Permissions]);
      const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
      return makePermission(granted, !granted);
    } catch (_err) {
      return makePermission(false, true);
    }
  }

  async requestNotificationPermissionsAsync(): Promise<AudioPermissionResponse> {
    return makePermission(true, true);
  }

  async preload(_source?: Object, _preferredForwardBufferDuration?: number): Promise<void> {
    return;
  }

  async clearPreloadedSource(_source?: Object): Promise<void> {
    return;
  }

  async clearAllPreloadedSources(): Promise<void> {
    return;
  }

  async getPreloadedSources(): Promise<string[]> {
    return [];
  }

  private async ensurePlayer(id: string): Promise<media.AVPlayer> {
    const existing = this.players.get(id);
    if (existing) {
      return existing;
    }
    const player = await media.createAVPlayer();
    player.on("stateChange", (state: string) => {
      if (state === "initialized") {
        player.prepare().catch(() => {});
      }
    });
    this.players.set(id, player);
    return player;
  }

  async playerCreateAsync(id: string, uri: string): Promise<void> {
    if (!uri) {
      return;
    }
    const player = await this.ensurePlayer(id);
    player.url = uri;
  }

  async playerPlayAsync(id: string): Promise<void> {
    const player = this.players.get(id);
    if (!player) {
      return;
    }
    await player.play();
  }

  async playerPauseAsync(id: string): Promise<void> {
    const player = this.players.get(id);
    if (!player) {
      return;
    }
    await player.pause();
  }

  async playerReplaceAsync(id: string, uri: string): Promise<void> {
    const player = await this.ensurePlayer(id);
    await player.reset();
    if (uri) {
      player.url = uri;
    }
  }

  async playerSeekAsync(id: string, seconds: number): Promise<void> {
    const player = this.players.get(id);
    if (!player) {
      return;
    }
    const targetMs: number = Math.max(0, Math.round(seconds * 1000));
    player.seek(targetMs);
  }

  async playerSetRateAsync(id: string, rate: number): Promise<void> {
    const player = this.players.get(id);
    if (!player) {
      return;
    }
    if (rate >= 1.9) {
      player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_2_00_X);
    } else if (rate >= 1.4) {
      player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_1_50_X);
    } else if (rate >= 1.2) {
      player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_1_25_X);
    } else if (rate <= 0.8) {
      player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_0_75_X);
    } else {
      player.setSpeed(media.PlaybackSpeed.SPEED_FORWARD_1_00_X);
    }
  }

  async playerReleaseAsync(id: string): Promise<void> {
    const player = this.players.get(id);
    if (!player) {
      return;
    }
    this.players.delete(id);
    try {
      await player.release();
    } catch (_err) {}
  }

  async recorderPrepareAsync(id: string): Promise<string> {
    await this.recorderReleaseAsync(id);
    const uiAbilityCtx = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    const cacheDir: string = uiAbilityCtx ? uiAbilityCtx.cacheDir : "/data/storage/el2/base/haps/entry/cache";
    const recDir: string = cacheDir + "/t3-audio-recordings";
    try {
      if (!fileIo.accessSync(recDir)) {
        fileIo.mkdirSync(recDir);
      }
    } catch (_err) {}
    const filePath: string = recDir + "/rec_" + String(Date.now()) + ".wav";
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    // Reserve 44-byte WAV header at offset 0.
    fileIo.writeSync(file.fd, buildWavHeader(0), { offset: 0, length: WAV_HEADER_BYTES });

    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
    };
    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_MIC,
      capturerFlags: 0,
    };
    const capturer = await audio.createAudioCapturer({
      streamInfo: streamInfo,
      capturerInfo: capturerInfo,
    });

    const uri: string = "file://" + filePath;
    const entry: RecorderEntry = {
      capturer: capturer,
      fd: file.fd,
      filePath: filePath,
      uri: uri,
      pcmBytesWritten: 0,
      paused: false,
      released: false,
    };

    capturer.on("readData", (buffer: ArrayBuffer) => {
      if (entry.released || entry.paused || buffer.byteLength <= 0) {
        return;
      }
      try {
        fileIo.writeSync(entry.fd, buffer, {
          offset: WAV_HEADER_BYTES + entry.pcmBytesWritten,
          length: buffer.byteLength,
        });
        entry.pcmBytesWritten += buffer.byteLength;
      } catch (_writeErr) {}
    });

    this.recorders.set(id, entry);
    return uri;
  }

  async recorderStartAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry || entry.released) {
      return;
    }
    entry.paused = false;
    await entry.capturer.start();
  }

  async recorderPauseAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry || entry.released) {
      return;
    }
    entry.paused = true;
    try {
      await entry.capturer.stop();
    } catch (_err) {}
  }

  async recorderStopAsync(id: string): Promise<string> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return "";
    }
    entry.paused = true;
    try {
      await entry.capturer.stop();
    } catch (_err) {}
    try {
      // Patch final RIFF/data sizes in WAV header.
      fileIo.writeSync(entry.fd, buildWavHeader(entry.pcmBytesWritten), {
        offset: 0,
        length: WAV_HEADER_BYTES,
      });
      fileIo.fsyncSync(entry.fd);
    } catch (_err) {}
    return entry.uri;
  }

  async recorderReleaseAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return;
    }
    entry.released = true;
    this.recorders.delete(id);
    try {
      await entry.capturer.release();
    } catch (_err) {}
    try {
      fileIo.closeSync(entry.fd);
    } catch (_err) {}
  }
}

export function createOriginalExpoAudioModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoAudioModule(ctx);
}
