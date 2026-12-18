import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface ExpoGlassConstants {
  isLiquidGlassAvailable: boolean;
  isGlassEffectAPIAvailable: boolean;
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
    return false;
  }

  async prepareAppleSpeech(_locale: string): Promise<string | null> {
    return null;
  }

  async transcribeWithAppleSpeech(_uri: string, _locale: string): Promise<string> {
    throw new Error('Apple Speech is not available on HarmonyOS');
  }

  async decodeRecording(_uri: string): Promise<ArrayBuffer> {
    return new ArrayBuffer(0);
  }
}

export function createOriginalExpoGlassEffectModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoGlassEffectModule(ctx);
}

export function createOriginalT3VoiceTranscriptionModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3VoiceTranscriptionModule(ctx);
}
