import type { OrchestrationV2Subagent } from "@t3tools/contracts";

/** A successful result is repeated here only while it stays short; the child thread keeps the rest. */
export const DELEGATED_RESULT_INLINE_CHARS = 400;
/** Failures carry their diagnosis inline, so the whole cohort shares one byte budget. */
const DELEGATED_RESULT_INLINE_BYTES = 16_000;

type NotifiedTask = Pick<
  OrchestrationV2Subagent,
  "id" | "title" | "status" | "result" | "progress" | "childThreadId" | "model" | "executedModel"
>;

const TERMINAL_STATUSES: ReadonlySet<OrchestrationV2Subagent["status"]> = new Set([
  "completed",
  "failed",
  "cancelled",
  "interrupted",
]);

const characters = (text: string, limit: number) => {
  const points = Array.from(text.slice(0, limit * 2 + 1));
  return points.length <= limit ? text : `${points.slice(0, limit).join("").trimEnd()}…`;
};

const label = (taskId: string, task: NotifiedTask, thread: string) => {
  const model = task.executedModel;
  return `Delegated task ${taskId}${task.title == null ? "" : ` (${task.title})`}${thread} [${task.status}${model == null ? "" : `, model ${model}`}]`;
};

const readPointer = "Full result: task_status with the taskId above.";

/**
 * What the parent thread wakes to: each settled task's own outcome, a short success inline, and a
 * pointer to where the whole record lives. Failures and still-blocked tasks keep their text, because
 * that text is the diagnosis the parent acts on.
 */
export function delegatedCompletionNoticeText(
  taskIds: ReadonlyArray<string>,
  tasks: ReadonlyArray<NotifiedTask>,
): string {
  let remainingBytes = DELEGATED_RESULT_INLINE_BYTES;
  return taskIds
    .map((taskId) => {
      const task = tasks.find((candidate) => candidate.id === taskId);
      if (task === undefined) {
        return `Delegated task ${taskId} reached a terminal state. Use task_status with taskId ${taskId} to read the result.`;
      }
      // A follow-up gets a fresh task id; the child thread links it to the task delegate_task returned.
      const thread = task.childThreadId == null ? "" : ` in child thread ${task.childThreadId}`;
      const heading = label(taskId, task, thread);
      const blocked = !TERMINAL_STATUSES.has(task.status);
      const progress = blocked ? (task.progress ?? "") : "";
      const fallback = `${heading}. ${readPointer}`;
      const result = task.result ?? "";
      const inline =
        task.status === "completed" ? characters(result, DELEGATED_RESULT_INLINE_CHARS) : result;
      const body = [progress && `Progress: ${progress}`, inline].filter(Boolean).join("\n");
      if (!body) return fallback;
      const detail = `${heading}:\n${body}`;
      const bytes = Buffer.byteLength(detail);
      if (bytes > remainingBytes) return fallback;
      remainingBytes -= bytes;
      return blocked || inline !== result ? `${detail}\n${readPointer}` : detail;
    })
    .join("\n\n");
}
