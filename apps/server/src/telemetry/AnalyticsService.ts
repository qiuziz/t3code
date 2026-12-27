// This fork ships without telemetry. The service keeps the upstream v0.1.18 shape so call sites
// and layers need no changes, but every member is an unconditional no-op: no event is buffered,
// no tier choice is saved, and no request is ever sent to PostHog or any other ingest endpoint.
// The reported status is always `off`, so nothing that watches the tier ever starts sending.
import {
  type ServerSetTelemetryTierInput,
  type ServerTelemetryStatus,
  type TelemetryLockedError,
} from "@t3tools/contracts/server";
import type { ServerSettingsError } from "@t3tools/contracts/settings";
import * as Context from "effect/Context";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import type * as Scope from "effect/Scope";
import * as Stream from "effect/Stream";

import type { TelemetryOwner } from "./Identify.ts";

/**
 * An automatic error report: closed codes and app frames, never a message or a stack. Callers
 * take the frames from the stack with `extractAppStackFrames`.
 */
export interface AnalyticsErrorReport {
  readonly runtime: "server" | "web" | "desktop";
  readonly source: string;
  readonly errorTag: string;
  readonly appFrames?: ReadonlyArray<string> | undefined;
  readonly provider?: string | undefined;
  readonly rawModel?: string | undefined;
}

/** The only status this build reports: telemetry is off and nothing is locked. */
const DISABLED_STATUS: ServerTelemetryStatus = {
  effectiveTier: "off",
  configuredTier: "off",
};

export class AnalyticsService extends Context.Service<
  AnalyticsService,
  {
    /** This host's tier and any lock or pause. Always `off` here: nothing ever leaves the host. */
    readonly status: Effect.Effect<ServerTelemetryStatus>;
    /** Emits the status now and after each change. The status never changes, so it emits once. */
    readonly statusChanges: Stream.Stream<ServerTelemetryStatus>;

    /** Always false: the event was not queued because telemetry is disabled in this build. */
    readonly record: (
      event: string,
      properties?: Readonly<Record<string, unknown>>,
    ) => Effect.Effect<boolean>;

    /** Always false: an error report is never queued in this build. */
    readonly recordError: (report: AnalyticsErrorReport) => Effect.Effect<boolean>;

    /**
     * Ignores the choice: this build has no telemetry to turn on, so nothing is saved and the
     * reported status stays `off`.
     */
    readonly setTier: (
      input: ServerSetTelemetryTierInput,
    ) => Effect.Effect<ServerTelemetryStatus, TelemetryLockedError | ServerSettingsError>;

    readonly flush: Effect.Effect<void>;

    /** Always a no-op: owner ids are never collected or reported. */
    readonly recordOwners: (
      owners: ReadonlyArray<TelemetryOwner>,
      observedBy: "server" | "client",
    ) => Effect.Effect<void>;

    /** Always a no-op: owner ids are never collected or reported. */
    readonly watchOwners: (
      owners: ReadonlyArray<TelemetryOwner>,
      observedBy: "server" | "client",
    ) => Effect.Effect<void, never, Scope.Scope>;
  }
>()("t3/telemetry/AnalyticsService") {}

/** @public */
export const make = Effect.sync(() =>
  AnalyticsService.of({
    status: Effect.succeed(DISABLED_STATUS),
    statusChanges: Stream.make(DISABLED_STATUS),
    record: Effect.fn("AnalyticsService.record")(() => Effect.succeed(false)),
    recordError: Effect.fn("AnalyticsService.recordError")(() => Effect.succeed(false)),
    setTier: Effect.fn("AnalyticsService.setTier")(() => Effect.succeed(DISABLED_STATUS)),
    flush: Effect.void,
    recordOwners: Effect.fn("AnalyticsService.recordOwners")(() => Effect.void),
    watchOwners: Effect.fn("AnalyticsService.watchOwners")(() => Effect.void),
  }),
);

export const layer = Layer.effect(AnalyticsService, make);
