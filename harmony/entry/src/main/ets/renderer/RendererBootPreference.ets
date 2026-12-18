import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import preferences from '@ohos.data.preferences';

export type RendererBootMode = 'arkts' | 'rn';
type StoredRendererBoot = 'arkts' | 'arkts-armed' | 'arkts-recovery' | 'rn-armed' | 'rn-starting' | 'rn-ready-booting' | 'rn-ready';

const PREFERENCE_FILE: string = 't3_renderer_boot_v1';
const BOOT_KEY: string = 'boot';

export class RendererBootChoice {
  readonly mode: RendererBootMode;
  readonly attemptId: number;
  readonly rendererSwitchRestart: boolean;
  readonly recoveredFromRn: boolean;

  constructor(mode: RendererBootMode, attemptId: number, rendererSwitchRestart: boolean, recoveredFromRn: boolean) {
    this.mode = mode;
    this.attemptId = attemptId;
    this.rendererSwitchRestart = rendererSwitchRestart;
    this.recoveredFromRn = recoveredFromRn;
  }
}

export type RendererRestartStatus = 'restart-requested' | 'unchanged' | 'busy' | 'not-current' |
  'checkpoint-failed' | 'persistence-failed' | 'restart-rejected' | 'rollback-failed';

export class RendererRestartResult {
  readonly status: RendererRestartStatus;
  readonly errorCode: number;

  constructor(status: RendererRestartStatus, errorCode: number = 0) {
    this.status = status;
    this.errorCode = errorCode;
  }
}

/** One object per EntryAbility cold boot; never re-read/re-route on onNewWant. */
export class RendererBootPreference {
  private readonly context: common.UIAbilityContext;
  private prefs: preferences.Preferences | null = null;
  private boot: Promise<RendererBootChoice> | null = null;
  private activeRnAttemptId: number = 0;
  private busy: boolean = false;
  private requestSubmitted: boolean = false;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  beginBoot(): Promise<RendererBootChoice> {
    if (this.boot === null) {
      this.boot = this.resolveBoot();
    }
    return this.boot;
  }

  /**
   * Checkpoint the original owner before writing the next mode. The caller
   * supplies the currently focused settings/root guard; the OS checks true
   * focus again. A submitted request is not a completed boot.
   */
  async restartTo(mode: RendererBootMode, checkpoint: () => Promise<boolean>,
    isCurrent: () => boolean): Promise<RendererRestartResult> {
    if (this.busy || this.requestSubmitted) {
      return new RendererRestartResult('busy');
    }
    this.busy = true;
    try {
      const oldRoot: RendererBootChoice = await this.beginBoot();
      if (oldRoot.mode === mode) {
        return new RendererRestartResult('unchanged');
      }
      if (!this.stillCurrent(isCurrent)) {
        return new RendererRestartResult('not-current');
      }
      try {
        if (!(await checkpoint())) {
          return new RendererRestartResult('checkpoint-failed');
        }
      } catch (caught) {
        return new RendererRestartResult('checkpoint-failed', this.errorCode(caught as BusinessError));
      }
      if (!this.stillCurrent(isCurrent)) {
        return new RendererRestartResult('not-current');
      }
      let previous: StoredRendererBoot;
      try {
        previous = await this.read();
      } catch (caught) {
        return new RendererRestartResult('persistence-failed', this.errorCode(caught as BusinessError));
      }
      if (!this.stillCurrent(isCurrent)) {
        return new RendererRestartResult('not-current');
      }
      const next: StoredRendererBoot = mode === 'rn' ? 'rn-armed' : 'arkts-armed';
      try {
        await this.write(next);
      } catch (caught) {
        return await this.rollback(previous, 'persistence-failed', this.errorCode(caught as BusinessError));
      }
      if (!this.stillCurrent(isCurrent)) {
        return await this.rollback(previous, 'not-current', 0);
      }
      const route: Want = {
        bundleName: 'com.qiuz.t3code.mobile',
        moduleName: 'entry',
        abilityName: 'EntryAbility',
      };
      try {
        this.context.getApplicationContext().restartApp(route);
      } catch (caught) {
        return await this.rollback(previous, 'restart-rejected', this.errorCode(caught as BusinessError));
      }
      this.requestSubmitted = true;
      return new RendererRestartResult('restart-requested');
    } finally {
      this.busy = false;
    }
  }

  /** Call only after the actual root has produced its first visual frame. */
  markRnFirstFrame(attemptId: number): Promise<boolean> {
    return this.finishRnBoot(attemptId, 'rn-ready');
  }

  /** Persist a safe next boot without re-entering the renderer or auto-restarting. */
  markRnBootFailed(attemptId: number): Promise<boolean> {
    return this.finishRnBoot(attemptId, 'arkts-recovery');
  }

  private async resolveBoot(): Promise<RendererBootChoice> {
    let stored: StoredRendererBoot;
    try {
      stored = await this.read();
    } catch (_caught) {
      return new RendererBootChoice('arkts', 0, false, true);
    }
    if (stored === 'arkts-armed') {
      await this.restoreArkts();
      return new RendererBootChoice('arkts', 0, true, false);
    }
    if (stored === 'rn-starting' || stored === 'arkts-recovery') {
      // The previous cold boot did not reach RN first frame. No auto retry.
      await this.restoreArkts();
      return new RendererBootChoice('arkts', 0, false, true);
    }
    if (stored === 'rn-armed' || stored === 'rn-ready' || stored === 'rn-ready-booting') {
      const nextGuard: StoredRendererBoot = stored === 'rn-ready' ? 'rn-ready-booting' : 'rn-starting';
      try {
        // This disk guard must finish before the caller mounts any RN UI.
        // An already-proven rn-ready boot tolerates one interrupted launch (e.g. force-stop)
        // before falling back to ArkTS on a second consecutive failure.
        await this.write(nextGuard);
      } catch (_caught) {
        await this.restoreArkts();
        return new RendererBootChoice('arkts', 0, stored === 'rn-armed', true);
      }
      this.activeRnAttemptId = 1;
      return new RendererBootChoice('rn', this.activeRnAttemptId, stored === 'rn-armed', false);
    }
    return new RendererBootChoice('arkts', 0, false, false);
  }

  private async finishRnBoot(attemptId: number, state: StoredRendererBoot): Promise<boolean> {
    if (attemptId <= 0 || attemptId !== this.activeRnAttemptId || this.busy || this.requestSubmitted) {
      return false;
    }
    this.busy = true;
    try {
      await this.write(state);
      this.activeRnAttemptId = 0;
      return true;
    } catch (_caught) {
      // Do not treat a write failure as first-frame confirmation.
      return false;
    } finally {
      this.busy = false;
    }
  }

  private async restoreArkts(): Promise<void> {
    try {
      await this.write('arkts');
    } catch (_caught) {
      // Same boot still goes to ArkTS. An intact old guard remains fail-closed.
    }
  }

  private async getPrefs(): Promise<preferences.Preferences> {
    if (this.prefs === null) {
      this.prefs = await preferences.getPreferences(this.context, { name: PREFERENCE_FILE });
    }
    return this.prefs;
  }

  private async read(): Promise<StoredRendererBoot> {
    const prefs: preferences.Preferences = await this.getPrefs();
    const raw = await prefs.get(BOOT_KEY, 'arkts');
    if (raw === 'arkts' || raw === 'arkts-armed' || raw === 'arkts-recovery' || raw === 'rn-armed' ||
      raw === 'rn-starting' || raw === 'rn-ready-booting' || raw === 'rn-ready') {
      return raw;
    }
    throw new Error('Invalid renderer preference');
  }

  private async write(state: StoredRendererBoot): Promise<void> {
    const prefs: preferences.Preferences = await this.getPrefs();
    await prefs.put(BOOT_KEY, state);
    await prefs.flush();
  }

  private async rollback(previous: StoredRendererBoot, status: RendererRestartStatus,
    errorCode: number): Promise<RendererRestartResult> {
    try {
      await this.write(previous);
      return new RendererRestartResult(status, errorCode);
    } catch (_caught) {
      return new RendererRestartResult('rollback-failed', errorCode);
    }
  }

  private stillCurrent(isCurrent: () => boolean): boolean {
    try {
      return isCurrent();
    } catch (_caught) {
      return false;
    }
  }

  private errorCode(error: BusinessError | null | undefined): number {
    return typeof error?.code === 'number' ? error.code : 0;
  }
}
