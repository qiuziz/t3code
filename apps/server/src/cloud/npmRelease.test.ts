import * as NodeServices from "@effect/platform-node/NodeServices";
import { expect, it } from "@effect/vitest";
import { ServerNpmReleaseError } from "@t3tools/contracts";
import { cliReleaseIndexPageUrl, cliReleaseMetadataAssetUrl } from "@t3tools/shared/cliRelease";
import * as Effect from "effect/Effect";
import * as TestClock from "effect/testing/TestClock";
import { HttpClient, HttpClientResponse } from "effect/http";

import * as NpmRelease from "./npmRelease.ts";

const version = "0.1.5-nightly.20261030.1";
const metadata = (releaseVersion: string) =>
  JSON.stringify({ version: releaseVersion, t3code: { databaseMigration: 42 } });

const makeService = Effect.fnUntraced(function* (http: HttpClient.HttpClient) {
  return yield* NpmRelease.make().pipe(Effect.provideService(HttpClient.HttpClient, http));
}, Effect.provide(NodeServices.layer));

const jsonResponse = (request: Parameters<typeof HttpClientResponse.fromWeb>[0], body: unknown) =>
  Effect.succeed(HttpClientResponse.fromWeb(request, Response.json(body)));

it.effect("reads and caches the latest stable release from the Fork metadata asset", () =>
  Effect.gen(function* () {
    const urls: string[] = [];
    const service = yield* makeService(
      HttpClient.make((request) => {
        urls.push(request.url);
        return jsonResponse(request, {
          version: "0.1.15-6",
          t3code: { databaseMigration: 135 },
        });
      }),
    );

    const expected = { version: "0.1.15-6", databaseMigration: 135 };
    expect(yield* service.get({ spec: "latest" })).toEqual(expected);
    expect(yield* service.get({ spec: "latest" })).toEqual(expected);
    expect(urls).toEqual([cliReleaseMetadataAssetUrl("latest")]);
    yield* TestClock.adjust("1 minute");
    expect(yield* service.get({ spec: "latest" })).toEqual(expected);
    expect(urls).toEqual([
      cliReleaseMetadataAssetUrl("latest"),
      cliReleaseMetadataAssetUrl("latest"),
    ]);
  }),
);

it.effect("finds the newest Fork nightly and reads its migration metadata", () =>
  Effect.gen(function* () {
    const requested: string[] = [];
    const service = yield* makeService(
      HttpClient.make((request) => {
        requested.push(request.url);
        if (request.url === cliReleaseIndexPageUrl(1)) {
          return jsonResponse(request, [
            { tag_name: "v1.2.4-preview.20261030.2" },
            { tag_name: "v1.2.3" },
          ]);
        }
        if (request.url === cliReleaseIndexPageUrl(2)) {
          return jsonResponse(request, [{ tag_name: `v${version}` }]);
        }
        return jsonResponse(request, {
          version,
          t3code: { databaseMigration: 42 },
        });
      }),
    );

    expect(yield* service.get({ spec: "nightly" })).toEqual({
      version,
      databaseMigration: 42,
    });
    expect(requested).toEqual([
      cliReleaseIndexPageUrl(1),
      cliReleaseIndexPageUrl(2),
      cliReleaseMetadataAssetUrl(version),
    ]);
  }),
);

it.effect("returns no release when the Fork has no matching asset", () =>
  Effect.gen(function* () {
    const service = yield* makeService(
      HttpClient.make((request) =>
        Effect.succeed(HttpClientResponse.fromWeb(request, new Response("", { status: 404 }))),
      ),
    );
    expect(yield* service.get({ spec: "1.2.3" })).toBeNull();
  }),
);

it.effect("rejects invalid metadata and release specs without exposing response bodies", () =>
  Effect.gen(function* () {
    let requests = 0;
    const service = yield* makeService(
      HttpClient.make((request) => {
        requests += 1;
        return jsonResponse(request, {
          version,
          t3code: { databaseMigration: "sensitive" },
          detail: "private response body",
        });
      }),
    );

    const invalidMetadata = yield* service.get({ spec: "latest" }).pipe(Effect.flip);
    expect(invalidMetadata).toBeInstanceOf(ServerNpmReleaseError);
    expect(invalidMetadata.message).not.toContain("private response body");
    const beforeInvalidSpec = requests;
    const invalidSpec = yield* service
      .get({ spec: "--registry=https://example.com" })
      .pipe(Effect.flip);
    expect(invalidSpec).toBeInstanceOf(ServerNpmReleaseError);
    expect(requests).toBe(beforeInvalidSpec);
  }),
);

it.effect("preserves the requested version when an older nightly has no metadata asset", () =>
  Effect.gen(function* () {
    const service = yield* makeService(
      HttpClient.make((request) => {
        if (request.url === cliReleaseIndexPageUrl(1)) {
          return jsonResponse(request, [{ tag_name: `v${version}` }]);
        }
        return Effect.succeed(
          HttpClientResponse.fromWeb(request, new Response("", { status: 404 })),
        );
      }),
    );
    expect(yield* service.get({ spec: "nightly" })).toEqual({ version });
  }),
);
