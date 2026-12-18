/**
 * User-message quotes and context chips, aligned with iOS ThreadFeed UserMessageContent:
 * `[Assistant quote](t3-citation://…)` and `[label](t3-context://v1/<kind>/<id>)` stay inline
 * where they were written; file quotes move below the bubble as code previews.
 */

export interface MessageContextRecord {
  contextId: string;
  kind: string;
  label: string;
  threadId: string;
  path: string;
  text: string;
  diff: string;
  rangeLabel: string;
  sectionId: string;
  startIndex: number;
  hasPullRequest: boolean;
}

export interface AssistantQuote {
  environmentId: string;
  threadId: string;
  messageId: string;
  text: string;
  comment: string;
  prefix: string;
  suffix: string;
}

/** One inline piece of the bubble: plain text, a context chip, an assistant quote chip, or a line break. */
export interface UserInlinePiece {
  kind: string;
  text: string;
  chipKind: string;
  contextId: string;
  targetThreadId: string;
  unavailable: boolean;
  quote: AssistantQuote | null;
}

export interface UserFileQuote {
  label: string;
  record: MessageContextRecord;
}

export interface UserInlineContent {
  pieces: UserInlinePiece[];
  fileQuotes: UserFileQuote[];
  hasChips: boolean;
}

function str(record: Record<string, Object>, key: string): string {
  const value: Object | undefined = record[key];
  return typeof value === 'string' ? value : '';
}

export function readMessageContextRecords(raw: object[] | undefined): MessageContextRecord[] {
  const out: MessageContextRecord[] = [];
  if (raw === undefined) {
    return out;
  }
  for (let i: number = 0; i < raw.length; i++) {
    const item: Object = raw[i] as Object;
    if (item === null || typeof item !== 'object' || Array.isArray(item)) {
      continue;
    }
    const record: Record<string, Object> = item as Record<string, Object>;
    const contextId: string = str(record, 'contextId');
    if (contextId.length === 0) {
      continue;
    }
    const startIndex: Object | undefined = record['startIndex'];
    const pullRequest: Object | undefined = record['pullRequest'];
    out.push({
      contextId: contextId,
      kind: str(record, 'kind'),
      label: str(record, 'label'),
      threadId: str(record, 'threadId'),
      path: str(record, 'path'),
      text: str(record, 'text'),
      diff: str(record, 'diff'),
      rangeLabel: str(record, 'rangeLabel'),
      sectionId: str(record, 'sectionId'),
      startIndex: typeof startIndex === 'number' ? startIndex : 0,
      hasPullRequest: pullRequest !== undefined && pullRequest !== null,
    });
  }
  return out;
}

export function findContextRecord(records: MessageContextRecord[], contextId: string): MessageContextRecord | null {
  for (let i: number = 0; i < records.length; i++) {
    if (records[i].contextId === contextId) {
      return records[i];
    }
  }
  return null;
}

function piece(kind: string, text: string): UserInlinePiece {
  return {
    kind: kind,
    text: text,
    chipKind: '',
    contextId: '',
    targetThreadId: '',
    unavailable: false,
    quote: null,
  };
}

function decodeParam(href: string, name: string): string {
  const q: number = href.indexOf('?');
  if (q < 0) {
    return '';
  }
  const pairs: string[] = href.substring(q + 1).split('&');
  for (let i: number = 0; i < pairs.length; i++) {
    const eq: number = pairs[i].indexOf('=');
    if (eq < 0 || pairs[i].substring(0, eq) !== name) {
      continue;
    }
    const raw: string = pairs[i].substring(eq + 1).replace(/\+/g, ' ');
    try {
      return decodeURIComponent(raw);
    } catch (_caught) {
      return raw;
    }
  }
  return '';
}

export function parseAssistantQuoteHref(href: string): AssistantQuote | null {
  const prefix: string = 't3-citation://v1/';
  if (!href.startsWith(prefix) || href.indexOf('#') >= 0) {
    return null;
  }
  const path: string = href.substring(prefix.length).split('?')[0];
  const parts: string[] = path.split('/');
  if (parts.length !== 3) {
    return null;
  }
  const decode = (value: string): string => {
    try {
      return decodeURIComponent(value);
    } catch (_caught) {
      return '';
    }
  };
  const environmentId: string = decode(parts[0]);
  const threadId: string = decode(parts[1]);
  const messageId: string = decode(parts[2]);
  if ([environmentId, threadId, messageId].some((id: string): boolean =>
    id.length === 0 || id.length > 4096 || id !== id.trim())) {
    return null;
  }
  return {
    environmentId: environmentId,
    threadId: threadId,
    messageId: messageId,
    text: decodeParam(href, 'text'),
    comment: decodeParam(href, 'comment'),
    prefix: decodeParam(href, 'prefix'),
    suffix: decodeParam(href, 'suffix'),
  };
}

/** shared assistantCitationLabel: the comment, else the quoted text, flattened and cut at 64. */
export function assistantQuoteLabel(quote: AssistantQuote): string {
  const source: string = quote.comment.trim().length > 0 ? quote.comment : quote.text;
  const flat: string = source.replace(/\s+/g, ' ').trim();
  if (flat.length === 0) {
    return 'Assistant quote';
  }
  if (flat.length <= 64) {
    return flat;
  }
  let end: number = 64;
  const previous: number = flat.charCodeAt(end - 1);
  const next: number = flat.charCodeAt(end);
  if (previous >= 0xd800 && previous <= 0xdbff && next >= 0xdc00 && next <= 0xdfff) {
    end -= 1;
  }
  return `${flat.substring(0, end)}…`;
}

/** iOS reviewCommentChipLabel without localization: the label already carries its range. */
function reviewChipLabel(label: string, record: MessageContextRecord): string {
  return label;
}

const LINK_RE: RegExp = /(!?)\[([^[\]\n]{0,512})\]\(((?:t3-citation|t3-context|t3):\/\/[^\s)]+)\)/g;
const CONTEXT_HREF_RE: RegExp = /^t3-context:\/\/v1\/([a-z][a-z0-9-]{0,39})\/([a-z0-9_-]{1,128})$/i;

interface LinkMatch {
  start: number;
  end: number;
  image: boolean;
  label: string;
  href: string;
}

function collectLinks(text: string): LinkMatch[] {
  const out: LinkMatch[] = [];
  const re: RegExp = new RegExp(LINK_RE.source, 'g');
  let m: RegExpExecArray | null = re.exec(text);
  while (m !== null) {
    out.push({
      start: m.index,
      end: m.index + m[0].length,
      image: m[1] === '!',
      label: m[2],
      href: m[3],
    });
    m = re.exec(text);
  }
  return out;
}

function isFileQuote(record: MessageContextRecord | null): boolean {
  return record !== null && record.kind === 'review-comment' && !record.hasPullRequest &&
    record.sectionId.startsWith('file:') && record.text.trim().length === 0;
}

function pushText(pieces: UserInlinePiece[], text: string): void {
  if (text.length > 0) {
    pieces.push(piece('text', text));
  }
}

/**
 * Builds the inline pieces. Without context records (older servers), a context link keeps its
 * label as a chip rather than being dropped.
 */
export function buildUserInlineContent(
  text: string,
  records: MessageContextRecord[],
  hasContext: boolean,
): UserInlineContent {
  const links: LinkMatch[] = collectLinks(text);
  const pieces: UserInlinePiece[] = [];
  const fileQuotes: UserFileQuote[] = [];
  let cursor: number = 0;
  let hasChips: boolean = false;
  for (let i: number = 0; i < links.length; i++) {
    const link: LinkMatch = links[i];
    if (link.href.startsWith('t3-citation://')) {
      const quote: AssistantQuote | null = parseAssistantQuoteHref(link.href);
      if (quote === null) {
        continue;
      }
      pushText(pieces, text.substring(cursor, link.start));
      const chip: UserInlinePiece = piece('quote', assistantQuoteLabel(quote));
      chip.chipKind = 'citation';
      chip.quote = quote;
      pieces.push(chip);
      hasChips = true;
      cursor = link.end;
      continue;
    }
    const parsed: RegExpExecArray | null = CONTEXT_HREF_RE.exec(link.href.replace(/^t3:\/\//, 't3-context://'));
    if (parsed === null) {
      continue;
    }
    const kind: string = parsed[1];
    const contextId: string = parsed[2];
    const record: MessageContextRecord | null = findContextRecord(records, contextId);
    pushText(pieces, text.substring(cursor, link.start));
    cursor = link.end;
    if (kind === 'review-comment' && isFileQuote(record) && record !== null) {
      if (text.charAt(cursor) === ' ' && (pieces.length === 0 || pieces[pieces.length - 1].text.endsWith(' '))) {
        cursor += 1;
      }
      fileQuotes.push({ label: record.label.length > 0 ? record.label : link.label.trim(), record: record });
      continue;
    }
    // iOS rewrites every context reference, the image ones included, to a [label](t3-context://…) chip
    // (ThreadFeed.tsx:3007-3014); the image itself still shows above the bubble.
    const available: boolean = record !== null || !hasContext;
    let label: string = link.label.trim();
    if (record !== null && record.kind === 'review-comment' && record.rangeLabel.length > 0) {
      label = reviewChipLabel(label, record);
    }
    if (label.length === 0) {
      label = record !== null && record.label.length > 0 ? record.label : kind;
    }
    const chip: UserInlinePiece = piece('chip', available ? label : `${label} (unavailable)`);
    chip.chipKind = kind;
    chip.contextId = contextId;
    chip.unavailable = !available;
    if (record !== null && kind === 'thread') {
      chip.targetThreadId = record.threadId;
    }
    pieces.push(chip);
    hasChips = true;
  }
  pushText(pieces, text.substring(cursor));
  return { pieces: pieces, fileQuotes: fileQuotes, hasChips: hasChips };
}

/** Splits text pieces on whitespace and line breaks so chips flow inline with the words. */
export function flowPieces(pieces: UserInlinePiece[]): UserInlinePiece[] {
  const out: UserInlinePiece[] = [];
  for (let i: number = 0; i < pieces.length; i++) {
    const p: UserInlinePiece = pieces[i];
    if (p.kind !== 'text') {
      out.push(p);
      continue;
    }
    const lines: string[] = p.text.split('\n');
    for (let l: number = 0; l < lines.length; l++) {
      if (l > 0) {
        out.push(piece('break', ''));
      }
      const words: string[] = lines[l].split(/(\s+)/);
      for (let w: number = 0; w < words.length; w++) {
        if (words[w].length > 0 && words[w].trim().length > 0) {
          out.push(piece('text', words[w]));
        }
      }
    }
  }
  return out;
}

/** Lines of a file quote preview, numbered from its range label (iOS fileQuotePreview). */
export function fileQuoteLines(record: MessageContextRecord): string[][] {
  const match: RegExpExecArray | null = /^L(\d+)/.exec(record.rangeLabel);
  const first: number = match !== null ? parseInt(match[1], 10) : record.startIndex + 1;
  const lines: string[] = record.diff.split(/\r?\n/, 2);
  const out: string[][] = [];
  for (let i: number = 0; i < lines.length; i++) {
    out.push([`${first + i}`, lines[i]]);
  }
  return out;
}

/** Sheet body lines for a context record, by kind. */
export function contextSheetFields(record: MessageContextRecord | null): string[][] {
  if (record === null) {
    return [];
  }
  const fields: string[][] = [];
  const add = (label: string, value: string): void => {
    if (value.length > 0) {
      fields.push([label, value]);
    }
  };
  if (record.kind === 'review-comment') {
    add('Comment', record.text);
    add('Diff', record.diff);
  } else if (record.kind === 'mention' || record.kind === 'file') {
    add('Path', record.path);
  } else if (record.kind === 'response') {
    add('Response', record.label);
  } else {
    add('Details', record.text.length > 0 ? record.text : record.label);
  }
  return fields;
}
