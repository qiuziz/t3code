import { assert, it } from "@effect/vitest";
import * as Effect from "effect/Effect";
import * as Stream from "effect/Stream";

import { sendingTelemetryTier } from "@t3tools/contracts/server";

import * as AnalyticsService from "./AnalyticsService.ts";

// This fork never reports analytics, so the layer must stay inert whatever the environment,
// settings, or managed policy say.
it.effect("records nothing, reports no owners, and flushes without sending", () =>
  Effect.gen(function* () {
    const analytics = yield* AnalyticsService.AnalyticsService;

    assert.isFalse(yield* analytics.record("thread.created", { threadId: "thread-1" }));
    assert.isFalse(yield* analytics.record("install.owner_observed"));
    assert.isFalse(
      yield* analytics.recordError({
        runtime: "server",
        source: "defect",
        errorTag: "TypeError",
      }),
    );
    yield* analytics.recordOwners([{ source: "connect", ownerId: "owner-1" }], "server");
    yield* analytics.watchOwners([{ source: "connect", ownerId: "owner-1" }], "client");
    yield* analytics.flush;
  }).pipe(Effect.provide(AnalyticsService.layer)),
);

it.effect("reports the tier as off and ignores a tier choice", () =>
  Effect.gen(function* () {
    const analytics = yield* AnalyticsService.AnalyticsService;

    const status = yield* analytics.status;
    assert.equal(status.effectiveTier, "off");
    assert.equal(status.configuredTier, "off");
    assert.equal(sendingTelemetryTier(status), "off");

    // A choice is ignored: this build never sends telemetry and saves nothing.
    const chosen = yield* analytics.setTier({ tier: "full", raise: true });
    assert.equal(chosen.effectiveTier, "off");
    assert.equal(chosen.configuredTier, "off");
    assert.equal((yield* analytics.status).effectiveTier, "off");
  }).pipe(Effect.provide(AnalyticsService.layer)),
);

it.effect("emits the telemetry status once and then ends", () =>
  Effect.gen(function* () {
    const analytics = yield* AnalyticsService.AnalyticsService;

    const statuses = yield* analytics.statusChanges.pipe(Stream.runCollect);
    assert.lengthOf(statuses, 1);
    assert.equal(statuses[0]?.effectiveTier, "off");
  }).pipe(Effect.provide(AnalyticsService.layer)),
);
