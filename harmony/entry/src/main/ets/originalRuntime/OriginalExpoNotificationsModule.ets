import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';
import {
  isNotificationPermissionEnabled,
  refreshPushRegistration,
  promptEnableNotification,
  PushRegistrationSnapshot,
} from '../push/PushRegistration';
import { announceDefaultPushRegistration } from '../push/DefaultPushRegistration';

interface NotificationPermissionOutput {
  status: string;
  granted: boolean;
  canAskAgain: boolean;
  expires: string;
}

interface DevicePushTokenOutput {
  type: string;
  data: string;
  status: string;
  message: string;
}

class OriginalExpoNotificationsModule extends UITurboModule {
  async getPermissionsAsync(): Promise<NotificationPermissionOutput> {
    try {
      const enabled: boolean = await isNotificationPermissionEnabled();
      return {
        status: enabled ? 'granted' : 'denied',
        granted: enabled,
        canAskAgain: !enabled,
        expires: 'never',
      };
    } catch (_e) {
      return { status: 'denied', granted: false, canAskAgain: false, expires: 'never' };
    }
  }

  async requestPermissionsAsync(_options?: Object | null): Promise<NotificationPermissionOutput> {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return { status: 'denied', granted: false, canAskAgain: false, expires: 'never' };
    }
    try {
      await promptEnableNotification(uiContext);
      const granted: boolean = await isNotificationPermissionEnabled();
      if (granted) {
        void announceDefaultPushRegistration(uiContext);
      }
      return {
        status: granted ? 'granted' : 'denied',
        granted: granted,
        canAskAgain: !granted,
        expires: 'never',
      };
    } catch (_e) {
      return { status: 'denied', granted: false, canAskAgain: false, expires: 'never' };
    }
  }

  async getDevicePushTokenAsync(): Promise<DevicePushTokenOutput> {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return {
        type: 'harmony',
        data: '',
        status: 'unavailable',
        message: 'UIAbilityContext unavailable.',
      };
    }
    try {
      const snapshot: PushRegistrationSnapshot = await refreshPushRegistration(uiContext);
      if (snapshot.status === 'ready' && snapshot.token.length > 0) {
        void announceDefaultPushRegistration(uiContext);
      }
      return {
        type: 'harmony',
        data: snapshot.token,
        status: snapshot.status,
        message: snapshot.message,
      };
    } catch (_e) {
      return {
        type: 'harmony',
        data: '',
        status: 'unavailable',
        message: 'PushKit token unavailable on this build or device.',
      };
    }
  }

  async dismissAllNotificationsAsync(): Promise<void> {
    try {
      await notificationManager.cancelAll();
    } catch (_e) {
    }
  }
}

export function createOriginalExpoNotificationsModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoNotificationsModule(ctx);
}
