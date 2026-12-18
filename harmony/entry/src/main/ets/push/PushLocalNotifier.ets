/**
 * Publishes a local SERVICE_INFORMATION notification with PUBLIC lock-screen
 * visibility and a WantAgent that opens EntryAbility. Used when Push Kit
 * delivers a message to receiveMessage (or for QA smoke) so lock-screen
 * plaintext + tap-to-open do not depend on AGC self-classification rights.
 *
 * Ensures the SERVICE_INFORMATION slot exists before publish so the system
 * notification category is classified (foreground shade / lock screen).
 */
import { notificationManager } from '@kit.NotificationKit';
import { wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { NotificationRoute, notificationRouteFromFields, remoteNotificationId } from './NotificationRoute';
import { agentAlertPreferenceKey } from './NotificationPresentation';

const DOMAIN: number = 0x3200;
const TAG: string = 'PushLocalNotifier';
const BUNDLE_NAME: string = 'com.qiuz.t3code.mobile';
const ABILITY_NAME: string = 'EntryAbility';
const TITLE_MAX: number = 120;
const BODY_MAX: number = 608;

let serviceSlotReady: boolean = false;

export interface LocalPushContent {
  title: string;
  body: string;
  notificationId?: number;
  /** Optional thread id for tap-to-open deep link via Want parameters. */
  threadId?: string;
  environmentId?: string;
  eventId?: string;
  preferenceKey?: string;
}

function clipText(text: string, maxChars: number): string {
  if (text.length <= maxChars) {
    return text;
  }
  if (maxChars <= 1) {
    return text.substring(0, maxChars);
  }
  return `${text.substring(0, maxChars - 1)}…`;
}

/**
 * Creates the SERVICE_INFORMATION slot once. Mirrors Android's high-importance
 * agent channel so completion alerts are not dropped into a silent default.
 */
export async function ensureServiceInformationSlot(): Promise<void> {
  if (serviceSlotReady) {
    return;
  }
  try {
    await notificationManager.addSlot(notificationManager.SlotType.SERVICE_INFORMATION);
    serviceSlotReady = true;
    hilog.info(DOMAIN, TAG, 'SERVICE_INFORMATION slot ready');
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    // Slot may already exist; still mark ready so publish proceeds.
    serviceSlotReady = true;
    hilog.warn(DOMAIN, TAG, 'addSlot SERVICE_INFORMATION code=%{public}d', code);
  }
}

async function buildOpenAppWantAgent(content: LocalPushContent): Promise<WantAgent | null> {
  try {
    const parameters: Record<string, Object> = {};
    parameters['t3_from_notification'] = true as Object;
    if (content.threadId !== undefined && content.threadId.length > 0) {
      parameters['t3_thread_id'] = content.threadId as Object;
    }
    if (content.environmentId !== undefined && content.environmentId.length > 0) {
      parameters['t3_environment_id'] = content.environmentId as Object;
    }
    if (content.eventId !== undefined && content.eventId.length > 0) {
      parameters['t3_event_id'] = content.eventId as Object;
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [
        {
          deviceId: '',
          bundleName: BUNDLE_NAME,
          abilityName: ABILITY_NAME,
          action: '',
          entities: [],
          uri: '',
          parameters: parameters,
        },
      ],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: content.notificationId ?? (Date.now() % 100000),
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
  const title: string = clipText(content.title.length > 0 ? content.title : 'T3 Code', TITLE_MAX);
  const body: string = clipText(content.body, BODY_MAX);
  const id: number = content.notificationId !== undefined ? content.notificationId : (Date.now() % 100000000);
  await ensureServiceInformationSlot();
  const agent: WantAgent | null = await buildOpenAppWantAgent(content);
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

/** Parses receiveMessage DEFAULT payload data JSON for title/body/threadId. */
export function localPushContentFromReceiveData(raw: string): LocalPushContent | null {
  if (raw.length === 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    const root: Record<string, Object> = parsed as Record<string, Object>;
    let title: string = '';
    let body: string = '';
    const notificationRaw: Object | undefined = root['notification'];
    if (notificationRaw !== undefined && notificationRaw !== null) {
      const notification: Record<string, Object> = notificationRaw as Record<string, Object>;
      const titleVal: Object | undefined = notification['title'];
      const bodyVal: Object | undefined = notification['body'];
      title = typeof titleVal === 'string' ? titleVal : '';
      body = typeof bodyVal === 'string' ? bodyVal : '';
    }
    const titleDirect: Object | undefined = root['title'];
    const bodyDirect: Object | undefined = root['body'];
    if (typeof titleDirect === 'string') {
      title = titleDirect;
    }
    if (typeof bodyDirect === 'string') {
      body = bodyDirect;
    }
    const alertTitle: Object | undefined = root['alert_title'];
    const alertBody: Object | undefined = root['alert_body'];
    if (typeof alertTitle === 'string' && alertTitle.length > 0) {
      title = alertTitle;
    }
    if (typeof alertBody === 'string' && alertBody.length > 0) {
      body = alertBody;
    }
    const route: NotificationRoute | null = notificationRouteFromFields(root);
    if (title.length > 0 || body.length > 0) {
      const content: LocalPushContent = {
        title: title.length > 0 ? title : 'T3 Code',
        body: body,
      };
      const preferenceKey: string = agentAlertPreferenceKey(root, route);
      if (preferenceKey.length > 0) {
        content.preferenceKey = preferenceKey;
      }
      if (route !== null) {
        content.threadId = route.threadId;
        content.environmentId = route.environmentId;
        content.eventId = route.eventId;
        content.notificationId = remoteNotificationId(route);
      }
      return content;
    }
  } catch (_err) {
  }
  return null;
}
