import {
  ServerNpmReleaseError,
  ServerNpmReleaseInput,
  type ServerNpmRelease,
} from "@t3tools/contracts/server";
import {
  cliReleaseChannelOf,
  cliReleaseIndexPageUrl,
  cliReleaseMetadataAssetUrl,
  newestCliReleaseVersion,
  npmReleaseDatabaseMigration,
} from "@t3tools/shared/cliRelease";
import * as Cache from "effect/Cache";
import * as Context from "effect/Context";
import * as Duration from "effect/Duration";
import * as Effect from "effect/Effect";
import * as Exit from "effect/Exit";
import * as Layer from "effect/Layer";
import * as Option from "effect/Option";
import * as Schema from "effect/Schema";
import * as Semaphore from "effect/Semaphore";
import * as HttpClient from "effect/http/HttpClient";

const Version = Schema.String.check(Schema.isPattern(/^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$/));
const Manifest = Schema.Struct({ version: Version, t3code: Schema.optionalKey(Schema.Unknown) });
const ReleaseIndex = Schema.Array(
  Schema.Struct({ tag_name: Schema.String, draft: Schema.optional(Schema.Boolean) }),
);
const decodeManifest = Schema.decodeUnknownOption(Schema.fromJsonString(Manifest));
const decodeReleaseIndex = Schema.decodeUnknownOption(Schema.fromJsonString(ReleaseIndex));
const decodeInput = Schema.decodeUnknownEffect(ServerNpmReleaseInput);
const RELEASE_INDEX_MAX_PAGES = 10;
const RELEASE_LOOKUP_TIMEOUT = Duration.seconds(15);

export class NpmRelease extends Context.Service<
  NpmRelease,
  {
    readonly get: (
      input: ServerNpmReleaseInput,
    ) => Effect.Effect<ServerNpmRelease | null, ServerNpmReleaseError>;
  }
>()("t3/cloud/npmRelease") {}

export const make = Effect.fn("NpmRelease.make")(function* () {
  const http = yield* HttpClient.HttpClient;
  const requestText = Effect.fn("NpmRelease.requestText")(function* (url: string, accept: string) {
    const response = yield* http.get(url, { accept }).pipe(
      Effect.timeout(RELEASE_LOOKUP_TIMEOUT),
      Effect.mapError(
        () =>
          // oxlint-disable-next-line t3code/require-error-cause -- RPC wire error with no cause field; the transport failure is not relayed to clients
          new ServerNpmReleaseError({ reason: "Could not reach the Fork GitHub release source." }),
      ),
    );
    if (response.status === 404) return null;
    if (response.status < 200 || response.status >= 300) {
      return yield* new ServerNpmReleaseError({
        reason: "The Fork GitHub release source returned an error.",
      });
    }
    return yield* response.text.pipe(
      Effect.mapError(
        () =>
          // oxlint-disable-next-line t3code/require-error-cause -- RPC wire error with no cause field; the response body may quote private data
          new ServerNpmReleaseError({ reason: "Could not read the Fork GitHub release response." }),
      ),
      Effect.timeout(RELEASE_LOOKUP_TIMEOUT),
      Effect.catchTags({
        TimeoutError: () =>
          Effect.fail(
            new ServerNpmReleaseError({ reason: "The Fork GitHub release lookup timed out." }),
          ),
      }),
    );
  });
  const releaseFromMetadata = Effect.fn("NpmRelease.releaseFromMetadata")(function* (input: {
    readonly url: string;
    readonly expectedVersion?: string;
    readonly expectedChannel?: "stable" | "nightly" | "preview";
    readonly missingVersion?: string;
  }) {
    const json = yield* requestText(input.url, "application/octet-stream");
    if (json === null) {
      return input.missingVersion === undefined ? null : { version: input.missingVersion };
    }
    const manifest = Option.getOrUndefined(decodeManifest(json));
    if (
      manifest === undefined ||
      (input.expectedVersion !== undefined && manifest.version !== input.expectedVersion) ||
      (input.expectedChannel !== undefined &&
        cliReleaseChannelOf(manifest.version) !== input.expectedChannel)
    ) {
      return yield* new ServerNpmReleaseError({
        reason: "The Fork GitHub release has invalid metadata.",
      });
    }
    const databaseMigration = npmReleaseDatabaseMigration(manifest);
    return {
      version: manifest.version,
      ...(databaseMigration === undefined ? {} : { databaseMigration }),
    };
  });
  const newestNightlyVersion = Effect.fn("NpmRelease.newestNightlyVersion")(function* () {
    for (let page = 1; page <= RELEASE_INDEX_MAX_PAGES; page += 1) {
      const json = yield* requestText(cliReleaseIndexPageUrl(page), "application/vnd.github+json");
      if (json === null) return null;
      const releases = Option.getOrUndefined(decodeReleaseIndex(json));
      if (releases === undefined) {
        return yield* new ServerNpmReleaseError({
          reason: "The Fork GitHub release index had an unexpected shape.",
        });
      }
      const version = newestCliReleaseVersion(releases, "nightly");
      if (version !== undefined) return version;
      if (releases.length === 0) break;
    }
    return null;
  });
  // One nightly lookup pages through the whole GitHub release index, so a burst of specs
  // must not fan out into many index requests against the API rate limit.
  const releasePermits = yield* Semaphore.make(2);
  const cache = yield* Cache.makeWith(
    Effect.fn("NpmRelease.lookup")(function* (spec: string) {
      return yield* releasePermits.withPermits(1)(
        Effect.gen(function* () {
          if (spec === "latest") {
            return yield* releaseFromMetadata({
              url: cliReleaseMetadataAssetUrl("latest"),
              expectedChannel: "stable",
            });
          }
          if (spec === "nightly") {
            const version = yield* newestNightlyVersion();
            return version === null
              ? null
              : yield* releaseFromMetadata({
                  url: cliReleaseMetadataAssetUrl(version),
                  expectedVersion: version,
                  expectedChannel: "nightly",
                  // Older releases may predate this metadata asset; channel switching remains blocked
                  // until a release publishes its migration head.
                  missingVersion: version,
                });
          }
          return yield* releaseFromMetadata({
            url: cliReleaseMetadataAssetUrl(spec),
            expectedVersion: spec,
          });
        }),
      );
    }),
    {
      capacity: 32,
      // A failed lookup must not be cached, or a transient GitHub outage would keep
      // answering with the failure until the entry expires.
      timeToLive: (exit) => (Exit.isSuccess(exit) ? Duration.minutes(1) : Duration.zero),
    },
  );
  return NpmRelease.of({
    get: Effect.fn("NpmRelease.get")(function* (input) {
      const { spec } = yield* decodeInput(input).pipe(
        Effect.mapError(
          // oxlint-disable-next-line t3code/require-error-cause -- RPC wire error with no cause field; the reason already names the invalid input
          () => new ServerNpmReleaseError({ reason: "Invalid release version or track." }),
        ),
      );
      return yield* Cache.get(cache, spec);
    }),
  });
});

export const layer = Layer.effect(NpmRelease, make());
