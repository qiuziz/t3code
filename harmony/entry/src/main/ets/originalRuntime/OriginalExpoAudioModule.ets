import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface AudioPermissionResponse {
  status: string;
  granted: boolean;
  canAskAgain: boolean;
  expires: string;
}

interface RecorderEntry {
  recorder: media.AVRecorder;
  fd: number;
  filePath: string;
  uri: string;
}

function makePermission(granted: boolean, canAskAgain: boolean): AudioPermissionResponse {
  return {
    status: granted ? 'granted' : 'denied',
    granted: granted,
    canAskAgain: canAskAgain,
    expires: 'never',
  };
}

class OriginalExpoAudioModule extends UITurboModule {
  private players: Map<string, media.AVPlayer> = new Map();
  private recorders: Map<string, RecorderEntry> = new Map();

  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  setAudioSessionOwner(_owned: boolean): void {
    // Session ownership tracked in JS audioSession.ts
  }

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
      const grantStatus = atManager.checkAccessTokenSync(tokenId, 'ohos.permission.MICROPHONE' as Permissions);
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
      const result = await atManager.requestPermissionsFromUser(uiAbilityCtx, ['ohos.permission.MICROPHONE' as Permissions]);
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
    player.on('stateChange', (state: string) => {
      if (state === 'initialized') {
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
    } catch (_err) {
      // ignore
    }
  }

  async recorderPrepareAsync(id: string): Promise<string> {
    await this.recorderReleaseAsync(id);
    const uiAbilityCtx = this.ctx.uiAbilityContext as common.UIAbilityContext | undefined;
    const cacheDir: string = uiAbilityCtx ? uiAbilityCtx.cacheDir : '/data/storage/el2/base/haps/entry/cache';
    const recDir: string = cacheDir + '/t3-audio-recordings';
    try {
      if (!fileIo.accessSync(recDir)) {
        fileIo.mkdirSync(recDir);
      }
    } catch (_err) {
      // ignore if exists
    }
    const filePath: string = recDir + '/rec_' + String(Date.now()) + '.m4a';
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    const recorder = await media.createAVRecorder();
    const config: media.AVRecorderConfig = {
      audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
      profile: {
        audioBitrate: 128000,
        audioChannels: 1,
        audioCodec: media.CodecMimeType.AUDIO_AAC,
        audioSampleRate: 44100,
        fileFormat: media.ContainerFormatType.CFT_MPEG_4A,
      },
      url: 'fd://' + String(file.fd),
    };
    await recorder.prepare(config);
    const uri: string = 'file://' + filePath;
    this.recorders.set(id, {
      recorder: recorder,
      fd: file.fd,
      filePath: filePath,
      uri: uri,
    });
    return uri;
  }

  async recorderStartAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return;
    }
    await entry.recorder.start();
  }

  async recorderPauseAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return;
    }
    await entry.recorder.pause();
  }

  async recorderStopAsync(id: string): Promise<string> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return '';
    }
    try {
      await entry.recorder.stop();
    } catch (_err) {
      // ignore
    }
    return entry.uri;
  }

  async recorderReleaseAsync(id: string): Promise<void> {
    const entry = this.recorders.get(id);
    if (!entry) {
      return;
    }
    this.recorders.delete(id);
    try {
      await entry.recorder.release();
    } catch (_err) {
      // ignore
    }
    try {
      fileIo.closeSync(entry.fd);
    } catch (_err) {
      // ignore
    }
  }
}

export function createOriginalExpoAudioModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoAudioModule(ctx);
}
