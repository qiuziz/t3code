import { assert, it } from "@effect/vitest";
import { NodeId, ThreadId } from "@t3tools/contracts";

import {
  DELEGATED_RESULT_INLINE_CHARS,
  delegatedCompletionNoticeText,
} from "./delegatedCompletionNotice.ts";

type Task = Parameters<typeof delegatedCompletionNoticeText>[1][number];

const task = (overrides: Partial<Task>): Task => ({
  id: NodeId.make("task_a"),
  title: null,
  status: "completed",
  result: null,
  childThreadId: ThreadId.make("thread_child"),
  model: null,
  ...overrides,
});

it("inlines a short success and reads a long one through task_status", () => {
  const short = delegatedCompletionNoticeText(["task_a"], [task({ result: "REPORT-OK" })]);
  assert.equal(short, "Delegated task task_a in child thread thread_child [completed]:\nREPORT-OK");

  const long = "x".repeat(DELEGATED_RESULT_INLINE_CHARS + 1);
  const truncated = delegatedCompletionNoticeText(["task_a"], [task({ result: long })]);
  assert.include(truncated, "…");
  assert.include(truncated, "Full result: task_status with the taskId above.");
  assert.notInclude(truncated, long);
  // Array.from keeps a surrogate pair intact when the cut lands inside it.
  const emoji = "😀".repeat(DELEGATED_RESULT_INLINE_CHARS + 1);
  assert.include(delegatedCompletionNoticeText(["task_a"], [task({ result: emoji })]), "😀…");
});

it("keeps oversized failures out of the parent context", () => {
  const result = "x".repeat(16_001);
  const notice = delegatedCompletionNoticeText(["task_a"], [task({ status: "failed", result })]);
  assert.notInclude(notice, result);
  assert.include(notice, "Full result: task_status with the taskId above.");
});

it("keeps a failure's whole text and names the model that ran it", () => {
  const text = delegatedCompletionNoticeText(
    ["task_a"],
    [
      task({
        status: "failed",
        result: "TypeError: boom",
        model: "requested-model",
        executedModel: "actual-model",
      }),
    ],
  );
  assert.equal(
    text,
    "Delegated task task_a in child thread thread_child [failed, model actual-model]:\nTypeError: boom",
  );
});

it("points at a blocked task's progress, and at an unlisted task's result", () => {
  const blocked = delegatedCompletionNoticeText(
    ["task_a"],
    [task({ status: "waiting", progress: "Waiting on approval" })],
  );
  assert.include(blocked, "[waiting]");
  assert.include(blocked, "Progress: Waiting on approval");
  assert.include(blocked, "Full result: task_status with the taskId above.");

  assert.equal(
    delegatedCompletionNoticeText(["task_gone"], []),
    "Delegated task task_gone reached a terminal state. Use task_status with taskId task_gone to read the result.",
  );
});
