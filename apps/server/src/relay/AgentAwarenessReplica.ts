import type { RelayAgentActivityState } from "@t3tools/contracts/relay";
import * as Effect from "effect/Effect";

export interface ActivityReplicaFrame {
  readonly v: 1;
  readonly generation: string;
  readonly sequence: number;
  readonly environmentId: string;
  readonly threadId: string;
  readonly phase: RelayAgentActivityState["phase"] | null;
  readonly updatedAt: string | null;
  /**
   * The complete official activity state, forwarded verbatim so the private Harmony
   * relay can render any field (titles, headline, detail, model, deep link, and
   * fields added later) without another Desktop change. Null when the state ended.
   */
  readonly state: RelayAgentActivityState | null;
  /** Upstream project id when the publisher knows it. */
  readonly projectId?: string | null;
}

export type ActivityReplicaSink = (
  frame: ActivityReplicaFrame,
  signal: AbortSignal,
) => Promise<void>;

const MAX_PENDING = 128;
const SINK_DEADLINE_MS = 2_000;

/**
 * In-memory, best-effort replication. No sink is created in the default server layer.
 * A receiver MUST invalidate its transition baseline on a generation change or sequence gap,
 * and treat the next event as a baseline rather than an alert. There is no replay here.
 * The optional local sink must respect abort and acknowledge only accepted work.
 */
export function makeActivityReplica(
  sink: ActivityReplicaSink,
  instanceId: string,
  options: { readonly capacity?: number; readonly deadlineMs?: number } = {},
) {
  const capacity = options.capacity ?? MAX_PENDING;
  const deadlineMs = options.deadlineMs ?? SINK_DEADLINE_MS;
  let generation = 0;
  let sequence = 0;
  let closed = false;
  let draining: Promise<void> | undefined;
  let controller: AbortController | undefined;
  const queue: ActivityReplicaFrame[] = [];

  function invalidate() {
    generation++;
    sequence = 0;
    queue.length = 0;
  }

  async function drain() {
    try {
      while (!closed && queue.length > 0) {
        const event = queue.shift()!;
        const active = new AbortController();
        controller = active;
        const timeout = Effect.runFork(
          Effect.delay(
            Effect.sync(() => active.abort()),
            deadlineMs,
          ),
        );
        try {
          await sink(event, active.signal);
          if (active.signal.aborted) invalidate();
        } catch {
          // Never propagate sink failures into the already accepted official request.
          invalidate();
        } finally {
          timeout.interruptUnsafe();
          controller = undefined;
        }
      }
    } finally {
      draining = undefined;
    }
  }

  return {
    acceptOfficialPublish(input: {
      readonly ok: boolean;
      readonly environmentId: string;
      readonly threadId: string;
      readonly state: RelayAgentActivityState | null;
      readonly projectId?: string | null;
    }): void {
      if (closed || !input.ok) return;
      if (queue.length >= capacity) invalidate();
      queue.push({
        v: 1,
        generation: `${instanceId}:${generation}`,
        sequence: ++sequence,
        environmentId: input.environmentId,
        threadId: input.threadId,
        phase: input.state?.phase ?? null,
        updatedAt: input.state?.updatedAt ?? null,
        state: input.state === null ? null : { ...input.state },
        ...(input.projectId !== undefined ? { projectId: input.projectId } : {}),
      });
      draining ??= Promise.resolve().then(drain);
    },
    whenIdle: () => draining ?? Promise.resolve(),
    close() {
      closed = true;
      queue.length = 0;
      controller?.abort();
    },
  };
}
