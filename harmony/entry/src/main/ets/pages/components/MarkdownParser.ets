export type MarkdownBlockKind = 'paragraph' | 'heading' | 'code' | 'blockquote' | 'list' | 'table';

export interface MarkdownInlineSpan {
  text: string;
  isCode: boolean;
  isBold: boolean;
}

export type TableAlign = 'left' | 'center' | 'right';

export interface MarkdownBlock {
  kind: MarkdownBlockKind;
  text: string;
  language: string;
  level: number;
  items: string[];
  headers: string[];
  aligns: TableAlign[];
  rows: string[][];
}

/**
 * Parses inline `code` and **bold** spans without external regex engine quirks.
 */
export function parseInlineSpans(input: string): MarkdownInlineSpan[] {
  const spans: MarkdownInlineSpan[] = [];
  if (input.length === 0) {
    return spans;
  }

  let cursor: number = 0;
  let plainBuffer: string = '';

  const flushPlain = (): void => {
    if (plainBuffer.length > 0) {
      spans.push({ text: plainBuffer, isCode: false, isBold: false });
      plainBuffer = '';
    }
  };

  while (cursor < input.length) {
    const ch: string = input.charAt(cursor);
    if (ch === '`') {
      const endCode: number = input.indexOf('`', cursor + 1);
      if (endCode > cursor + 1) {
        flushPlain();
        spans.push({
          text: input.substring(cursor + 1, endCode),
          isCode: true,
          isBold: false,
        });
        cursor = endCode + 1;
        continue;
      }
    }
    if (ch === '*' && cursor + 1 < input.length && input.charAt(cursor + 1) === '*') {
      const endBold: number = input.indexOf('**', cursor + 2);
      if (endBold > cursor + 2) {
        flushPlain();
        spans.push({
          text: input.substring(cursor + 2, endBold),
          isCode: false,
          isBold: true,
        });
        cursor = endBold + 2;
        continue;
      }
    }
    plainBuffer += ch;
    cursor += 1;
  }
  flushPlain();
  return spans;
}

function isHeadingLine(trimmed: string): number {
  if (trimmed.startsWith('### ')) {
    return 3;
  }
  if (trimmed.startsWith('## ')) {
    return 2;
  }
  if (trimmed.startsWith('# ')) {
    return 1;
  }
  return 0;
}

function isListLine(trimmed: string): boolean {
  if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
    return true;
  }
  const dotIdx: number = trimmed.indexOf('. ');
  if (dotIdx > 0 && dotIdx <= 3) {
    const prefix: string = trimmed.substring(0, dotIdx);
    for (let i: number = 0; i < prefix.length; i++) {
      const code: number = prefix.charCodeAt(i);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }
  return false;
}

/** ArkTS rejects inline object types, so the separator result is a declared interface. */
export interface TableSeparatorInfo {
  count: number;
  aligns: TableAlign[];
}

/**
 * Parses a table separator line like |---|:--:|---| and returns column count + alignments.
 * Accepts an optional trailing pipe (`|---|---` and `|---|` both work).
 */
function parseTableSeparator(line: string): TableSeparatorInfo | null {
  const trimmed: string = line.trim();
  let inner: string;
  if (trimmed.startsWith('|')) {
    inner = trimmed.endsWith('|')
      ? trimmed.substring(1, trimmed.length - 1)
      : trimmed.substring(1);
  } else {
    // GFM also allows the leading pipe to be omitted, but a one-column separator
    // would turn any paragraph followed by "---" into a table.
    if (!trimmed.includes('|')) {
      return null;
    }
    inner = trimmed.endsWith('|')
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
  }
  const parts: string[] = inner.split('|');
  const aligns: TableAlign[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const cell: string = parts[i].trim();
    if (cell.length === 0) {
      return null;
    }
    let hasDash: boolean = false;
    let leftColon: boolean = false;
    let rightColon: boolean = false;
    for (let j: number = 0; j < cell.length; j++) {
      const ch: string = cell.charAt(j);
      if (ch === '-') {
        hasDash = true;
      } else if (ch === ':') {
        if (j === 0) {
          leftColon = true;
        }
        if (j === cell.length - 1) {
          rightColon = true;
        }
      } else {
        // Only `-` and `:` are allowed in a separator cell.
        return null;
      }
    }
    // GFM requires at least one dash per column.
    if (!hasDash) {
      return null;
    }
    if (leftColon && rightColon) {
      aligns.push('center');
    } else if (rightColon) {
      aligns.push('right');
    } else {
      aligns.push('left');
    }
  }
  return { count: aligns.length, aligns: aligns };
}

/**
 * Splits a table row like | cell1 | cell2 | into cells, handling escaped \|.
 * The leading pipe is optional - GFM also allows "cell1 | cell2" - but a pipe-less
 * row has to carry at least one pipe to be a row at all. A trailing pipe is optional.
 */
function splitTableRow(line: string): string[] {
  const trimmed: string = line.trim();
  let inner: string;
  if (trimmed.startsWith('|')) {
    inner = trimmed.endsWith('|')
      ? trimmed.substring(1, trimmed.length - 1)
      : trimmed.substring(1);
  } else {
    if (!trimmed.includes('|')) {
      return [];
    }
    inner = trimmed.endsWith('|')
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
  }
  const cells: string[] = [];
  let buffer: string = '';
  let escaped: boolean = false;
  for (let i: number = 0; i < inner.length; i++) {
    const ch: string = inner.charAt(i);
    if (escaped) {
      buffer += ch;
      escaped = false;
    } else if (ch === '\\' && i + 1 < inner.length && inner.charAt(i + 1) === '|') {
      escaped = true;
    } else if (ch === '|') {
      cells.push(buffer.trim());
      buffer = '';
    } else {
      buffer += ch;
    }
  }
  cells.push(buffer.trim());
  return cells;
}

/**
 * Splits assistant Markdown into fenced code blocks, headings, blockquotes, lists, and paragraphs.
 */
export function parseMarkdownBlocks(rawText: string): MarkdownBlock[] {
  const normalized: string = rawText.replace(/\r\n/g, '\n');
  const lines: string[] = normalized.split('\n');
  const blocks: MarkdownBlock[] = [];

  let i: number = 0;
  let paragraphLines: string[] = [];

  const flushParagraph = (): void => {
    if (paragraphLines.length > 0) {
      blocks.push({
        kind: 'paragraph',
        text: paragraphLines.join('\n'),
        language: '',
        level: 0,
        items: [],
        headers: [],
        aligns: [],
        rows: [],
      });
      paragraphLines = [];
    }
  };

  while (i < lines.length) {
    const line: string = lines[i];
    const trimmed: string = line.trim();

    // Try table: header | sep | rows. GFM allows the leading pipe to be omitted, but
    // only a header with at least two columns may start such a table.
    const headerHasPipe: boolean = trimmed.includes('|');
    if ((trimmed.startsWith('|') || headerHasPipe) && i + 1 < lines.length) {
      const nextLine: string = lines[i + 1].trim();
      const sepInfo: TableSeparatorInfo | null = parseTableSeparator(nextLine);
      if (sepInfo !== null && (trimmed.startsWith('|') || sepInfo.count > 1)) {
        flushParagraph();
        const headers: string[] = splitTableRow(trimmed);
        if (headers.length === sepInfo.count) {
          const rows: string[][] = [];
          i += 2;
          while (i < lines.length && lines[i].trim().length > 0 &&
            (trimmed.startsWith('|') ? lines[i].trim().startsWith('|') : lines[i].trim().includes('|'))) {
            const rowCells: string[] = splitTableRow(lines[i]);
            const paddedRow: string[] = [];
            for (let j: number = 0; j < sepInfo.count; j++) {
              paddedRow.push(j < rowCells.length ? rowCells[j] : '');
            }
            rows.push(paddedRow);
            i += 1;
          }
          blocks.push({
            kind: 'table',
            text: '',
            language: '',
            level: 0,
            items: [],
            headers: headers,
            aligns: sepInfo.aligns,
            rows: rows,
          });
          continue;
        }
      }
    }

    if (trimmed.startsWith('```')) {
      flushParagraph();
      const language: string = trimmed.substring(3).trim();
      const codeLines: string[] = [];
      i += 1;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.push(lines[i]);
        i += 1;
      }
      if (i < lines.length && lines[i].trim().startsWith('```')) {
        i += 1;
      }
      blocks.push({
        kind: 'code',
        text: codeLines.join('\n'),
        language: language,
        level: 0,
        items: [],
        headers: [],
        aligns: [],
        rows: [],
      });
      continue;
    }

    if (trimmed.length === 0) {
      flushParagraph();
      i += 1;
      continue;
    }

    const headingLevel: number = isHeadingLine(trimmed);
    if (headingLevel > 0) {
      flushParagraph();
      blocks.push({
        kind: 'heading',
        text: trimmed.substring(headingLevel + 1).trim(),
        language: '',
        level: headingLevel,
        items: [],
        headers: [],
        aligns: [],
        rows: [],
      });
      i += 1;
      continue;
    }

    if (trimmed.startsWith('>')) {
      flushParagraph();
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        const qTrim: string = lines[i].trim();
        quoteLines.push(qTrim.startsWith('> ') ? qTrim.substring(2) : qTrim.substring(1).trim());
        i += 1;
      }
      blocks.push({
        kind: 'blockquote',
        text: quoteLines.join('\n'),
        language: '',
        level: 0,
        items: [],
        headers: [],
        aligns: [],
        rows: [],
      });
      continue;
    }

    if (isListLine(trimmed)) {
      flushParagraph();
      const listItems: string[] = [];
      while (i < lines.length && isListLine(lines[i].trim())) {
        const lTrim: string = lines[i].trim();
        if (lTrim.startsWith('- ') || lTrim.startsWith('* ')) {
          listItems.push(`•  ${lTrim.substring(2)}`);
        } else {
          listItems.push(lTrim);
        }
        i += 1;
      }
      blocks.push({
        kind: 'list',
        text: '',
        language: '',
        level: 0,
        items: listItems,
        headers: [],
        aligns: [],
        rows: [],
      });
      continue;
    }

    paragraphLines.push(line);
    i += 1;
  }

  flushParagraph();
  return blocks;
}
