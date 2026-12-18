export const PENDING_THREAD_PROMPT_LINK_KEY: string = 't3PendingThreadPromptLink';
export const THREAD_PROMPT_LINK_TIMEOUT_MS: number = 30_000;
const MAX_PROMPT_LENGTH: number = 8000;
const MAX_URI_LENGTH: number = 100000;
const KEY: RegExp = /^[A-Za-z0-9._:-]{1,180}$/;
const HIDDEN_TEXT: RegExp =
  /[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F-\u009F\u00AD\u034F\u061C\u115F\u1160\u17B4\u17B5\u180B-\u180F\u200B-\u200F\u202A-\u202E\u2060-\u206F\u3164\uFE00-\uFE0F\uFEFF\uFFA0\uFFF0-\uFFFB]/u;

export interface ThreadPromptLink {
  environmentId: string;
  threadId: string;
  prompt: string;
}

export interface PendingThreadPromptLink {
  link: ThreadPromptLink;
  deadline: number;
}

function isKey(value: string): boolean {
  return KEY.test(value) && value !== '.' && value !== '..';
}

export function checkedPrompt(value: string): string | null {
  if (value.length > MAX_PROMPT_LENGTH || HIDDEN_TEXT.test(value)) {
    return null;
  }
  const normalized: string = value.replace(/\r\n?|[\u2028\u2029]/g, '\n');
  for (const unit of Array.from(normalized)) {
    const code: number = unit.codePointAt(0) ?? 0;
    if ((code >= 0x1BCA0 && code <= 0x1BCA3) || (code >= 0x1D173 && code <= 0x1D17A) ||
      (code >= 0xE0000 && code <= 0xE0FFF) || (code >= 0xD800 && code <= 0xDFFF)) {
      return null;
    }
  }
  const text: string = normalized.trim();
  return text.length > 0 ? text : null;
}

/** Exact custom app-URI subset emitted by upstream promptLinkDeepLink(). No hosted domain association. */
export function decodeThreadPromptLink(uri: string): ThreadPromptLink | null {
  if (uri.length === 0 || uri.length > MAX_URI_LENGTH || uri.includes('#') || /[\u0000-\u001F\u007F]/.test(uri)) {
    return null;
  }
  const match = /^t3code:\/\/threads\/([^/?]+)\/([^/?]+)\?prompt=([^&]*)$/.exec(uri);
  if (match === null) {
    return null;
  }
  try {
    const environmentId: string = decodeURIComponent(match[1]);
    const threadId: string = decodeURIComponent(match[2]);
    const decodedPrompt: string = decodeURIComponent(match[3].replace(/\+/g, ' '));
    const prompt: string | null = checkedPrompt(decodedPrompt);
    if (!isKey(environmentId) || !isKey(threadId) || prompt === null) {
      return null;
    }
    return { environmentId: environmentId, threadId: threadId, prompt: prompt };
  } catch (_caught) {
    return null;
  }
}

export function exactPromptLinkTarget(link: ThreadPromptLink, environmentId: string, threadId: string): boolean {
  return isKey(environmentId) && isKey(threadId) &&
    link.environmentId === environmentId && link.threadId === threadId;
}

export function decodePendingThreadPromptLink(raw: string, now: number): ThreadPromptLink | null {
  if (raw.length === 0 || raw.length > MAX_URI_LENGTH + 1024) {
    return null;
  }
  try {
    const item: PendingThreadPromptLink = JSON.parse(raw) as PendingThreadPromptLink;
    if (item === null || typeof item !== 'object' || item.link === null || typeof item.link !== 'object' ||
      typeof item.deadline !== 'number' || !Number.isFinite(item.deadline) ||
      item.deadline <= now || item.deadline - now > THREAD_PROMPT_LINK_TIMEOUT_MS ||
      typeof item.link.environmentId !== 'string' || typeof item.link.threadId !== 'string' ||
      typeof item.link.prompt !== 'string' || !isKey(item.link.environmentId) || !isKey(item.link.threadId) ||
      checkedPrompt(item.link.prompt) !== item.link.prompt) {
      return null;
    }
    return item.link;
  } catch (_caught) {
    return null;
  }
}

/** Leave other sanctioned Want types (pairing and notification data) to their existing handlers. */
export function allowsThreadPromptWantFields(fields: Record<string, Object> | null | undefined): boolean {
  if (fields === undefined || fields === null) {
    return true;
  }
  return Object.keys(fields).every((key: string): boolean => key.startsWith('ohos.'));
}

