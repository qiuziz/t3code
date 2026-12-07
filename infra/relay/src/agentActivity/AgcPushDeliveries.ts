import { and, eq } from "drizzle-orm";
import type { RelayAgentActivityState, RelayDeliveryResult } from "@t3tools/contracts/relay";
import { RelayAgentAwarenessPreferences } from "@t3tools/contracts/relay";
import * as Context from "effect/Context";
import * as DateTime from "effect/DateTime";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import * as Option from "effect/Option";
import * as Schema from "effect/Schema";

import * as RelayConfiguration from "../Config.ts";
import * as RelayDb from "../db.ts";
import { relayMobileDevices } from "../persistence/schema.ts";
import * as EnvironmentLinks from "../environments/EnvironmentLinks.ts";
import * as AgentActivityRows from "./AgentActivityRows.ts";
import * as AgcPushClient from "./AgcPushClient.ts";
import { androidAlertForState } from "./FcmDeliveries.ts";
import { makeAggregateState } from "./agentActivityAggregate.ts";
import { isExpiredAgentActivityState } from "./agentActivityPayloads.ts";
import { androidActivityData, androidRecipientData, fitFcmData } from "./fcmPayloads.ts";
import * as LiveActivities from "./LiveActivities.ts";

const decodePreferences = Schema.decodeUnknownOption(
  Schema.fromJsonString(RelayAgentAwarenessPreferences),
);

export class AgcPushDeliveryError extends Schema.TaggedError<AgcPushDeliveryError>()(
  "AgcPushDeliveryError",
  {
    operation: Schema.Literals(["send", "invalidate-token"]),
    cause: Schema.Defect(),
  },
) {
  override get message() {
    return `Failed to ${this.operation} HarmonyOS notification delivery.`;
  }
}

export class AgcPushDeliveries extends Context.Service<
  AgcPushDeliveries,
  {
    readonly sendForTarget: (input: {
      readonly target: LiveActivities.TargetRow;
      readonly state: RelayAgentActivityState | null;
      readonly replay?: boolean;
    }) => Effect.Effect<
      RelayDeliveryResult | null,
      AgcPushDeliveryError | AgcPushClient.AgcPushClientError
    >;
  }
>()("t3code-relay/agentActivity/AgcPushDeliveries") {}

const make = Effect.gen(function* () {
  const config = yield* RelayConfiguration.RelayConfiguration;
  const client = yield* AgcPushClient.AgcPushClient;
  const devices = yield* LiveActivities.LiveActivities;
  const rows = yield* AgentActivityRows.AgentActivityRows;
  const links = yield* EnvironmentLinks.EnvironmentLinks;
  const db = yield* RelayDb.RelayDb;

  return AgcPushDeliveries.of({
    sendForTarget: Effect.fn("relay.agc_push.send_for_target")(function* (input) {
      if (input.target.platform !== "harmonyos" || !input.target.push_token) return null;
      if (!config.agcPushServiceAccount || !config.agcPushProjectId) {
        yield* Effect.logWarning("HarmonyOS notifications are not configured for this relay");
        return {
          deviceId: input.target.device_id,
          kind: "push_notification",
          ok: false,
          apnsStatus: null,
          apnsReason: null,
          apnsId: null,
        };
      }

      const now = yield* DateTime.now;
      const preferences = decodePreferences(input.target.preferences_json);
      if (Option.isNone(preferences)) return null;

      const states = preferences.value.liveActivitiesEnabled
        ? yield* rows.listForUser({ userId: input.target.user_id })
        : [];
      const aggregate = makeAggregateState({
        activeStates: states,
        terminalState: null,
        nowMs: now.epochMilliseconds,
      });

      let alert: ReturnType<typeof androidAlertForState> = null;
      if (input.state && preferences.value.notificationsEnabled) {
        const state = yield* rows.getForUserThread({
          userId: input.target.user_id,
          environmentId: input.state.environmentId,
          threadId: input.state.threadId,
        });
        if (
          state &&
          state.phase === input.state.phase &&
          state.updatedAt === input.state.updatedAt &&
          !isExpiredAgentActivityState(state, now.epochMilliseconds)
        ) {
          const link = yield* links.getForUser({
            userId: input.target.user_id,
            environmentId: input.state.environmentId,
          });
          const deliveryUsers = link
            ? yield* links.listDeliveryUsersForEnvironment({
                environmentId: input.state.environmentId,
                environmentPublicKey: link.environmentPublicKey,
              })
            : [];
          const deliveryUser = deliveryUsers.find((user) => user.userId === input.target.user_id);
          if (deliveryUser?.notificationsEnabled) {
            alert = androidAlertForState(state, preferences.value, now.epochMilliseconds);
          }
        }
      }

      const displayedAggregate = preferences.value.liveActivitiesEnabled ? aggregate : null;
      const data = fitFcmData({
        t3_kind: "agent_activity",
        ...androidRecipientData(
          input.target.user_id,
          input.target.device_id,
          input.target.app_version,
        ),
        updated_at: String(now.epochMilliseconds),
        ...androidActivityData(displayedAggregate),
        ...(alert ?? {}),
      });

      const result = yield* client.send({
        token: input.target.push_token,
        title: alert?.alert_title ?? null,
        body: alert?.alert_body ?? null,
        alert: alert !== null,
        data,
      });

      if (result.unregistered) {
        yield* db
          .update(relayMobileDevices)
          .set({ pushToken: null })
          .where(
            and(
              eq(relayMobileDevices.userId, input.target.user_id),
              eq(relayMobileDevices.deviceId, input.target.device_id),
              eq(relayMobileDevices.pushToken, input.target.push_token),
            ),
          )
          .pipe(
            Effect.mapError(
              (cause) => new AgcPushDeliveryError({ operation: "invalidate-token", cause }),
            ),
          );
      } else {
        const active = (displayedAggregate?.activeCount ?? 0) > 0;
        yield* devices.markDelivery({
          userId: input.target.user_id,
          deviceId: input.target.device_id,
          kind: active ? "live_activity_update" : "live_activity_end",
          aggregate: preferences.value.liveActivitiesEnabled ? aggregate : null,
          deliveredAt: DateTime.formatIso(now),
        });
      }

      return {
        deviceId: input.target.device_id,
        kind: "push_notification",
        ok: !result.unregistered,
        apnsStatus: null,
        apnsReason: result.unregistered ? "Unregistered" : null,
        apnsId: null,
      };
    }),
  });
});

export const layer = Layer.effect(AgcPushDeliveries, make);
