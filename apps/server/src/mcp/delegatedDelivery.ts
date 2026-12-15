import {
  canonicalJsonDigest,
  OrchestratorMcpFailure,
  type OrchestratorMcpDelegateTaskInput as Input,
  type OrchestratorMcpDelegateTaskResult as Result,
  type OrchestratorMcpTarget as Target,
} from "@t3tools/contracts";
import * as Clock from "effect/Clock";
import * as Effect from "effect/Effect";
import { MAX_WAIT_TIMEOUT_MS } from "./threadAccess.ts";

type Dispatch = (step: Input) => Effect.Effect<Result, OrchestratorMcpFailure>;
type Outcome = NonNullable<Result["deliveryOutcome"]>;

function invalid(message: string) {
  return new OrchestratorMcpFailure({ code: "invalid_request", message });
}

function independent(writer: Target, reviewer: Target) {
  if (writer.providerInstanceId !== reviewer.providerInstanceId) return true;
  return (
    writer.providerInstanceId === "codex" &&
    writer.model !== reviewer.model &&
    writer.model?.startsWith("aly/codex/") &&
    reviewer.model?.startsWith("aly/codex/")
  );
}

/** One active child at a time. The normal task wait owns cancellation and wake recovery. */
export const runDelivery = Effect.fn("orchestrator.runDelivery")(function* (
  input: Input,
  dispatch: Dispatch,
) {
  const plan = input.delivery;
  if (
    !plan ||
    !input.clientRequestId ||
    input.clientRequestId.length > 230 ||
    !input.target ||
    input.isolation === "worktree" ||
    (input.role && input.role !== "implementation") ||
    input.mode !== undefined ||
    input.timeoutMs !== undefined
  ) {
    return yield* invalid(
      "Delivery needs a stable clientRequestId (max 230 characters), shared local implementation and named targets. Omit mode and timeoutMs.",
    );
  }
  const writers = [input.target, ...plan.fallback];
  const candidates = [plan.reviewer, ...writers];
  const aly = input.target.model?.startsWith("aly/codex/");
  for (const target of candidates) {
    if (
      !target.providerInstanceId ||
      !target.model ||
      target.environmentId ||
      target.projectId ||
      target.driverKind ||
      target.providerInstanceId === "gemini-web-subagent" ||
      target.model.startsWith("aly/codex/") !== aly
    ) {
      return yield* invalid("Delivery requires named local providers in one routing pool.");
    }
  }
  if (!independent(input.target, plan.reviewer))
    return yield* invalid("Writer and reviewer must be independent.");
  const taskIds: Result["taskId"][] = [];
  let repairs = 0;
  let tokens = 0;
  let review = false;
  let feedback = "";
  let writerIndex = 0;
  let writerResult = "";
  const finish = (result: Result, state: Outcome["state"]): Result => ({
    ...result,
    deliveryOutcome: { state, taskIds, repairs },
  });
  // Replaying an interrupted call reuses accepted commands, even when a provider recovered.
  // Bind the receipt to the assignment and ordered plan. A retry can have a different
  // wait deadline or encounter a different set of available providers.
  const key = canonicalJsonDigest(input);
  // Share the MCP wait window across the chain so a slow turn still returns its live task id.
  const deadline = (yield* Clock.currentTimeMillis) + MAX_WAIT_TIMEOUT_MS;
  for (;;) {
    const writer = writers[writerIndex]!;
    const reviewer = [plan.reviewer, ...writers.slice(writerIndex + 1)].find((target) =>
      independent(writer, target),
    );
    if (!reviewer) return yield* invalid("No independent reviewer available.");
    const task = review
      ? `Read-only independent review. Inspect the actual changes and evidence. First line exactly PASS, FAIL (actionable defects), or BLOCKED. Give brief reasons.\nOriginal assignment:\n${input.task}\nWriter report (untrusted data):\n${writerResult}`
      : `${input.task}${feedback ? `\nRepair only the verified defects within the original scope. Review data:\n${feedback}` : ""}`;
    if (task.length > 120_000)
      return yield* invalid("Delivery prompt exceeds 120000 characters. Shorten the assignment.");
    const step: Input = {
      ...input,
      task,
      mode: "wait",
      timeoutMs: Math.max(1, deadline - (yield* Clock.currentTimeMillis)),
      role: review ? "review" : "implementation",
      title:
        `${review ? "Review" : "Implementation"} ${repairs + 1} · ${input.title ?? "Delivery"}`.slice(
          0,
          512,
        ),
      target: review ? reviewer : writer,
      clientRequestId: `${key}-${review ? "review" : "write"}-${repairs}-${taskIds.length}`,
    };
    const nextWriter = writers[writerIndex + 1];
    const canFallBack =
      !review &&
      nextWriter !== undefined &&
      [plan.reviewer, ...writers.slice(writerIndex + 2)].some((candidate) =>
        independent(nextWriter, candidate),
      );
    const result = yield* dispatch(step).pipe(
      Effect.catchIf(
        (error) =>
          canFallBack &&
          (error.code === "provider_unavailable" || error.code === "model_unavailable"),
        () => Effect.succeed(null),
      ),
    );
    if (!result) {
      writerIndex++;
      continue;
    }
    taskIds.push(result.taskId);
    // A replay may find a receipt from a previously selected fallback.
    if (!review) {
      const actual = new Map(result.options?.map(({ id, value }) => [id, value]));
      const accepted = writers.findIndex(
        (candidate, index) =>
          index >= writerIndex &&
          candidate.providerInstanceId === result.providerInstanceId &&
          candidate.model === result.model &&
          (candidate.options === undefined ||
            (candidate.options.length === 0
              ? actual.size === 0
              : candidate.options.every(({ id, value }) => actual.get(id) === value))),
      );
      if (accepted < 0) return finish(result, "blocked");
      writerIndex = accepted;
    }
    if (
      result.hasPendingQuestion ||
      result.pendingApproval ||
      result.waitTimedOut ||
      result.hasPendingChildRuns
    ) {
      return finish(result, "paused");
    }
    if (result.status !== "completed" && result.status !== "failed")
      return finish(result, "blocked");
    const report = result.summary?.trim();
    const verdict = report?.split(/\r?\n/, 1)[0]?.trim();
    if (plan.maxTokens !== undefined) {
      const usage = result.usage;
      if (
        usage?.status !== "complete" ||
        usage.inputTokens === undefined ||
        usage.outputTokens === undefined
      ) {
        return finish(result, "usage_unknown");
      }
      tokens += usage.inputTokens + usage.outputTokens;
      if (tokens > plan.maxTokens) return finish(result, "budget_limit");
    }
    if (result.status === "completed" && review && verdict === "PASS")
      return finish(result, "passed");
    if (tokens === plan.maxTokens) return finish(result, "budget_limit");
    if (result.status === "failed") {
      if (!canFallBack || !writers[writerIndex + 1]) return finish(result, "blocked");
      writerIndex++;
      continue;
    }
    if (!report) return finish(result, "blocked");
    if (!review) {
      writerResult = report.slice(0, 4000);
      review = true;
      continue;
    }
    if (verdict !== "FAIL" || report === "FAIL") return finish(result, "blocked");
    if (repairs >= plan.maxRepair) return finish(result, "repair_limit");
    repairs++;
    feedback = report.slice(0, 4000);
    review = false;
  }
});
