import {
  ComponentBuilderContext,
  Descriptor,
  RNComponentContext,
  RNViewBase,
} from '@rnoh/react-native-openharmony';

export const ENRICHED_MARKDOWN_TEXT_NAME: string = 'EnrichedMarkdownText';
export const ENRICHED_MARKDOWN_NAME: string = 'EnrichedMarkdown';

interface MdBlockStyle {
  fontSize?: number;
  lineHeight?: number;
  color?: number | string;
  backgroundColor?: number | string;
  borderColor?: number | string;
  borderRadius?: number;
  padding?: number;
  marginTop?: number;
  marginBottom?: number;
}

interface MdStyleProp {
  paragraph?: MdBlockStyle;
  h1?: MdBlockStyle;
  h2?: MdBlockStyle;
  h3?: MdBlockStyle;
  h4?: MdBlockStyle;
  codeBlock?: MdBlockStyle;
  code?: MdBlockStyle;
  link?: MdBlockStyle;
  blockquote?: MdBlockStyle;
  list?: MdBlockStyle;
}

interface EnrichedMarkdownRawProps {
  markdown?: string;
  markdownStyle?: MdStyleProp;
  selectable?: boolean;
  numberOfLines?: number;
}

interface MdInlineRun {
  kind: 'text' | 'bold' | 'italic' | 'code' | 'link';
  text: string;
  url: string;
  bold?: boolean;
  badge?: 'file' | 'thread';
}

interface LinkPressPayload { url: string; }

interface MdTableLayoutCache {
  widths: number[];
}

interface MdBlock {
  kind: 'paragraph' | 'heading' | 'code' | 'quote' | 'list' | 'hr' | 'table' | 'image';
  level: number;
  lang: string;
  marker: string;
  rawText: string;
  runs: MdInlineRun[];
  tableHeaders?: string[];
  tableRows?: string[][];
  tableAlignments?: string[];
  imageUrl?: string;
  imageAlt?: string;
}

function rnColorToHex(value: number | string | undefined, fallback: string): string {
  if (typeof value === 'string' && value.length > 0) {
    return value;
  }
  if (typeof value === 'number' && Number.isFinite(value)) {
    const u = value >>> 0;
    const hex = u.toString(16).padStart(8, '0');
    return '#' + hex;
  }
  return fallback;
}

function isDarkTextColor(hex: string): boolean {
  const clean = hex.startsWith('#') ? hex.slice(1) : hex;
  const rgb = clean.length === 8 ? clean.slice(2) : clean;
  if (rgb.length !== 6) return false;
  const r = Number.parseInt(rgb.slice(0, 2), 16);
  const g = Number.parseInt(rgb.slice(2, 4), 16);
  const b = Number.parseInt(rgb.slice(4, 6), 16);
  if (!Number.isFinite(r) || !Number.isFinite(g) || !Number.isFinite(b)) return false;
  return (r * 299 + g * 587 + b * 114) / 1000 > 140;
}

function inlineLinkBadge(url: string, label: string): 'file' | 'thread' | undefined {
  const lowerUrl = url.toLowerCase();
  if (/^t3-context:\/\/v\d+\/thread\//.test(lowerUrl) ||
      /^t3-thread:\/\/v[12]\//.test(lowerUrl) ||
      /^t3code:\/\/threads\//.test(lowerUrl)) {
    return 'thread';
  }
  const hasFileExtension: boolean = /\.(?:md|mdx|txt|pdf|docx?|xlsx?|pptx?|ts|tsx|js|jsx|json|ya?ml|toml|rs|py|go|swift|ets)(?::\d+(?::\d+)?)?(?:#.*)?$/i.test(url) ||
    /\.(?:md|mdx|txt|pdf|docx?|xlsx?|pptx?|ts|tsx|js|jsx|json|ya?ml|toml|rs|py|go|swift|ets)$/i.test(label);
  if (/^t3-context:\/\/v\d+\/(?:file|review-comment|citation)\//.test(lowerUrl) || lowerUrl.startsWith('file://') ||
      (!/^[a-z][a-z\d+.-]*:\/\//i.test(url) && hasFileExtension)) {
    return 'file';
  }
  return undefined;
}

function parseInlineRuns(input: string): MdInlineRun[] {
  const runs: MdInlineRun[] = [];
  let i = 0;
  const n = input.length;
  let buf = '';
  const flush = (): void => {
    if (buf.length > 0) {
      runs.push({ kind: 'text', text: buf, url: '' });
      buf = '';
    }
  };
  while (i < n) {
    if (input[i] === '`') {
      // A code span opens with a run of backticks and closes with a run of the same length.
      let openLen = 0;
      while (i + openLen < n && input[i + openLen] === '`') openLen += 1;
      let end = -1;
      let scan = i + openLen;
      while (scan < n) {
        if (input[scan] !== '`') {
          scan += 1;
          continue;
        }
        let closeLen = 0;
        while (scan + closeLen < n && input[scan + closeLen] === '`') closeLen += 1;
        if (closeLen === openLen) {
          end = scan;
          break;
        }
        scan += closeLen;
      }
      if (end > i + openLen) {
        flush();
        let codeText = input.slice(i + openLen, end);
        if (codeText.length > 2 && codeText.startsWith(' ') && codeText.endsWith(' ') && codeText.trim().length > 0) {
          codeText = codeText.slice(1, codeText.length - 1);
        }
        runs.push({ kind: 'code', text: codeText, url: '' });
        i = end + openLen;
        continue;
      }
      buf += input.slice(i, i + openLen);
      i += openLen;
      continue;
    }
    if (input[i] === '*' && i + 1 < n && input[i + 1] === '*') {
      const end = input.indexOf('**', i + 2);
      if (end > i + 2) {
        flush();
        const nestedRuns = parseInlineRuns(input.slice(i + 2, end));
        for (const nested of nestedRuns) {
          if (nested.kind === 'code') {
            runs.push(nested);
          } else {
            runs.push({
              kind: nested.kind,
              text: nested.text,
              url: nested.url,
              bold: true,
              badge: nested.badge,
            });
          }
        }
        i = end + 2;
        continue;
      }
    }
    if (input[i] === '[') {
      let closeBracket = -1;
      for (let j = i + 1; j < n; j++) {
        if (input[j] === '\\' && j + 1 < n) {
          j += 1;
          continue;
        }
        if (input[j] === ']') {
          closeBracket = j;
          break;
        }
      }
      if (closeBracket > i + 1 && closeBracket + 1 < n && input[closeBracket + 1] === '(') {
        const closeParen = input.indexOf(')', closeBracket + 2);
        if (closeParen > closeBracket + 2) {
          flush();
          const rawLabel = input.slice(i + 1, closeBracket);
          const unescapedLabel = rawLabel.replace(/\\([\[\]])/g, '$1');
          const url = input.slice(closeBracket + 2, closeParen);
          runs.push({
            kind: 'link',
            text: unescapedLabel,
            url,
            badge: inlineLinkBadge(url, unescapedLabel),
          });
          i = closeParen + 1;
          continue;
        }
      }
    }
    if (input[i] === '*' && (i + 1 >= n || input[i + 1] !== '*')) {
      const end = input.indexOf('*', i + 1);
      if (end > i + 1) {
        flush();
        runs.push({ kind: 'italic', text: input.slice(i + 1, end), url: '' });
        i = end + 1;
        continue;
      }
    }
    buf += input[i];
    i += 1;
  }
  flush();
  if (runs.length === 0) {
    runs.push({ kind: 'text', text: '', url: '' });
  }
  return runs;
}

function parseMarkdownBlocks(markdown: string): MdBlock[] {
  const blocks: MdBlock[] = [];
  if (!markdown || markdown.length === 0) {
    return blocks;
  }
  const lines = markdown.replace(/\r\n/g, '\n').split('\n');
  let i = 0;
  let paraLines: string[] = [];
  const flushPara = (): void => {
    if (paraLines.length > 0) {
      const joined = paraLines.join('\n').trim();
      if (joined.length > 0) {
        blocks.push({
          kind: 'paragraph',
          level: 0,
          lang: '',
          marker: '',
          rawText: joined,
          runs: parseInlineRuns(joined),
        });
      }
      paraLines = [];
    }
  };

  while (i < lines.length) {
    const line = lines[i];
    const trimmed = line.trim();

    if (trimmed.startsWith('```')) {
      flushPara();
      const lang = trimmed.slice(3).trim();
      const codeLines: string[] = [];
      i += 1;
      while (i < lines.length && !lines[i].trim().startsWith('```')) {
        codeLines.push(lines[i]);
        i += 1;
      }
      if (i < lines.length) {
        i += 1;
      }
      blocks.push({
        kind: 'code',
        level: 0,
        lang,
        marker: '',
        rawText: codeLines.join('\n'),
        runs: [],
      });
      continue;
    }

    if (trimmed.length === 0) {
      flushPara();
      i += 1;
      continue;
    }

    if (/^([-*_]){3,}$/.test(trimmed)) {
      flushPara();
      blocks.push({ kind: 'hr', level: 0, lang: '', marker: '', rawText: '', runs: [] });
      i += 1;
      continue;
    }

    // Standalone Markdown image block: ![alt](url)
    const imgMatch = /^!\[([^\]]*)\]\(([^)\s]+)(?:\s+"[^"]*")?\)$/.exec(trimmed);
    if (imgMatch !== null) {
      flushPara();
      blocks.push({
        kind: 'image',
        level: 0,
        lang: '',
        marker: '',
        rawText: imgMatch[1],
        runs: [],
        imageAlt: imgMatch[1],
        imageUrl: imgMatch[2],
      });
      i += 1;
      continue;
    }

    // GFM pipe table: header row + separator row (|---|---|) + body rows
    if (
      trimmed.includes('|') &&
      i + 1 < lines.length &&
      /^\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)+\|?$/.test(lines[i + 1].trim())
    ) {
      flushPara();
      // GFM: a pipe inside a code span, or written as \|, does not end a cell; \| becomes |.
      const splitTableRow = (rowLine: string): string[] => {
        let s = rowLine.trim();
        if (s.startsWith('|')) s = s.slice(1);
        if (s.endsWith('|') && !(s.length > 1 && s[s.length - 2] === '\\')) s = s.slice(0, -1);
        const cells: string[] = [];
        let cur = '';
        let inCode = false;
        let codeFence = 0;
        for (let k = 0; k < s.length; k++) {
          const ch = s[k];
          if (ch === '\\' && k + 1 < s.length && s[k + 1] === '|') {
            cur += '|';
            k += 1;
            continue;
          }
          if (ch === '`') {
            // GFM code span: a run of N backticks opens, and the next run of exactly N closes.
            // A double-backtick span (``a|b``) must not toggle twice and split on the inner pipe.
            let run = 1;
            while (k + run < s.length && s[k + run] === '`') run += 1;
            if (!inCode) {
              let close = -1;
              let j = k + run;
              while (j < s.length) {
                if (s[j] !== '`') { j += 1; continue; }
                let r2 = 1;
                while (j + r2 < s.length && s[j + r2] === '`') r2 += 1;
                if (r2 === run) { close = j; break; }
                j += r2;
              }
              if (close >= 0) {
                inCode = true;
                codeFence = run;
              }
            } else if (run === codeFence) {
              inCode = false;
              codeFence = 0;
            }
            cur += s.slice(k, k + run);
            k += run - 1;
            continue;
          }
          if (ch === '|' && !inCode) {
            cells.push(cur.trim());
            cur = '';
            continue;
          }
          cur += ch;
        }
        cells.push(cur.trim());
        return cells;
      };
      const headers = splitTableRow(trimmed);
      const alignments: string[] = splitTableRow(lines[i + 1]).map((cell: string): string => {
        if (cell.endsWith(':')) {
          return cell.startsWith(':') ? 'center' : 'right';
        }
        return 'left';
      });
      i += 2;
      const rows: string[][] = [];
      while (i < lines.length) {
        const rowTrim = lines[i].trim();
        if (rowTrim.length === 0 || !rowTrim.includes('|')) {
          break;
        }
        const cells = splitTableRow(rowTrim);
        while (cells.length < headers.length) cells.push('');
        rows.push(cells.slice(0, headers.length));
        i += 1;
      }
      blocks.push({
        kind: 'table',
        level: 0,
        lang: '',
        marker: '',
        rawText: headers.join(' | '),
        runs: [],
        tableHeaders: headers,
        tableRows: rows,
        tableAlignments: alignments,
      });
      continue;
    }

    const headingMatch = /^(#{1,6})\s+(.*)$/.exec(trimmed);
    if (headingMatch !== null) {
      flushPara();
      const level = headingMatch[1].length;
      const text = headingMatch[2];
      blocks.push({
        kind: 'heading',
        level,
        lang: '',
        marker: '',
        rawText: text,
        runs: parseInlineRuns(text),
      });
      i += 1;
      continue;
    }

    if (trimmed.startsWith('> ')) {
      flushPara();
      const qLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        qLines.push(lines[i].trim().replace(/^>\s?/, ''));
        i += 1;
      }
      const qText = qLines.join('\n');
      blocks.push({
        kind: 'quote',
        level: 0,
        lang: '',
        marker: '',
        rawText: qText,
        runs: parseInlineRuns(qText),
      });
      continue;
    }

    const ulMatch = /^[-*+]\s+(.*)$/.exec(trimmed);
    if (ulMatch !== null) {
      flushPara();
      const text = ulMatch[1];
      blocks.push({
        kind: 'list',
        level: 0,
        lang: '',
        marker: '•',
        rawText: text,
        runs: parseInlineRuns(text),
      });
      i += 1;
      continue;
    }

    const olMatch = /^(\d+\.)\s+(.*)$/.exec(trimmed);
    if (olMatch !== null) {
      flushPara();
      const text = olMatch[2];
      blocks.push({
        kind: 'list',
        level: 0,
        lang: '',
        marker: olMatch[1],
        rawText: text,
        runs: parseInlineRuns(text),
      });
      i += 1;
      continue;
    }

    paraLines.push(line);
    i += 1;
  }
  flushPara();
  return blocks;
}

@Component
export struct OriginalEnrichedMarkdownView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private blocks: MdBlock[] = [];
  @State private textColor: string = '#E5E7EB';
  @State private mutedColor: string = '#9CA3AF';
  @State private linkColor: string = '#60A5FA';
  @State private codeBg: string = '#1E1F24';
  @State private codeBorder: string = '#2E313A';
  @State private codeTextColor: string = '#E5E7EB';
  @State private inlineCodeBg: string = '#2A2D36';
  @State private quoteBorder: string = '#4B5563';
  @State private baseFontSize: number = 15;
  @State private baseLineHeight: number = 22;
  @State private codeFontSize: number = 13;
  @State private maxLines: number = 0;
  @State private selectable: boolean = true;
  private tableLayoutCache: MdTableLayoutCache[] = [];
  private tableCacheMarkdown: string = '';
  private tableCacheFontSize: number = 0;
  private lastMarkdown: string = '';
  private componentName: string = 'EnrichedMarkdownText';
  private contentHash: number = 0;
  private lastReportedHash: number = -1;
  private lastReportedHeight: number = 0;
  private unregisterDescriptor?: () => void;

  private computeContentHash(md: string): number {
    let h: number = 2166136261;
    let newlines: number = 0;
    let nonAscii: number = 0;
    for (let i = 0; i < md.length; i += 1) {
      const c = md.charCodeAt(i);
      if (c === 10) {
        newlines += 1;
      } else if (c >= 0x20 && c < 0x7F) {
        h = Math.imul((h ^ c) >>> 0, 16777619) >>> 0;
      } else if (c < 0xD800 || c > 0xDFFF || c <= 0xDBFF) {
        nonAscii += 1;
      }
    }
    const mixed = ((h ^ Math.imul(newlines, 2654435761) ^ Math.imul(nonAscii, 2246822519)) >>> 0) & 0x7FFFFFFF;
    return mixed;
  }

  private applyDescriptor(desc: Descriptor | undefined): void {
    if (!desc || !desc.rawProps) {
      return;
    }
    if (typeof desc.type === 'string' && desc.type.length > 0) {
      this.componentName = desc.type;
    }
    const raw: EnrichedMarkdownRawProps = desc.rawProps as EnrichedMarkdownRawProps;
    const md: string = typeof raw.markdown === 'string' ? raw.markdown : '';
    if (md !== this.lastMarkdown || (this.blocks.length === 0 && md.length > 0)) {
      this.lastMarkdown = md;
      this.tableLayoutCache = [];
      this.contentHash = this.computeContentHash(md);
      this.blocks = parseMarkdownBlocks(md);
    }
    this.selectable = raw.selectable !== false;
    this.maxLines = typeof raw.numberOfLines === 'number' && raw.numberOfLines > 0 ? raw.numberOfLines : 0;

    const style = raw.markdownStyle;
    if (style) {
      const p = style.paragraph;
      if (p) {
        if (typeof p.fontSize === 'number' && p.fontSize > 0) this.baseFontSize = p.fontSize;
        if (typeof p.lineHeight === 'number' && p.lineHeight > 0) this.baseLineHeight = p.lineHeight;
        this.textColor = rnColorToHex(p.color, this.textColor);
      }
      const dark = isDarkTextColor(this.textColor);
      this.mutedColor = dark ? '#9CA3AF' : '#6B7280';
      this.linkColor = rnColorToHex(style.link?.color, dark ? '#60A5FA' : '#2563EB');
      this.codeBg = rnColorToHex(style.codeBlock?.backgroundColor, dark ? '#1C1D22' : '#F3F4F6');
      this.codeBorder = rnColorToHex(style.codeBlock?.borderColor, dark ? '#2D3039' : '#E5E7EB');
      this.codeTextColor = rnColorToHex(style.codeBlock?.color, this.textColor);
      if (typeof style.codeBlock?.fontSize === 'number' && style.codeBlock.fontSize > 0) {
        this.codeFontSize = style.codeBlock.fontSize;
      }
      this.inlineCodeBg = rnColorToHex(style.code?.backgroundColor, dark ? '#2A2D36' : '#E5E7EB');
      this.quoteBorder = rnColorToHex(style.blockquote?.borderColor, dark ? '#4B5563' : '#D1D5DB');
    }
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor(this.tag));
    this.unregisterDescriptor = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (desc: Descriptor) => {
        this.applyDescriptor(desc);
      },
    );
  }

  aboutToDisappear(): void {
    if (this.unregisterDescriptor) {
      this.unregisterDescriptor();
      this.unregisterDescriptor = undefined;
    }
  }

  private emitLinkPress(url: string): void {
    if (!url || url.length === 0) return;
    const payload: LinkPressPayload = { url };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'linkPress', payload);
  }

  private headingFontSize(level: number): number {
    if (level <= 1) return this.baseFontSize + 7;
    if (level === 2) return this.baseFontSize + 5;
    if (level === 3) return this.baseFontSize + 3;
    return this.baseFontSize + 1;
  }

  // iOS TableContainerView.m:214-240: each column takes the widest cell across all rows.
  // iOS TableContainerView.m:100-118 renders the cell's inline nodes into an attributed
  // string and measures that, so Markdown markers are not part of the width.
  private tableCellWidth(text: string, header: boolean): number {
    const horizontalPadding: number = 20;
    const fontSize: number = Math.max(12, this.baseFontSize - 1);
    const runs: MdInlineRun[] = parseInlineRuns(text);
    let measured: number = 0;
    let failed: boolean = false;
    try {
      const ui = this.getUIContext();
      for (const run of runs) {
        const content: string = run.kind === 'code' ? ' ' + run.text + ' ' : run.text;
        if (content.length === 0) continue;
        const bold: boolean = run.kind === 'bold' || run.bold === true || (header && run.kind !== 'code');
        const px: number = ui.getMeasureUtils().measureText({
          textContent: content,
          fontSize: run.kind === 'code' ? Math.max(11, fontSize - 1) : fontSize,
          fontWeight: bold ? FontWeight.Bold : (header ? FontWeight.Medium : FontWeight.Normal),
          fontStyle: run.kind === 'italic' ? FontStyle.Italic : FontStyle.Normal,
          fontFamily: run.kind === 'code' ? 'monospace' : undefined,
        });
        measured += ui.px2vp(px);
      }
    } catch (_err) {
      failed = true;
    }
    const plain: string = runs.map((run: MdInlineRun): string => run.text).join('');
    if (failed || !Number.isFinite(measured) || (measured <= 0 && plain.length > 0)) {
      measured = 0;
      for (let i = 0; i < plain.length; i++) {
        measured += plain.charCodeAt(i) > 0x7f ? fontSize : fontSize * 0.6;
      }
    }
    // Add 1vp for the right-hand border so the measured text does not wrap unnecessarily.
    const padding: number = horizontalPadding + 1;
    return Math.min(Math.max(Math.ceil(measured) + padding, 60), 300 + padding);
  }

  private tableColumnWidths(block: MdBlock, index: number): number[] {
    const fontSize: number = this.baseFontSize;
    if (this.tableCacheMarkdown !== this.lastMarkdown || this.tableCacheFontSize !== fontSize) {
      this.tableLayoutCache = [];
      this.tableCacheMarkdown = this.lastMarkdown;
      this.tableCacheFontSize = fontSize;
    }
    if (index >= 0 && index < this.tableLayoutCache.length) {
      const cached: MdTableLayoutCache | undefined = this.tableLayoutCache[index];
      if (cached !== undefined) return cached.widths;
    }
    const headers: string[] = block.tableHeaders ?? [];
    const widths: number[] = headers.map((cell: string): number => this.tableCellWidth(cell, true));
    for (const row of block.tableRows ?? []) {
      for (let column = 0; column < widths.length && column < row.length; column++) {
        widths[column] = Math.max(widths[column], this.tableCellWidth(row[column], false));
      }
    }
    if (index >= 0) this.tableLayoutCache[index] = { widths: widths };
    return widths;
  }

  private tableTextAlign(block: MdBlock, column: number): TextAlign {
    const alignments: string[] = block.tableAlignments ?? [];
    if (column < alignments.length) {
      if (alignments[column] === 'center') return TextAlign.Center;
      if (alignments[column] === 'right') return TextAlign.End;
    }
    return TextAlign.Start;
  }

  // iOS TableContainerView.m:100-135: cell children go through AttributedRenderer, so inline
  // bold, italic, code and links are styled instead of shown as literal Markdown markers.
  @Builder
  private renderTableCell(cell: string, header: boolean, width: number, align: TextAlign) {
    Text() {
      ForEach(parseInlineRuns(cell), (run: MdInlineRun) => {
        if (run.kind === 'bold') {
          Span(run.text)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor)
            .fontSize(Math.max(12, this.baseFontSize - 1))
        } else if (run.kind === 'italic') {
          Span(run.text)
            .fontStyle(FontStyle.Italic)
            .fontWeight(header ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.textColor)
            .fontSize(Math.max(12, this.baseFontSize - 1))
        } else if (run.kind === 'code') {
          Span(' ' + run.text + ' ')
            .fontFamily('monospace')
            .fontSize(Math.max(11, Math.max(12, this.baseFontSize - 1) - 1))
            .fontColor(this.codeTextColor)
            .textBackgroundStyle({ color: this.inlineCodeBg, radius: 4 })
        } else if (run.kind === 'link') {
          const badgeText: string = run.badge === 'thread' ? 'AI ' : (run.badge === 'file' ? '▤ ' : '');
          Span(badgeText + run.text)
            .fontWeight(run.bold ? FontWeight.Bold : (header ? FontWeight.Medium : FontWeight.Normal))
            .fontColor(run.badge === 'thread' ? '#7C3AED' : this.linkColor)
            .fontSize(Math.max(12, this.baseFontSize - 1))
            .decoration({ type: run.badge ? TextDecorationType.None : TextDecorationType.Underline, color: this.linkColor })
            .textBackgroundStyle({
              color: run.badge === 'thread' ? '#1F172B' : (run.badge === 'file' ? this.inlineCodeBg : Color.Transparent),
              radius: 5,
            })
            .onClick(() => {
              this.emitLinkPress(run.url);
            })
        } else {
          Span(run.text)
            .fontWeight(run.bold ? FontWeight.Bold : (header ? FontWeight.Medium : FontWeight.Normal))
            .fontColor(this.textColor)
            .fontSize(Math.max(12, this.baseFontSize - 1))
        }
      })
    }
    .width(width)
    .flexShrink(0)
    .textAlign(align)
    .padding(header ? { left: 10, right: 10, top: 7, bottom: 7 } : { left: 10, right: 10, top: 6, bottom: 6 })
    .border({ width: { right: 1 }, color: this.codeBorder })
  }

  @Builder
  private renderTable(block: MdBlock, widths: number[]) {
    Scroll() {
      Column() {
        Row() {
          ForEach(block.tableHeaders ?? [], (cell: string, column?: number) => {
            this.renderTableCell(cell, true, widths[column ?? 0], this.tableTextAlign(block, column ?? 0))
          })
        }
        .alignItems(VerticalAlign.Top)
        .backgroundColor(this.codeBg)
        .border({ width: { bottom: 1 }, color: this.codeBorder })

        ForEach(block.tableRows ?? [], (rowCells: string[]) => {
          Row() {
            ForEach(rowCells, (cell: string, column?: number) => {
              this.renderTableCell(cell, false, widths[column ?? 0], this.tableTextAlign(block, column ?? 0))
            })
          }
          .alignItems(VerticalAlign.Top)
          .border({ width: { bottom: 1 }, color: this.codeBorder })
        })
      }
      .alignItems(HorizontalAlign.Start)
      .border({ width: 1, color: this.codeBorder, radius: 8 })
      .clip(true)
    }
    .scrollable(ScrollDirection.Horizontal)
    .align(Alignment.TopStart)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  private renderRuns(runs: MdInlineRun[], fontSize: number, bold: boolean): void {
    Text() {
      ForEach(runs, (run: MdInlineRun) => {
        if (run.kind === 'bold') {
          Span(run.text)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.textColor)
            .fontSize(fontSize)
        } else if (run.kind === 'italic') {
          Span(run.text)
            .fontStyle(FontStyle.Italic)
            .fontColor(this.textColor)
            .fontSize(fontSize)
        } else if (run.kind === 'code') {
          Span(' ' + run.text + ' ')
            .fontFamily('monospace')
            .fontSize(Math.max(11, fontSize - 1))
            .fontColor(this.codeTextColor)
            .textBackgroundStyle({ color: this.inlineCodeBg, radius: 4 })
        } else if (run.kind === 'link') {
          const badgeText: string = run.badge === 'thread' ? 'AI ' : (run.badge === 'file' ? '▤ ' : '');
          Span(badgeText + run.text)
            .fontWeight(run.bold ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(run.badge === 'thread' ? '#7C3AED' : this.linkColor)
            .fontSize(fontSize)
            .decoration({ type: run.badge ? TextDecorationType.None : TextDecorationType.Underline, color: this.linkColor })
            .textBackgroundStyle({
              color: run.badge === 'thread' ? '#1F172B' : (run.badge === 'file' ? this.inlineCodeBg : Color.Transparent),
              radius: 5,
            })
            .onClick(() => {
              this.emitLinkPress(run.url);
            })
        } else {
          Span(run.text)
            .fontWeight(run.bold || bold ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.textColor)
            .fontSize(fontSize)
        }
      })
    }
    .lineHeight(bold ? fontSize * 1.35 : this.baseLineHeight)
    .maxLines(this.maxLines > 0 ? this.maxLines : 10000)
    .textOverflow({ overflow: this.maxLines > 0 ? TextOverflow.Ellipsis : TextOverflow.None })
    .copyOption(this.selectable ? CopyOptions.LocalDevice : CopyOptions.None)
    .width('100%')
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Column({ space: 6 }) {
        ForEach(this.blocks, (block: MdBlock, index?: number) => {
          if (block.kind === 'code') {
            Column({ space: 4 }) {
              if (block.lang.length > 0) {
                Text(block.lang)
                  .fontSize(11)
                  .fontFamily('monospace')
                  .fontColor(this.mutedColor)
                  .width('100%')
              }
              Scroll() {
                Text(block.rawText)
                  .fontFamily('monospace')
                  .fontSize(this.codeFontSize)
                  .lineHeight(this.codeFontSize * 1.45)
                  .fontColor(this.codeTextColor)
                  .copyOption(this.selectable ? CopyOptions.LocalDevice : CopyOptions.None)
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.codeBg)
            .border({ width: 1, color: this.codeBorder, radius: 8 })
          } else if (block.kind === 'image' && block.imageUrl && block.imageUrl.length > 0) {
            Column({ space: 4 }) {
              Image(block.imageUrl)
                .width('100%')
                .objectFit(ImageFit.Contain)
                .constraintSize({ maxHeight: 320 })
                .borderRadius(8)
              if (block.imageAlt && block.imageAlt.length > 0) {
                Text(block.imageAlt)
                  .fontSize(12)
                  .fontColor(this.mutedColor)
              }
            }
            .width('100%')
          } else if (block.kind === 'table' && block.tableHeaders && block.tableHeaders.length > 0) {
            this.renderTable(block, this.tableColumnWidths(block, index ?? -1))
          } else if (block.kind === 'heading') {
            this.renderRuns(block.runs, this.headingFontSize(block.level), true)
          } else if (block.kind === 'quote') {
            Row({ space: 8 }) {
              Column()
                .width(3)
                .backgroundColor(this.quoteBorder)
                .borderRadius(2)
              Column() {
                this.renderRuns(block.runs, this.baseFontSize, false)
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          } else if (block.kind === 'list') {
            Row({ space: 6 }) {
              Text(block.marker)
                .fontSize(this.baseFontSize)
                .lineHeight(this.baseLineHeight)
                .fontColor(this.mutedColor)
              Column() {
                this.renderRuns(block.runs, this.baseFontSize, false)
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          } else if (block.kind === 'hr') {
            Divider().color(this.codeBorder).width('100%')
          } else {
            this.renderRuns(block.runs, this.baseFontSize, false)
          }
        })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .onAreaChange((_old: Area, next: Area): void => {
        const h = Math.ceil(Number(next.height));
        if (!Number.isFinite(h) || h <= 0) return;
        if (this.contentHash === this.lastReportedHash && Math.abs(h - this.lastReportedHeight) < 2) {
          return;
        }
        this.lastReportedHash = this.contentHash;
        this.lastReportedHeight = h;
        const payload: Record<string, number> = {
          'measuredHeight': h,
          'contentHash': this.contentHash,
        };
        this.ctx.rnInstance.updateState(this.componentName, this.tag, payload);
      })
    }
  }
}

@Builder
export function buildOriginalEnrichedMarkdownView(ctx: ComponentBuilderContext): void {
  OriginalEnrichedMarkdownView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}
