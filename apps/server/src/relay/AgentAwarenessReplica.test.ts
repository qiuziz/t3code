import { assert, describe, it } from "@effect/vitest";
import { EnvironmentId, ThreadId } from "@t3tools/contracts/baseSchemas";
import { makeActivityReplica, type ActivityReplicaFrame } from "./AgentAwarenessReplica.ts";

const published = {
  ok: true,
  environmentId: "env",
  threadId: "thread",
  state: {
    environmentId: EnvironmentId.make("env"),
    threadId: ThreadId.make("thread"),
    projectTitle: "private project",
    phase: "running" as const,
    updatedAt: "2026-12-10T10:00:00.000Z",
    threadTitle: "private title",
    headline: "Working",
    detail: "private detail",
    modelTitle: "model",
    deepLink: "/threads/env/thread",
  },
  projectId: "project",
};

describe("activity replica", () => {
  it("uses only accepted official events, preserves phase order and forwards the full state", async () => {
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
    await queue.whenIdle();
    assert.deepEqual(received, [
      {
        v: 1,
        generation: "test:0",
        sequence: 1,
        environmentId: "env",
        threadId: "thread",
        phase: "running",
        updatedAt: published.state.updatedAt,
        state: published.state,
        projectId: "project",
      },
      {
        v: 1,
        generation: "test:0",
        sequence: 2,
        environmentId: "env",
        threadId: "thread",
        phase: "waiting_for_input",
        updatedAt: published.state.updatedAt,
        state: { ...published.state, phase: "waiting_for_input" },
        projectId: "project",
      },
      {
        v: 1,
        generation: "test:0",
        sequence: 3,
        environmentId: "env",
        threadId: "thread",
        phase: null,
        updatedAt: null,
        state: null,
        projectId: "project",
      },
    ]);
    queue.close();
  });

  it("starts a new baseline on overflow without waiting for a blocked sink", async () => {
    const received: ActivityReplicaFrame[] = [];
    const started = Promise.withResolvers<void>();
    const first = Promise.withResolvers<void>();
    const queue = makeActivityReplica(
      async (frame) => {
        received.push(frame);
        started.resolve();
        if (received.length === 1) await first.promise;
      },
      "test",
      { capacity: 1 },
    );
    queue.acceptOfficialPublish(published);
    await started.promise;
    queue.acceptOfficialPublish({ ...published, threadId: "dropped" });
    queue.acceptOfficialPublish({ ...published, threadId: "latest" });
    assert.lengthOf(received, 1);
    first.resolve();
    await queue.whenIdle();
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
    await queue.whenIdle();
    queue.acceptOfficialPublish({ ...published, threadId: "fresh" });
    await queue.whenIdle();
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
    await queue.whenIdle();
    assert.lengthOf(received, 1);
  });
});
