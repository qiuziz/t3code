/**
 * Publishes a local SERVICE_INFORMATION notification with PUBLIC lock-screen
 * visibility and a WantAgent that opens EntryAbility. Used when Push Kit
 * delivers a message to receiveMessage (or for QA smoke) so lock-screen
 * plaintext + tap-to-open do not depend on AGC self-classification rights.
 */
import { notificationManager } from '@kit.NotificationKit';
import { wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x3200;
const TAG: string = 'PushLocalNotifier';
const BUNDLE_NAME: string = 'com.qiuz.t3code.mobile';
const ABILITY_NAME: string = 'EntryAbility';

export interface LocalPushContent {
  title: string;
  body: string;
  notificationId?: number;
}

async function buildOpenAppWantAgent(): Promise<WantAgent | null> {
  try {
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          deviceId: '',
          bundleName: BUNDLE_NAME,
          abilityName: ABILITY_NAME,
          action: '',
          entities: [],
          uri: '',
          parameters: {
            t3_from_notification: true,
          },
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: Date.now() % 100000,
      actionFlags: [wantAgent.WantAgentFlags.CONSTANT_FLAG],
    };
    return await wantAgent.getWantAgent(info);
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    hilog.warn(DOMAIN, TAG, 'getWantAgent failed code=%{public}d', code);
    return null;
  }
}

/**
 * Best-effort local notification. Never throws. Returns whether publish resolved.
 */
export async function publishLocalPushNotification(content: LocalPushContent): Promise<boolean> {
  const title: string = content.title.length > 0 ? content.title : 'T3 Code';
  const body: string = content.body;
  const id: number = content.notificationId !== undefined ? content.notificationId : (Date.now() % 100000000);
  const agent: WantAgent | null = await buildOpenAppWantAgent();
  // API12 NotificationRequest has no visibility field; SERVICE_INFORMATION slot
  // is the lock-screen-capable channel for agent-activity style alerts.
  const request: notificationManager.NotificationRequest = {
    id: id,
    notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
    content: {
      notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
      normal: {
        title: title,
        text: body,
      },
    },
  };
  if (agent !== null) {
    request.wantAgent = agent;
  }
  try {
    await notificationManager.publish(request);
    hilog.info(DOMAIN, TAG, 'published local notification id=%{public}d', id);
    return true;
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    hilog.warn(DOMAIN, TAG, 'publish failed code=%{public}d', code);
    return false;
  }
}

/** Parses receiveMessage DEFAULT payload data JSON for title/body. */
export function localPushContentFromReceiveData(raw: string): LocalPushContent | null {
  if (raw.length === 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    const root: Record<string, Object> = parsed as Record<string, Object>;
    const notificationRaw: Object | undefined = root['notification'];
    if (notificationRaw !== undefined && notificationRaw !== null) {
      const notification: Record<string, Object> = notificationRaw as Record<string, Object>;
      const titleVal: Object | undefined = notification['title'];
      const bodyVal: Object | undefined = notification['body'];
      const title: string = typeof titleVal === 'string' ? titleVal : 'T3 Code';
      const body: string = typeof bodyVal === 'string' ? bodyVal : '';
      if (title.length > 0 || body.length > 0) {
        return { title: title, body: body };
      }
    }
    const titleDirect: Object | undefined = root['title'];
    const bodyDirect: Object | undefined = root['body'];
    if (typeof titleDirect === 'string' || typeof bodyDirect === 'string') {
      return {
        title: typeof titleDirect === 'string' ? titleDirect : 'T3 Code',
        body: typeof bodyDirect === 'string' ? bodyDirect : '',
      };
    }
  } catch (_err) {
  }
  return null;
}
