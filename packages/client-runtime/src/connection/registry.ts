import { routineSpan } from "@t3tools/shared/routineSpan";
import { msg } from "gt-i18n";
import { translatableDetail } from "../errors/translatable.ts";
import { EnvironmentId } from "@t3tools/contracts/baseSchemas";
import * as Context from "effect/Context";
import * as Effect from "effect/Effect";
import * as Equal from "effect/Equal";
import * as Exit from "effect/Exit";
import * as Layer from "effect/Layer";
import * as Option from "effect/Option";
import * as Ref from "effect/Ref";
import * as Schema from "effect/Schema";
import * as Scope from "effect/Scope";
import * as Semaphore from "effect/Semaphore";
import * as Stream from "effect/Stream";
import * as SubscriptionRef from "effect/SubscriptionRef";

import * as ClientCapabilities from "../platform/capabilities.ts";
import {
  type ConnectionCatalogEntry,
  type ConnectionCredential,
  type ConnectionProfile,
  type ConnectionRegistration,
  type ConnectionRoute,
  type PlatformConnectionRegistration,
  SshConnectionProfile,
  connectionRegistrationCatalogEntry,
} from "./catalog.ts";
import * as ConnectionCredentialStore from "./credentialStore.ts";
import * as ConnectionProfileStore from "./profileStore.ts";
import * as Connectivity from "./connectivity.ts";
import type {
  ConnectionAttemptError,
  ConnectionTarget,
  NetworkStatus,
  PersistedConnectionTarget,
  SupervisorConnectionState,
} from "./model.ts";
import { ConnectionBlockedError } from "./model.ts";
import * as Persistence from "../platform/persistence.ts";
import * as EnvironmentSupervisor from "./supervisor.ts";
import * as ConnectionDriver from "./driver.ts";
import * as ConnectionWakeups from "./wakeups.ts";
import {
  PullRequestRoutingPermissions,
  pullRequestRoutingConnectionKey,
} from "./pullRequestRoutingPermissions.ts";
import {
  connectionRouteId,
  connectionRoutes,
  credentialConnectionId,
  entryWithLabel,
  entryWithRoutes,
  findRouteToSameAddress,
  hasRelayRoute,
  hasSavedBearerRoute,
  isRelayLearnedRoute,
  mergeLearnedRoutes,
  routesAfterRemoving,
  routesAfterSignOut,
  routesWithLabel,
  upsertRoute,
  type ReportedEndpoint,
} from "./routes.ts";

const isSshConnectionProfile = Schema.is(SshConnectionProfile);

function unsupportedState(
  entry: ConnectionCatalogEntry,
): Pick<ConnectionCatalogEntry, "unsupportedReason" | "serverUpdateRequired"> {
  return {
    ...(entry.unsupportedReason === undefined
      ? {}
      : { unsupportedReason: entry.unsupportedReason }),
    ...(entry.serverUpdateRequired === true ? { serverUpdateRequired: true } : {}),
  };
}

export class EnvironmentNotRegisteredError extends Schema.TaggedError<EnvironmentNotRegisteredError>()(
  "EnvironmentNotRegisteredError",
  {
    environmentId: EnvironmentId,
  },
) {
  override get message(): string {
    return `Environment ${this.environmentId} is not registered.`;
  }
}

export class PlatformEnvironmentRemovalError extends Schema.TaggedError<PlatformEnvironmentRemovalError>()(
  "PlatformEnvironmentRemovalError",
  {
    environmentId: EnvironmentId,
  },
) {
  override get message(): string {
    return `Platform-managed environment ${this.environmentId} cannot be removed.`;
  }
}

interface RegistrationOptions {
  readonly knownAddressOnly?: boolean;
  readonly sshTunnelClaim?: string;
  readonly adopt?: number;
  readonly directPairing?: { readonly generation: number; readonly routeId: string };
}

export class EnvironmentRegistry extends Context.Service<
  EnvironmentRegistry,
  {
    readonly entries: SubscriptionRef.SubscriptionRef<
      ReadonlyMap<EnvironmentId, ConnectionCatalogEntry>
    >;
    readonly networkStatus: SubscriptionRef.SubscriptionRef<NetworkStatus>;
    readonly start: Effect.Effect<void>;
    /**
     * Succeeds with `false` and changes nothing for a platform-managed environment. `adopt` is the
     * `relayGeneration` of a T3 Connect listing: it skips an environment saved or removed here, or a
     * listing a later sign-out ended. `knownAddressOnly` fails like `assertKnownAddress`. Every
     * route takes the registration's label, the name its server reported.
     */
    readonly register: (
      registration: ConnectionRegistration,
      options?: RegistrationOptions,
    ) => Effect.Effect<boolean, Persistence.ConnectionPersistenceError | ConnectionBlockedError>;
    /**
     * Drops the T3 Connect routes of machines the account no longer lists. Their other routes and
     * their cached data stay, and one linked again is saved again. `adopt` works as in `register`.
     */
    readonly dropUnlisted: (
      listed: Pick<ReadonlySet<string>, "has">,
      options: { readonly adopt: number },
    ) => Effect.Effect<void>;
    /** Dropped machines whose data is still here, which a T3 Connect sign-out clears too. */
    readonly unlisted: Effect.Effect<
      ReadonlyArray<EnvironmentId>,
      Persistence.ConnectionPersistenceError
    >;
    /** Counts sign-out cleanups, each of which ends the T3 Connect listings before it. */
    readonly relayGeneration: Effect.Effect<number>;
    /**
     * Fails when the route would add a new address to a saved user environment. Pairing that does
     * not target an environment checks this, because the server reports its own environment id.
     */
    readonly assertKnownAddress: (
      route: ConnectionRoute,
    ) => Effect.Effect<void, ConnectionBlockedError>;
    readonly reconcilePlatform: (
      registrations: ReadonlyArray<PlatformConnectionRegistration>,
    ) => Effect.Effect<void>;
    readonly remove: (
      environmentId: EnvironmentId,
    ) => Effect.Effect<
      void,
      | Persistence.ConnectionPersistenceError
      | ConnectionAttemptError
      | EnvironmentNotRegisteredError
      | PlatformEnvironmentRemovalError
    >;
    /**
     * Removing an environment's last route removes the environment, the same as
     * `remove`.
     */
    readonly removeRoute: (
      environmentId: EnvironmentId,
      routeId: string,
    ) => Effect.Effect<
      void,
      | Persistence.ConnectionPersistenceError
      | ConnectionAttemptError
      | EnvironmentNotRegisteredError
      | PlatformEnvironmentRemovalError
    >;
    readonly reorderRoutes: (
      environmentId: EnvironmentId,
      routeIds: ReadonlyArray<string>,
    ) => Effect.Effect<
      void,
      | Persistence.ConnectionPersistenceError
      | EnvironmentNotRegisteredError
      | PlatformEnvironmentRemovalError
      | ConnectionBlockedError
    >;
    /** Applies the name a connected server reports for itself, without reconnecting. */
    readonly followServerLabel: (
      environmentId: EnvironmentId,
      label: string,
    ) => Effect.Effect<
      Option.Option<ConnectionCatalogEntry>,
      Persistence.ConnectionPersistenceError
    >;
    readonly removeRelayEnvironments: () => Effect.Effect<
      void,
      | Persistence.ConnectionPersistenceError
      | ConnectionAttemptError
      | PlatformEnvironmentRemovalError
    >;
    readonly retryNow: (environmentId: EnvironmentId) => Effect.Effect<void>;
    readonly setEnabled: (
      environmentId: EnvironmentId,
      enabled: boolean,
    ) => Effect.Effect<
      void,
      | EnvironmentNotRegisteredError
      | Persistence.ConnectionPersistenceError
      | ConnectionBlockedError
    >;
    readonly setPinned: (
      environmentId: EnvironmentId,
      pinned: boolean,
    ) => Effect.Effect<
      void,
      EnvironmentNotRegisteredError | Persistence.ConnectionPersistenceError
    >;
    readonly setCompatibility: (
      environmentId: EnvironmentId,
      error: ConnectionBlockedError | null,
    ) => Effect.Effect<void, Persistence.ConnectionPersistenceError>;
    readonly state: (
      environmentId: EnvironmentId,
    ) => Effect.Effect<SupervisorConnectionState, EnvironmentNotRegisteredError>;
    readonly stateChanges: (
      environmentId: EnvironmentId,
    ) => Stream.Stream<SupervisorConnectionState, EnvironmentNotRegisteredError>;
    readonly run: <A, E, R>(
      environmentId: EnvironmentId,
      effect: Effect.Effect<A, E, R>,
    ) => Effect.Effect<
      A,
      E | EnvironmentNotRegisteredError,
      Exclude<R, EnvironmentSupervisor.EnvironmentSupervisor>
    >;
    readonly runStream: <A, E, R>(
      environmentId: EnvironmentId,
      stream: Stream.Stream<A, E, R>,
    ) => Stream.Stream<
      A,
      E | EnvironmentNotRegisteredError,
      Exclude<R, EnvironmentSupervisor.EnvironmentSupervisor>
    >;
    readonly followStream: <A, E, R>(
      environmentId: EnvironmentId,
      stream: Stream.Stream<A, E, R>,
      options?: {
        readonly onRemoved?: Stream.Stream<
          A,
          E,
          Exclude<R, EnvironmentSupervisor.EnvironmentSupervisor>
        >;
      },
    ) => Stream.Stream<A, E, Exclude<R, EnvironmentSupervisor.EnvironmentSupervisor>>;
  }
>()("@t3tools/client-runtime/connection/registry/EnvironmentRegistry") {}

interface EnvironmentServiceScope {
  readonly entry: ConnectionCatalogEntry;
  readonly supervisor: EnvironmentSupervisor.EnvironmentSupervisor["Service"];
  readonly scope: Scope.Closeable;
}

/** @public */
export const make = Effect.gen(function* () {
  const registryScope = yield* Scope.Scope;
  const storage = yield* Persistence.ConnectionTargetStore;
  const registrations = yield* Persistence.ConnectionRegistrationStore;
  const cache = yield* Persistence.EnvironmentCacheStore;
  const ownedDataCleanup = yield* Persistence.EnvironmentOwnedDataCleanup;
  const profiles = yield* ConnectionProfileStore.ConnectionProfileStore;
  const credentials = yield* ConnectionCredentialStore.ConnectionCredentialStore;
  const pullRequestRoutingPermissions = yield* PullRequestRoutingPermissions;
  const connectivity = yield* Connectivity.Connectivity;
  const driver = yield* ConnectionDriver.ConnectionDriver;
  const wakeups = yield* ConnectionWakeups.ConnectionWakeups;
  const ssh = yield* ClientCapabilities.SshEnvironmentGateway;
  const persistedTargets = yield* storage.list;
  const disabledEnvironmentIds = new Set(yield* storage.listDisabled);
  const initialPinnedEnvironmentIds = new Set(yield* storage.listPinned);
  const initialLastConnectedRoutes = yield* storage.listLastConnectedRoutes;
  const loadRoute = Effect.fn("EnvironmentRegistry.loadRoute")(function* (
    target: ConnectionTarget,
  ) {
    const profile: Option.Option<ConnectionProfile> =
      target._tag === "BearerConnectionTarget" || target._tag === "SshConnectionTarget"
        ? yield* profiles.get(target.connectionId)
        : Option.none();
    return { target, profile } satisfies ConnectionRoute;
  });
  const loadEntry = Effect.fn("EnvironmentRegistry.loadCatalogEntry")(function* (
    targets: ReadonlyArray<ConnectionTarget>,
    saved: { readonly enabled: boolean; readonly pinned: boolean },
  ) {
    const loaded = yield* Effect.forEach(targets, loadRoute, { concurrency: "unbounded" });
    const seen = new Set<string>();
    const usable = loaded.filter((route) => {
      const id = connectionRouteId(route.target);
      if (seen.has(id)) return false;
      seen.add(id);
      return !(id.startsWith("learned:") && Option.isNone(route.profile));
    });
    const routes = usable.length > 0 ? usable : loaded.slice(0, 1);
    const first = routes[0]!;
    return entryWithRoutes(
      {
        target: first.target,
        profile: first.profile,
        enabled: saved.enabled,
        ...(saved.pinned ? { pinned: true } : {}),
      },
      routes,
    );
  });
  const persistedRoutesByEnvironment = new Map<EnvironmentId, Array<ConnectionTarget>>();
  for (const target of persistedTargets) {
    const routes = persistedRoutesByEnvironment.get(target.environmentId) ?? [];
    routes.push(target);
    persistedRoutesByEnvironment.set(target.environmentId, routes);
  }
  const initialEntries = new Map(
    yield* Effect.forEach(
      persistedRoutesByEnvironment,
      ([environmentId, targets]) =>
        loadEntry(targets, {
          enabled: !disabledEnvironmentIds.has(environmentId),
          pinned: initialPinnedEnvironmentIds.has(environmentId),
        }).pipe(Effect.map((entry) => [environmentId, entry] as const)),
      { concurrency: "unbounded" },
    ),
  );
  const entries =
    yield* SubscriptionRef.make<ReadonlyMap<EnvironmentId, ConnectionCatalogEntry>>(initialEntries);
  const networkStatus = yield* SubscriptionRef.make(yield* connectivity.status);
  const serviceScopes = yield* SubscriptionRef.make<
    ReadonlyMap<EnvironmentId, EnvironmentServiceScope>
  >(new Map());
  const platformEnvironmentIds = yield* Ref.make<ReadonlySet<EnvironmentId>>(new Set());
  const persistedEnvironmentIds = yield* Ref.make<ReadonlySet<EnvironmentId>>(
    new Set(persistedRoutesByEnvironment.keys()),
  );
  const pinnedEnvironmentIds = yield* Ref.make<ReadonlySet<EnvironmentId>>(
    initialPinnedEnvironmentIds,
  );
  const lastConnectedRoutes = yield* Ref.make<ReadonlyMap<EnvironmentId, string>>(
    initialLastConnectedRoutes,
  );
  interface LeaseLock {
    readonly semaphore: Semaphore.Semaphore;
    readonly users: number;
  }

  const leaseLocks = yield* Ref.make<ReadonlyMap<EnvironmentId, LeaseLock>>(new Map());
  const leaseLocksGuard = yield* Semaphore.make(1);
  const started = yield* Ref.make(false);

  const withLeaseLock = <A, E, R>(
    environmentId: EnvironmentId,
    effect: Effect.Effect<A, E, R>,
  ): Effect.Effect<A, E, R> =>
    Effect.acquireUseRelease(
      leaseLocksGuard.withPermits(1)(
        Effect.gen(function* () {
          const current = yield* Ref.get(leaseLocks);
          const existing = current.get(environmentId);
          if (existing !== undefined) {
            yield* Ref.set(
              leaseLocks,
              new Map(current).set(environmentId, {
                semaphore: existing.semaphore,
                users: existing.users + 1,
              }),
            );
            return existing.semaphore;
          }
          const semaphore = yield* Semaphore.make(1);
          yield* Ref.set(leaseLocks, new Map(current).set(environmentId, { semaphore, users: 1 }));
          return semaphore;
        }),
      ),
      (semaphore) => semaphore.withPermits(1)(effect),
      (semaphore) =>
        leaseLocksGuard.withPermits(1)(
          Ref.update(leaseLocks, (current) => {
            const existing = current.get(environmentId);
            if (existing === undefined || existing.semaphore !== semaphore) {
              return current;
            }
            const next = new Map(current);
            if (existing.users === 1) {
              next.delete(environmentId);
            } else {
              next.set(environmentId, {
                semaphore,
                users: existing.users - 1,
              });
            }
            return next;
          }),
        ),
    ).pipe(Effect.withSpan("EnvironmentRegistry.withLeaseLock", { attributes: routineSpan }));

  const getEntry = Effect.fn("EnvironmentRegistry.getEntry", { attributes: routineSpan })(
    function* (environmentId: EnvironmentId) {
      const entry = (yield* SubscriptionRef.get(entries)).get(environmentId);
      if (entry === undefined) {
        return yield* new EnvironmentNotRegisteredError({
          environmentId,
        });
      }
      return entry;
    },
  );

  const closeServiceScope = Effect.fn("EnvironmentRegistry.closeServiceScope")(function* (
    environmentId: EnvironmentId,
  ) {
    const current = yield* SubscriptionRef.get(serviceScopes);
    const lease = current.get(environmentId);
    if (lease === undefined) {
      return;
    }
    const next = new Map(current);
    next.delete(environmentId);
    yield* SubscriptionRef.set(serviceScopes, next);
    yield* Scope.close(lease.scope, Exit.void);
  });

  const rememberConnectedRoute = Effect.fn("EnvironmentRegistry.rememberConnectedRoute")(function* (
    environmentId: EnvironmentId,
    routeId: string,
  ) {
    if ((yield* Ref.get(platformEnvironmentIds)).has(environmentId)) return;
    if ((yield* Ref.get(lastConnectedRoutes)).get(environmentId) === routeId) return;
    yield* Ref.update(lastConnectedRoutes, (current) =>
      new Map(current).set(environmentId, routeId),
    );
    yield* registrations.setLastConnectedRoute(environmentId, routeId).pipe(
      Effect.catch((error) =>
        Effect.logWarning("Could not save the last connected route.", {
          environmentId,
          routeId,
          error,
        }),
      ),
    );
  });

  /** Unless it is one of the `kept` routes. */
  const forgetLastConnectedRoute = (
    environmentId: EnvironmentId,
    kept: ReadonlyArray<ConnectionRoute> = [],
  ) =>
    Ref.update(lastConnectedRoutes, (current) => {
      const remembered = current.get(environmentId);
      if (
        remembered === undefined ||
        kept.some((route) => connectionRouteId(route.target) === remembered)
      ) {
        return current;
      }
      const next = new Map(current);
      next.delete(environmentId);
      return next;
    });

  const createServiceScope = Effect.fn("EnvironmentRegistry.createServiceScope")(
    (entry: ConnectionCatalogEntry) =>
      Effect.uninterruptible(
        Effect.gen(function* () {
          const environmentId = entry.target.environmentId;
          const scope = yield* Scope.fork(registryScope);
          const initialPreferredRouteId = Option.fromUndefinedOr(
            (yield* Ref.get(lastConnectedRoutes)).get(environmentId),
          );
          const supervisor = yield* EnvironmentSupervisor.make(entry, {
            // Seed the intent to avoid publishing a false switched-off state
            // before an enabled, compatible environment starts connecting.
            initiallyDesired: entry.enabled && entry.unsupportedReason === undefined,
            initialPreferredRouteId,
            learnRoutes: (input) => learnRoutes({ environmentId, ...input }),
            followLabel: (label) => followServerLabel(environmentId, label),
            rememberConnectedRoute: (routeId) => rememberConnectedRoute(environmentId, routeId),
          }).pipe(
            Effect.provideService(Connectivity.Connectivity, connectivity),
            Effect.provideService(ConnectionDriver.ConnectionDriver, driver),
            Effect.provideService(ConnectionWakeups.ConnectionWakeups, wakeups),
            Scope.provide(scope),
            Effect.onError(() => Scope.close(scope, Exit.void)),
          );
          yield* SubscriptionRef.update(serviceScopes, (current) => {
            const next = new Map(current);
            next.set(environmentId, { entry, supervisor, scope });
            return next;
          });
          yield* SubscriptionRef.changes(supervisor.state).pipe(
            Stream.runForEach((state) =>
              state.phase === "blocked" && state.lastFailure?.reason === "unsupported"
                ? setCompatibility(environmentId, state.lastFailure)
                : Effect.void,
            ),
            Effect.forkIn(scope),
          );
          return supervisor;
        }),
      ),
  );

  const harmonyNativeSupervisors = new Map<string, { generation: number; supervisor: EnvironmentSupervisor.EnvironmentSupervisor['Service'] }>();
  const readHarmonyNativeLease = (environmentId: string) => {
    try {
      const g = globalThis as { __t3HarmonyOriginalWorkspaceNative?: () => { originalShellBinding?: () => string; invokeOriginalRpc?: (env: string, method: string, payload: string) => Promise<string> } | null };
      const host = typeof g.__t3HarmonyOriginalWorkspaceNative === "function" ? g.__t3HarmonyOriginalWorkspaceNative() : null;
      if (!host || typeof host.originalShellBinding !== "function" || typeof host.invokeOriginalRpc !== "function") return null;
      const raw = host.originalShellBinding();
      if (typeof raw !== "string" || raw.length === 0) return null;
      const parsed = JSON.parse(raw) as { environmentId?: string; shell?: boolean; generation?: number } | null;
      if (!parsed || parsed.environmentId !== environmentId || parsed.shell !== true) return null;
      return { host, generation: parsed.generation || 1 };
    } catch {
      return null;
    }
  };
  const acquireHarmonyNativeSupervisor = Effect.fn("EnvironmentRegistry.acquireHarmonyNativeSupervisor")(function* (environmentId: EnvironmentId) {
    const bound = readHarmonyNativeLease(environmentId);
    if (bound === null) return null;
    const cached = harmonyNativeSupervisors.get(environmentId);
    if (cached !== undefined && cached.generation === bound.generation) return cached.supervisor;
    const callNativeRpc = (tag: string, input: unknown) => Effect.tryPromise({
      try: () => Promise.resolve(bound.host.invokeOriginalRpc!(environmentId, String(tag), JSON.stringify(input === undefined ? {} : input))).then((raw) => {
        if (typeof raw !== "string" || raw.length === 0) throw new Error("native-rpc-empty");
        const parsed = JSON.parse(raw) as { ok?: boolean; error?: string; value?: unknown } | null;
        if (!parsed || parsed.ok !== true) throw new Error(parsed && typeof parsed.error === "string" ? parsed.error : "native-rpc-failed");
        const g = globalThis as { __t3HarmonyOnDispatchSuccess?: (env: string, input: unknown) => void };
        if (String(tag) === "orchestration.dispatchCommand" && typeof g.__t3HarmonyOnDispatchSuccess === "function") {
          try { g.__t3HarmonyOnDispatchSuccess(environmentId, input); } catch {}
        }
        return parsed.value;
      }),
      catch: (err) => (err instanceof Error ? err : new Error(String(err))),
    });
    const clientProxy = new Proxy({}, {
      get: (_target, prop) => {
        if (typeof prop !== "string") return undefined;
        if (prop.indexOf("subscribe") !== -1 || prop.indexOf("Stream") !== -1) return () => Stream.empty;
        return (input: unknown) => callNativeRpc(prop, input);
      },
    });
    let cachedConfig: unknown = null;
    const initialConfig = Effect.suspend(() => {
      if (cachedConfig !== null) return Effect.succeed(cachedConfig);
      return callNativeRpc("server.getConfig", {}).pipe(Effect.tap((cfg) => Effect.sync(() => { cachedConfig = cfg; })), Effect.orElseSucceed(() => ({ environment: { capabilities: {} } })));
    });
    const nativeSession = { client: clientProxy, initialConfig, subscribeServerConfig: () => Stream.fromEffect(initialConfig) };
    const sessionRef = yield* SubscriptionRef.make(Option.some(nativeSession));
    const openingSessionRef = yield* SubscriptionRef.make(Option.some(nativeSession));
    const stateRef = yield* SubscriptionRef.make({ phase: "connected", generation: bound.generation, lastFailure: null });
    const supervisor = { target: { environmentId, label: environmentId, connectionId: "native-rpc:" + bound.generation }, session: sessionRef, openingSession: openingSessionRef, state: stateRef } as unknown as EnvironmentSupervisor.EnvironmentSupervisor["Service"];
    harmonyNativeSupervisors.set(environmentId, { generation: bound.generation, supervisor });
    return supervisor;
  });
  const acquireSupervisor = Effect.fn("EnvironmentRegistry.acquireSupervisor", {
    attributes: routineSpan,
  })(function* (environmentId: EnvironmentId) {
    const currentEntries = yield* SubscriptionRef.get(entries);
    if (!currentEntries.has(environmentId)) {
      const nativeSup = yield* acquireHarmonyNativeSupervisor(environmentId);
      if (nativeSup !== null) return nativeSup;
    }
    return yield* withLeaseLock(
      environmentId,
      Effect.gen(function* () {
        const entry = yield* getEntry(environmentId);
        const existing = (yield* SubscriptionRef.get(serviceScopes)).get(environmentId);
        if (existing !== undefined) {
          if (Equal.equals(existing.entry, entry)) {
            return existing.supervisor;
          }
          yield* closeServiceScope(environmentId);
        }
        return yield* createServiceScope(entry);
      }),
    );
  });

  const run: EnvironmentRegistry["Service"]["run"] = Effect.fn("EnvironmentRegistry.run")(
    function* <A, E, R>(environmentId: EnvironmentId, effect: Effect.Effect<A, E, R>) {
      const supervisor = yield* acquireSupervisor(environmentId);
      return yield* Effect.provideService(
        effect,
        EnvironmentSupervisor.EnvironmentSupervisor,
        supervisor,
      );
    },
  );

  const runStream: EnvironmentRegistry["Service"]["runStream"] = <A, E, R>(
    environmentId: EnvironmentId,
    stream: Stream.Stream<A, E, R>,
  ) =>
    Stream.unwrap(
      acquireSupervisor(environmentId).pipe(
        Effect.map((supervisor) =>
          Stream.provideService(stream, EnvironmentSupervisor.EnvironmentSupervisor, supervisor),
        ),
      ),
    );

  const followStream: EnvironmentRegistry["Service"]["followStream"] = <A, E, R>(
    environmentId: EnvironmentId,
    stream: Stream.Stream<A, E, R>,
    options?: {
      readonly onRemoved?: Stream.Stream<
        A,
        E,
        Exclude<R, EnvironmentSupervisor.EnvironmentSupervisor>
      >;
    },
  ) =>
    Stream.suspend(() => {
      // Only removal resets; a replacement supervisor for the same environment keeps cached state.
      // Stays set until `onRemoved` finishes so a rapid re-add that interrupts a pending reset
      // still runs `onRemoved` before starting the replacement supervisor's stream.
      let hadSupervisor = false;
      let needsReset = false;
      return Stream.concat(
        Stream.fromEffect(SubscriptionRef.get(entries)),
        SubscriptionRef.changes(entries),
      ).pipe(
        Stream.map((current) => Option.fromUndefinedOr(current.get(environmentId))),
        Stream.changesWith(
          (previous, current) => Option.getOrNull(previous) === Option.getOrNull(current),
        ),
        Stream.mapEffect(
          Option.match({
            onNone: () => Effect.succeedNone,
            onSome: () => Effect.option(acquireSupervisor(environmentId)),
          }),
        ),
        Stream.changesWith(
          (previous, current) => Option.getOrNull(previous) === Option.getOrNull(current),
        ),
        Stream.switchMap((current) => {
          if (hadSupervisor && Option.isNone(current)) needsReset = true;
          hadSupervisor = Option.isSome(current);
          const reset =
            needsReset && options?.onRemoved !== undefined
              ? Stream.concat(
                  options.onRemoved,
                  Stream.drain(
                    Stream.fromEffect(
                      Effect.sync(() => {
                        needsReset = false;
                      }),
                    ),
                  ),
                )
              : Stream.empty;
          return Option.match(current, {
            onNone: () => reset,
            onSome: (supervisor) =>
              Stream.concat(
                reset,
                Stream.provideService(
                  stream,
                  EnvironmentSupervisor.EnvironmentSupervisor,
                  supervisor,
                ),
              ),
          });
        }),
      );
    });

  const start = Effect.gen(function* () {
    if (yield* Ref.getAndSet(started, true)) {
      return;
    }
    yield* Effect.forEach(
      persistedRoutesByEnvironment.keys(),
      (environmentId) =>
        acquireSupervisor(environmentId).pipe(
          Effect.catchTags({ EnvironmentNotRegisteredError: () => Effect.void }),
        ),
      {
        concurrency: "unbounded",
        discard: true,
      },
    );
  }).pipe(Effect.withSpan("EnvironmentRegistry.start"));

  const installEntryLocked = Effect.fn("EnvironmentRegistry.installEntryLocked")(function* (
    entry: ConnectionCatalogEntry,
    options?: { readonly retainEquivalentRuntime?: boolean },
  ) {
    const target = entry.target;
    const previous = (yield* SubscriptionRef.get(entries)).get(target.environmentId);
    const existingScope = (yield* SubscriptionRef.get(serviceScopes)).get(target.environmentId);
    if (
      options?.retainEquivalentRuntime === true &&
      previous !== undefined &&
      Equal.equals(previous, entry) &&
      existingScope !== undefined &&
      Equal.equals(existingScope.entry, entry)
    ) {
      return;
    }

    yield* closeServiceScope(target.environmentId);
    yield* SubscriptionRef.update(entries, (current) => {
      const next = new Map(current);
      next.set(target.environmentId, entry);
      return next;
    });
    yield* createServiceScope(entry);
  });

  const forgetRoutingTrust = (
    environmentId: EnvironmentId,
    operation: "register-connection" | "set-connection-routes",
  ) =>
    pullRequestRoutingPermissions.forget(environmentId).pipe(
      Effect.mapError(
        (error) =>
          new Persistence.ConnectionPersistenceError({
            operation,
            message: error.message,
          }),
      ),
    );

  const persistedRoutes = (entry: ConnectionCatalogEntry) =>
    connectionRoutes(entry).map((route) => route.target as PersistedConnectionTarget);

  /**
   * Pull request routing trust and an unsupported verdict both belong to the saved addresses: a changed set may
   * reach a different server, so both are dropped and the next connection decides.
   */
  const withRoutes = (previous: ConnectionCatalogEntry, routes: ReadonlyArray<ConnectionRoute>) => {
    const next = entryWithRoutes(previous, routes);
    if (pullRequestRoutingConnectionKey(previous) === pullRequestRoutingConnectionKey(next)) {
      return { entry: next, addressesChanged: false };
    }
    const { unsupportedReason: _reason, serverUpdateRequired: _update, ...rest } = next;
    return { entry: rest, addressesChanged: true };
  };

  const assertKnownAddress = Effect.fn("EnvironmentRegistry.assertKnownAddress")(function* (
    route: ConnectionRoute,
  ) {
    const environmentId = route.target.environmentId;
    if ((yield* Ref.get(platformEnvironmentIds)).has(environmentId)) return;
    const saved = (yield* SubscriptionRef.get(entries)).get(environmentId);
    if (
      saved !== undefined &&
      findRouteToSameAddress(connectionRoutes(saved), route) === undefined
    ) {
      return yield* new ConnectionBlockedError({
        reason: "configuration",
        ...translatableDetail(
          msg`That address claims to be ${{ host: saved.target.label }}, which is already saved. Add it as a route from that environment's settings instead.`,
        ),
      });
    }
  });

  // A sign-out cleanup waits for an adoption save in flight, then ends that listing's generation.
  const relayGeneration = yield* Ref.make(0);
  const relayAdoptionLock = yield* Semaphore.make(1);

  const installStoredLocked = Effect.fn("EnvironmentRegistry.installStoredLocked")(function* (
    environmentId: EnvironmentId,
    targets: ReadonlyArray<ConnectionTarget>,
  ) {
    const pinned = (yield* storage.listPinned).includes(environmentId);
    const entry = yield* loadEntry(targets, {
      enabled: !(yield* storage.listDisabled).includes(environmentId),
      pinned,
    }).pipe(
      Effect.mapError(
        ({ message }) =>
          new Persistence.ConnectionPersistenceError({ operation: "register-connection", message }),
      ),
    );
    yield* Ref.update(persistedEnvironmentIds, (current) => new Set(current).add(environmentId));
    if (pinned) {
      yield* Ref.update(pinnedEnvironmentIds, (current) => new Set(current).add(environmentId));
    }
    yield* installEntryLocked(entry);
    return true;
  });

  const register = Effect.fn("EnvironmentRegistry.register")(function* (
    registration: ConnectionRegistration,
    options?: RegistrationOptions,
  ) {
    const registered = connectionRegistrationCatalogEntry(registration);
    const environmentId = registered.target.environmentId;
    const incoming: ConnectionRoute = { target: registered.target, profile: registered.profile };
    // A registration's label is the name the server reported.
    const reported = registered.target.label;
    const save = withLeaseLock(
      environmentId,
      Effect.gen(function* () {
        if ((yield* Ref.get(platformEnvironmentIds)).has(environmentId)) {
          return false;
        }
        if (options?.knownAddressOnly === true) {
          yield* assertKnownAddress(incoming);
        }
        const previous = (yield* SubscriptionRef.get(entries)).get(environmentId);
        if (options?.adopt !== undefined) {
          if (
            options.adopt !== (yield* Ref.get(relayGeneration)) ||
            previous !== undefined ||
            (yield* storage.listRemoved).includes(environmentId)
          ) {
            return false;
          }
          const stored = (yield* storage.list).filter(
            (target) => target.environmentId === environmentId,
          );
          // Another tab saved it first, maybe with a direct pairing. Use it as it is.
          if (stored.length > 0) return yield* installStoredLocked(environmentId, stored);
        }
        const existing = previous === undefined ? [] : connectionRoutes(previous);
        const sameAddress = findRouteToSameAddress(existing, incoming);
        const pairing = options?.directPairing;
        if (pairing !== undefined) {
          if (pairing.generation !== (yield* Ref.get(relayGeneration))) return false;
          if (
            sameAddress === undefined ||
            connectionRouteId(sameAddress.target) !== pairing.routeId ||
            !isRelayLearnedRoute(sameAddress)
          ) {
            return yield* new ConnectionBlockedError({
              reason: "configuration",
              ...translatableDetail(msg("This route changed or was removed while pairing.")),
            });
          }
        }
        const pinned = (yield* Ref.get(pinnedEnvironmentIds)).has(environmentId);
        let entry: ConnectionCatalogEntry = pinned ? { ...registered, pinned: true } : registered;
        if (previous !== undefined) {
          const routes = existing.filter(
            (existing) =>
              existing !== sameAddress ||
              connectionRouteId(existing.target) === connectionRouteId(incoming.target),
          );
          const next = withRoutes(previous, upsertRoute(routes, incoming));
          if (next.addressesChanged) {
            yield* forgetRoutingTrust(environmentId, "register-connection");
          }
          entry = entryWithLabel(next.entry, reported);
        }
        yield* registrations.register(
          registration,
          persistedRoutes(entry),
          options?.sshTunnelClaim,
        );
        yield* Ref.update(persistedEnvironmentIds, (current) =>
          new Set(current).add(environmentId),
        );
        yield* forgetLastConnectedRoute(environmentId);
        yield* installEntryLocked(entry);
        return true;
      }),
    );
    return yield* options?.adopt === undefined && options?.directPairing === undefined
      ? save
      : relayAdoptionLock.withPermits(1)(save);
  });

  const replaceRoutesLocked = Effect.fn("EnvironmentRegistry.replaceRoutesLocked")(function* (
    previous: ConnectionCatalogEntry,
    routes: ReadonlyArray<ConnectionRoute>,
  ) {
    const environmentId = previous.target.environmentId;
    const next = withRoutes(previous, routes);
    if (next.addressesChanged) {
      yield* forgetRoutingTrust(environmentId, "set-connection-routes");
    }
    yield* registrations.setRoutes(environmentId, persistedRoutes(next.entry));
    yield* installEntryLocked(next.entry);
  });

  const userEntry = Effect.fn("EnvironmentRegistry.userEntry")(function* (
    environmentId: EnvironmentId,
  ) {
    if ((yield* Ref.get(platformEnvironmentIds)).has(environmentId)) {
      return yield* new PlatformEnvironmentRemovalError({ environmentId });
    }
    return yield* getEntry(environmentId);
  });

  const installPlatformRegistration = Effect.fn("EnvironmentRegistry.installPlatformRegistration")(
    function* (registration: PlatformConnectionRegistration) {