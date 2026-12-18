import { vibrator } from '@kit.SensorServiceKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

async function triggerDurationMs(durationMs: number): Promise<void> {
  try {
    await vibrator.startVibration(
      { type: 'time', duration: durationMs },
      { id: 0, usage: 'touch' },
    );
  } catch (_e) {
    // Emulator or devices without vibrator/permission degrade silently.
  }
}

class OriginalExpoHapticsModule extends UITurboModule {
  async impactAsync(style?: string): Promise<void> {
    const s: string = typeof style === 'string' ? style.toLowerCase() : 'medium';
    let ms: number = 15;
    if (s === 'light' || s === 'soft') ms = 8;
    else if (s === 'heavy' || s === 'rigid') ms = 25;
    await triggerDurationMs(ms);
  }

  async notificationAsync(type?: string): Promise<void> {
    const t: string = typeof type === 'string' ? type.toLowerCase() : 'success';
    let ms: number = 18;
    if (t === 'error') ms = 32;
    else if (t === 'warning') ms = 22;
    await triggerDurationMs(ms);
  }

  async selectionAsync(): Promise<void> {
    await triggerDurationMs(6);
  }

  async performAndroidHapticsAsync(_type?: string): Promise<void> {
    await triggerDurationMs(10);
  }
}

export function createOriginalExpoHapticsModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoHapticsModule(ctx);
}
