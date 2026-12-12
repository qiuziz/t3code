/**
 * HarmonyOS Live Activity mapping (13.3).
 *
 * Commercial Huawei LiveViewKit lock-screen capsules require an enterprise
 * LiveView entitlement. This bridge maps active background agent runs onto
 * HarmonyOS native ongoing SERVICE_INFORMATION status notifications with
 * tap-to-open WantAgent deep-linking, and auto-dismisses when turns settle.
 */
import { notificationManager } from '@kit.NotificationKit';
import { wantAgent, WantAgent } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { allowsLiveActivity } from './NotificationPreferences';

const DOMAIN: number = 0x3200;
const TAG: string = 'LiveActivityBridge';
const LIVE_ACTIVITY_ID: number = 9301;
const BUNDLE_NAME: string = 'com.qiuz.t3code.mobile';
const ABILITY_NAME: string = 'EntryAbility';

let activeThreadId: string = '';

async function buildThreadWantAgent(threadId: string, environmentId: string): Promise<WantAgent | undefined> {
  try {
    const info: wantAgent.WantAgentInfo = {
      wants: [{
        bundleName: BUNDLE_NAME,
        abilityName: ABILITY_NAME,
        parameters: {
          threadId: threadId,
          environmentId: environmentId,
          source: 'live_activity',
        },
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: LIVE_ACTIVITY_ID,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
    };
    return await wantAgent.getWantAgent(info);
  } catch (_err) {
    return undefined;
  }
}

export async function updateLiveAgentActivity(
  threadId: string,
  environmentId: string,
  threadTitle: string,
  statusDetail: string,
): Promise<void> {
  if (!allowsLiveActivity() || threadId.length === 0) {
    return;
  }
  activeThreadId = threadId;
  const agent: WantAgent | undefined = await buildThreadWantAgent(threadId, environmentId);
  const title: string = threadTitle.trim().length > 0 ? threadTitle.trim() : 'T3 Code Agent';
  const detail: string = statusDetail.trim().length > 0 ? statusDetail.trim() : 'Working in background…';
  try {
    const request: notificationManager.NotificationRequest = {
      id: LIVE_ACTIVITY_ID,
      isOngoing: true,
      isUnremovable: false,
      tapDismissed: false,
      wantAgent: agent,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: `Working · ${title}`,
          text: detail,
        },
      },
    };
    await notificationManager.publish(request);
  } catch (err) {
    hilog.warn(DOMAIN, TAG, 'live activity publish skipped: %{public}s', String(err));
  }
}

export async function clearLiveAgentActivity(threadId?: string): Promise<void> {
  if (threadId !== undefined && threadId.length > 0 && activeThreadId.length > 0 && activeThreadId !== threadId) {
    return;
  }
  activeThreadId = '';
  try {
    await notificationManager.cancel(LIVE_ACTIVITY_ID);
  } catch (_err) {
    // Notification may already be dismissed.
  }
}
