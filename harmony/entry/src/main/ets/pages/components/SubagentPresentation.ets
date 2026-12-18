import { ThreadMessage } from "../../state/ThreadStore";
import { IosTheme } from "./IosTheme";

export type SubagentRowTone = "working" | "completed" | "failed" | "stopped";

export interface SubagentPillSegment {
  label: string;
  accessibilityLabel: string;
  liveCount: number;
  totalCount: number;
}

export interface SubagentRowItem {
  id: string;
  subagentId: string;
  threadId: string;
  title: string;
  status: string;
  driver: string;
  model: string;
  effort: string;
  detail: string;
  startedAt: string;
  completedAt: string;
  runsOn: string;
  runId: string;
  pending: boolean;
}

export interface UserContextChip {
  kind: 'thread' | 'review-comment' | 'file' | 'image';
  label: string;
  targetThreadId: string;
}

export interface UserQuotedCitation {
  quote: string;
  comment: string;
}

export interface ParsedUserQuote {
  quotes: UserQuotedCitation[];
  chips: UserContextChip[];
  body: string;
}

export function isActiveSubagentStatus(status: string): boolean {
  const s: string = status.trim().toLowerCase();
  return s === "pending" || s === "running" || s === "in_progress" || s === "waiting" || s === "queued" || s === "starting";
}

export function isTerminalSubagentStatus(status: string): boolean {
  const s: string = status.trim().toLowerCase();
  return s === "completed" || s === "succeeded" || s === "failed" || s === "error" || s === "cancelled" || s === "interrupted";
}

export function resolveSubagentTone(status: string, pending: boolean = false): SubagentRowTone {
  const s: string = status.trim().toLowerCase();
  if (isActiveSubagentStatus(s) || (s.length === 0 && pending)) {
    return "working";
  }
  if (s === "completed" || s === "succeeded" || (s.length === 0 && !pending)) {
    return "completed";
  }
  if (s === "failed" || s === "error") {
    return "failed";
  }
  return "stopped";
}

export function resolveSubagentStatusLabel(status: string, pending: boolean = false): string {
  const s: string = status.trim().toLowerCase();
  if (s === "pending" || s === "running" || s === "in_progress" || s === "queued" || s === "starting") {
    return "Working";
  }
  if (s === "waiting") {
    return "Waiting";
  }
  if (s === "idle") {
    return "Idle";
  }
  if (s === "completed" || s === "succeeded") {
    return "Completed";
  }
  if (s === "failed" || s === "error") {
    return "Failed";
  }
  if (s === "cancelled") {
    return "Cancelled";
  }
  if (s === "interrupted") {
    return "Interrupted";
  }
  return pending ? "Working" : "Completed";
}

export function resolveSubagentToneColor(tone: SubagentRowTone): string {
  if (tone === "working") {
    return IosTheme.SKY;
  }
  if (tone === "completed") {
    return IosTheme.EMERALD;
  }
  if (tone === "failed") {
    return IosTheme.DANGER_FG;
  }
  return IosTheme.FOREGROUND_MUTED;
}

export function formatSubagentDurationMs(durationMs: number): string {
  const totalSeconds: number = Math.max(0, Math.floor(durationMs / 1000));
  if (totalSeconds <= 0) {
    return "";
  }
  if (totalSeconds < 60) {
    return `${totalSeconds}s`;
  }
  const minutes: number = Math.floor(totalSeconds / 60);
  const seconds: number = totalSeconds % 60;
  if (minutes < 60) {
    return seconds > 0 ? `${minutes}m ${seconds}s` : `${minutes}m`;
  }
  const hours: number = Math.floor(minutes / 60);
  const remMinutes: number = minutes % 60;
  return remMinutes > 0 ? `${hours}h ${remMinutes}m` : `${hours}h`;
}

function parseIsoMs(iso: string): number {
  if (iso.length === 0) {
    return 0;
  }
  const ms: number = Date.parse(iso);
  return Number.isFinite(ms) ? ms : 0;
}

export function computeSubagentElapsedLabel(agents: SubagentRowItem[], nowMs: number): string {
  let minStart: number = 0;
  let maxEnd: number = 0;
  let anyLive: boolean = false;
  let anyMissingEnd: boolean = false;
  for (let i: number = 0; i < agents.length; i++) {
    const a: SubagentRowItem = agents[i];
    const start: number = parseIsoMs(a.startedAt);
    if (start > 0 && (minStart === 0 || start < minStart)) {
      minStart = start;
    }
    const live: boolean = isActiveSubagentStatus(a.status) || a.pending;
    if (live) {
      anyLive = true;
    } else {
      const end: number = parseIsoMs(a.completedAt);
      if (end > 0) {
        if (end > maxEnd) {
          maxEnd = end;
        }
      } else {
        anyMissingEnd = true;
      }
    }
  }
  if (minStart <= 0) {
    return "";
  }
  if (!anyLive && anyMissingEnd && maxEnd <= 0) {
    return "";
  }
  const endMs: number = anyLive ? nowMs : maxEnd;
  if (endMs <= minStart) {
    return "";
  }
  return formatSubagentDurationMs(endMs - minStart);
}

export function summarizeSubagentStatuses(agents: SubagentRowItem[]): string {
  let working: number = 0;
  let completed: number = 0;
  let failed: number = 0;
  let stopped: number = 0;
  for (let i: number = 0; i < agents.length; i++) {
    const tone: SubagentRowTone = resolveSubagentTone(agents[i].status, agents[i].pending);
    if (tone === "working") {
      working += 1;
    } else if (tone === "completed") {
      completed += 1;
    } else if (tone === "failed") {
      failed += 1;
    } else {
      stopped += 1;
    }
  }
  const parts: string[] = [];
  if (working > 0) {
    parts.push(`${working} working`);
  }
  if (failed > 0) {
    parts.push(`${failed} failed`);
  }
  if (completed > 0) {
    parts.push(`${completed} completed`);
  }
  if (stopped > 0) {
    parts.push(`${stopped} stopped`);
  }
  return parts.join(" · ");
}

export function formatDriverDisplayName(driver: string): string {
  const d: string = driver.trim().toLowerCase();
  if (d === "claudeagent" || d === "claude") {
    return "Claude";
  }
  if (d === "codex" || d === "openai") {
    return "Codex";
  }
  if (d === "gemini") {
    return "Gemini";
  }
  if (d === "pi") {
    return "Pi";
  }
  if (d === "cursor") {
    return "Cursor";
  }
  if (d.length === 0) {
    return "";
  }
  return driver.charAt(0).toUpperCase() + driver.slice(1);
}

export function formatSubagentMetadataLine(agent: SubagentRowItem): string {
  const parts: string[] = [];
  const driverName: string = formatDriverDisplayName(agent.driver);
  if (driverName.length > 0) {
    parts.push(driverName);
  }
  if (agent.model.length > 0) {
    parts.push(agent.model);
  }
  if (agent.effort.length > 0) {
    parts.push(agent.effort);
  }
  if (parts.length === 0) {
    return agent.threadId.length > 0 ? "Subagent" : "Provider-managed agent";
  }
  return parts.join(" · ");
}

export function toSubagentRowItem(msg: ThreadMessage): SubagentRowItem {
  const title: string = msg.subagentTitle !== undefined && msg.subagentTitle.trim().length > 0
    ? msg.subagentTitle.trim()
    : (msg.text.trim().length > 0 ? msg.text.trim() : "Subagent");
  const status: string = msg.subagentStatus !== undefined && msg.subagentStatus.length > 0
    ? msg.subagentStatus
    : (msg.status !== undefined ? msg.status : "");
  const childId: string = msg.senderThreadId !== undefined ? msg.senderThreadId.trim() : "";
  const detailRaw: string = msg.subagentDetail !== undefined && msg.subagentDetail.trim().length > 0
    ? msg.subagentDetail.trim()
    : (msg.detail !== undefined ? msg.detail.trim() : "");
  return {
    id: msg.id,
    subagentId: msg.subagentId !== undefined && msg.subagentId.length > 0 ? msg.subagentId : msg.id,
    threadId: childId,
    title: title,
    status: status,
    driver: msg.subagentDriver !== undefined ? msg.subagentDriver : "",
    model: msg.subagentModel !== undefined ? msg.subagentModel : "",
    effort: msg.subagentEffort !== undefined ? msg.subagentEffort : "",
    detail: detailRaw,
    startedAt: msg.subagentStartedAt !== undefined && msg.subagentStartedAt.length > 0
      ? msg.subagentStartedAt
      : msg.createdAt,
    completedAt: msg.subagentCompletedAt !== undefined ? msg.subagentCompletedAt : "",
    runsOn: msg.subagentRunsOn !== undefined ? msg.subagentRunsOn : "",
    runId: msg.runId !== undefined ? msg.runId : "",
    pending: msg.pending,
  };
}

export function orderSubagentRows(items: SubagentRowItem[]): SubagentRowItem[] {
  const active: SubagentRowItem[] = [];
  const rest: SubagentRowItem[] = [];
  for (let i: number = 0; i < items.length; i++) {
    const item: SubagentRowItem = items[i];
    if (isActiveSubagentStatus(item.status) || item.pending) {
      active.push(item);
    } else {
      rest.push(item);
    }
  }
  return active.concat(rest);
}

/**
 * Mirrors iOS deriveThreadTurnSubagents + resolveSubagentPillSegment:
 * Only surfaces agents from the latest/active turn (plus any still-active agents).
 * Completed agents from earlier turns disappear once a later turn has run.
 */
function parseRunOrdinal(runId: string): number {
  const idx: number = runId.lastIndexOf(":ordinal:");
  if (idx < 0) {
    return -1;
  }
  const tail: string = runId.substring(idx + 9);
  const parsed: number = parseInt(tail, 10);
  return isNaN(parsed) ? -1 : parsed;
}

export function extractTurnSubagents(messages: ThreadMessage[], threadBusy: boolean): SubagentRowItem[] {
  const all: SubagentRowItem[] = [];
  const seen: Set<string> = new Set<string>();
  let latestRunId: string = "";
  let latestRunOrdinal: number = -1;
  for (let i: number = 0; i < messages.length; i++) {
    const msg: ThreadMessage = messages[i];
    if (msg.runId !== undefined && msg.runId.length > 0) {
      const ord: number = parseRunOrdinal(msg.runId);
      if (ord >= 0) {
        if (ord >= latestRunOrdinal) {
          latestRunOrdinal = ord;
          latestRunId = msg.runId;
        }
      } else if (latestRunOrdinal < 0) {
        latestRunId = msg.runId;
      }
    }
    if (msg.itemType !== "subagent") {
      continue;
    }
    const item: SubagentRowItem = toSubagentRowItem(msg);
    const dedupKey: string = item.subagentId.length > 0 ? item.subagentId : item.id;
    if (seen.has(dedupKey)) {
      continue;
    }
    seen.add(dedupKey);
    all.push(item);
  }
  if (all.length === 0) {
    return [];
  }
  const filtered: SubagentRowItem[] = [];
  for (let i: number = 0; i < all.length; i++) {
    const item: SubagentRowItem = all[i];
    const isLive: boolean = isActiveSubagentStatus(item.status) || item.pending;
    if (isLive || latestRunId.length === 0 || item.runId === latestRunId) {
      filtered.push(item);
    }
  }
  if (filtered.length === 0 && !threadBusy) {
    return [];
  }
  return orderSubagentRows(filtered);
}

export function resolveSubagentPillSegment(
  messages: ThreadMessage[],
  threadBusy: boolean,
): SubagentPillSegment | null {
  const agents: SubagentRowItem[] = extractTurnSubagents(messages, threadBusy);
  if (agents.length === 0) {
    return null;
  }
  let liveCount: number = 0;
  let settledCount: number = 0;
  for (let i: number = 0; i < agents.length; i++) {
    if (isActiveSubagentStatus(agents[i].status) || agents[i].pending) {
      liveCount += 1;
    } else {
      settledCount += 1;
    }
  }
  if (liveCount > 0) {
    return {
      label: `${liveCount}/${agents.length}`,
      accessibilityLabel: `${liveCount} of ${agents.length} agents working`,
      liveCount: liveCount,
      totalCount: agents.length,
    };
  }
  return {
    label: `${settledCount} done`,
    accessibilityLabel: `${settledCount} agents done`,
    liveCount: 0,
    totalCount: agents.length,
  };
}

/**
 * Extracts quoted assistant citations (`[Assistant quote](...)`) and leading `> ...`
 * blockquote lines from a user message so UserMessageBubble renders clean quote bars
 * instead of leaking raw markdown URLs.
 */
function decodeFormQueryParam(href: string, key: string): string {
  const qIdx: number = href.indexOf("?");
  if (qIdx < 0) {
    return "";
  }
  const query: string = href.slice(qIdx + 1);
  const pairs: string[] = query.split("&");
  const prefix: string = `${key}=`;
  for (let i: number = 0; i < pairs.length; i++) {
    const pair: string = pairs[i];
    if (pair.startsWith(prefix)) {
      const rawVal: string = pair.slice(prefix.length).replace(/\+/g, " ");
      try {
        return decodeURIComponent(rawVal).replace(/\r\n/g, "\n").replace(/\n{3,}/g, "\n\n").trim();
      } catch (_err) {
        return rawVal.trim();
      }
    }
  }
  return "";
}

export function formatUserMessagePlainText(rawText: string): string {
  if (rawText.indexOf("t3-citation://") < 0 && rawText.indexOf("t3-context://") < 0) {
    return rawText;
  }
  const parsed: ParsedUserQuote = parseUserQuotedMessage(rawText);
  const parts: string[] = [];
  for (let i: number = 0; i < parsed.quotes.length; i++) {
    const item: UserQuotedCitation = parsed.quotes[i];
    if (item.quote.length > 0) {
      parts.push(`> ${item.quote}`);
    }
    if (item.comment.length > 0) {
      parts.push(item.comment);
    }
  }
  if (parsed.body.length > 0) {
    parts.push(parsed.body);
  }
  return parts.length > 0 ? parts.join("\n\n") : rawText;
}

export function parseUserQuotedMessage(rawText: string): ParsedUserQuote {
  if (rawText.length === 0) {
    return { quotes: [], chips: [], body: "" };
  }
  const quotes: UserQuotedCitation[] = [];
  const chips: UserContextChip[] = [];
  let working: string = rawText;

  // 1. Strip inline image context links (`![image.png](t3-context://v1/image/...)`)
  //    so stray `!` never leaks into the bubble text.
  const imgContextRegex: RegExp = /!\[([^\]]*)\]\((?:t3-context|t3):\/\/v1\/image\/[^)]+\)/g;
  working = working.replace(imgContextRegex, (): string => "");

  // 2. Extract `[Assistant quote](t3-citation://v1/...)` and `[label](t3-context://v1/<kind>/<id>)`.
  const citationRegex: RegExp = /\[([^\]]+)\]\(((?:t3-citation|t3-context|t3):\/\/[^)]+)\)/g;
  working = working.replace(citationRegex, (_match: string, label: string, href: string): string => {
    const cleanLabel: string = label.trim();
    if (href.startsWith("t3-citation://") || href.indexOf("quote") >= 0 || cleanLabel.toLowerCase() === "assistant quote") {
      const decodedQuote: string = decodeFormQueryParam(href, "text");
      const decodedComment: string = decodeFormQueryParam(href, "comment");
      if (decodedQuote.length > 0 || decodedComment.length > 0) {
        quotes.push({
          quote: decodedQuote.length > 0 ? decodedQuote : (cleanLabel.length > 0 ? cleanLabel : "Quoted reply"),
          comment: decodedComment,
        });
        return "";
      }
      quotes.push({
        quote: cleanLabel.length > 0 ? cleanLabel : "Quoted reply",
        comment: "",
      });
      return "";
    }
    const threadPrefixIdx: number = href.indexOf("/v1/thread/");
    if (threadPrefixIdx >= 0) {
      let rawId: string = href.slice(threadPrefixIdx + "/v1/thread/".length).trim();
      const qIdx: number = rawId.indexOf("?");
      if (qIdx >= 0) {
        rawId = rawId.slice(0, qIdx);
      }
      if (rawId.startsWith("thread_")) {
        rawId = rawId.slice("thread_".length);
      }
      chips.push({
        kind: "thread",
        label: cleanLabel.length > 0 ? cleanLabel : "Thread",
        targetThreadId: rawId,
      });
      return "";
    }
    if (href.indexOf("/v1/review-comment/") >= 0) {
      chips.push({
        kind: "review-comment",
        label: cleanLabel.length > 0 ? cleanLabel : "Review comment",
        targetThreadId: "",
      });
      return "";
    }
    if (href.indexOf("/v1/file/") >= 0 || href.indexOf("/v1/mention/") >= 0) {
      chips.push({
        kind: "file",
        label: cleanLabel.length > 0 ? cleanLabel : "File",
        targetThreadId: "",
      });
      return "";
    }
    if (href.indexOf("/v1/image/") >= 0) {
      return "";
    }
    return cleanLabel;
  });

  // 3. Extract leading `> ...` markdown blockquote lines.
  const lines: string[] = working.split(/\r?\n/);
  const quoteLines: string[] = [];
  const bodyLines: string[] = [];
  let inLeadingQuote: boolean = true;
  for (let i: number = 0; i < lines.length; i++) {
    const line: string = lines[i];
    const trimmed: string = line.trim();
    if (inLeadingQuote && trimmed.length === 0 && quoteLines.length === 0) {
      continue;
    }
    if (inLeadingQuote && trimmed.startsWith(">")) {
      const stripped: string = trimmed.replace(/^>\s?/, "").trim();
      if (stripped.length > 0) {
        quoteLines.push(stripped);
      }
      continue;
    }
    if (inLeadingQuote && trimmed.length === 0 && quoteLines.length > 0) {
      inLeadingQuote = false;
      continue;
    }
    inLeadingQuote = false;
    bodyLines.push(line);
  }
  if (quoteLines.length > 0) {
    quotes.push({ quote: quoteLines.join("\n"), comment: "" });
  }
  return {
    quotes: quotes,
    chips: chips,
    body: bodyLines.join("\n").replace(/\s{2,}/g, " ").trim(),
  };
}
