import { assert, describe, it } from "@effect/vitest";
import { makeActivityReplica, type ActivityReplicaFrame } from "./AgentAwarenessReplica.ts";

const flush = () => new Promise<void>((resolve) => setTimeout(resolve, 0));
const published = {
  ok: true,
  environmentId: "env",
  threadId: "thread",
  state: {
    phase: "running" as const,
    updatedAt: "2026-12-10T10:00:00.000Z",
    threadTitle: "private title",
    detail: "private detail",
  },
};

describe("activity replica", () => {
  it("uses only accepted official events, preserves phase order and omits content", async () => {
    const received: ActivityReplicaFrame[] = [];
    const queue = makeActivityReplica(async (frame) => void received.push(frame), "test");
    queue.acceptOfficialPublish({ ...published, ok: false });
    queue.acceptOfficialPublish(published);
    queue.acceptOfficialPublish({
      ...published,
      state: { ...published.state, phase: "waiting_for_input" },
    });
    queue.acceptOfficialPublish({ ...published, state: null });
    assert.deepEqual(received, []);
    await flush();
    assert.deepEqual(received, [
      {
        v: 1,
        generation: "test:0",
        sequence: 1,
        environmentId: "env",
        threadId: "thread",
        phase: "running",
        updatedAt: published.state.updatedAt,
      },
      {
        v: 1,
        generation: "test:0",
        sequence: 2,
        environmentId: "env",
        threadId: "thread",
        phase: "waiting_for_input",
        updatedAt: published.state.updatedAt,
      },
      {
        v: 1,
        generation: "test:0",
        sequence: 3,
        environmentId: "env",
        threadId: "thread",
        phase: null,
        updatedAt: null,
      },
    ]);
    queue.close();
  });

  it("starts a new baseline on overflow without waiting for a blocked sink", async () => {
    const received: ActivityReplicaFrame[] = [];
    let release: (() => void) | undefined;
    const first = new Promise<void>((resolve) => {
      release = resolve;
    });
    const queue = makeActivityReplica(
      async (frame) => {
        received.push(frame);
        if (received.length === 1) await first;
      },
      "test",
      { capacity: 1 },
    );
    queue.acceptOfficialPublish(published);
    await flush();
    queue.acceptOfficialPublish({ ...published, threadId: "dropped" });
    queue.acceptOfficialPublish({ ...published, threadId: "latest" });
    assert.lengthOf(received, 1);
    release?.();
    await flush();
    assert.deepEqual(
      received.map(({ generation, sequence, threadId }) => [generation, sequence, threadId]),
      [
        ["test:0", 1, "thread"],
        ["test:1", 1, "latest"],
      ],
    );
    queue.close();
  });

  it("starts a new baseline after rejection and never retries a stale frame", async () => {
    const received: ActivityReplicaFrame[] = [];
    const queue = makeActivityReplica(async (frame) => {
      received.push(frame);
      if (received.length === 1) throw new Error("sink rejected");
    }, "test");
    queue.acceptOfficialPublish(published);
    queue.acceptOfficialPublish({ ...published, threadId: "discarded" });
    await flush();
    queue.acceptOfficialPublish({ ...published, threadId: "fresh" });
    await flush();
    assert.deepEqual(
      received.map(({ generation, threadId }) => [generation, threadId]),
      [
        ["test:0", "thread"],
        ["test:1", "fresh"],
      ],
    );
    queue.close();
  });

  it("signals a timed-out sink and drops post-close events", async () => {
    const received: ActivityReplicaFrame[] = [];
    let verifyAbort!: () => void;
    const aborted = new Promise<void>((resolve) => {
      verifyAbort = resolve;
    });
    const queue = makeActivityReplica(
      async (frame, signal) => {
        received.push(frame);
        await new Promise<void>((resolve) =>
          signal.addEventListener(
            "abort",
            () => {
              resolve();
              verifyAbort();
            },
            { once: true },
          ),
        );
      },
      "test",
      { deadlineMs: 10 },
    );
    queue.acceptOfficialPublish(published);
    await aborted;
    queue.close();
    queue.acceptOfficialPublish(published);
    await flush();
    assert.lengthOf(received, 1);
  });
});
