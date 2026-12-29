"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

// Style indices aligned with apps/mobile/src/lib/highlights.generated.ts HIGHLIGHTS_THEME_STYLES:
// 0 = plain, 1 = string (green), 6 = number (amber), 8 = keyword (purple),
// 14 = type/class (indigo), 17 = operator/control (pink), 21 = function (cyan),
// 22 = attribute/flag (orange), 26 = comment (italic gray), 31 = punctuation (gray).
const STYLE_PLAIN = 0;
const STYLE_STRING = 1;
const STYLE_NUMBER = 6;
const STYLE_KEYWORD = 8;
const STYLE_TYPE = 14;
const STYLE_CONTROL = 17;
const STYLE_FUNC = 21;
const STYLE_ATTR = 22;
const STYLE_COMMENT = 26;
const STYLE_PUNCT = 31;
const LINE_END = 0xffffffff;

const KEYWORDS = new Set([
  "const",
  "let",
  "var",
  "function",
  "class",
  "interface",
  "type",
  "enum",
  "struct",
  "public",
  "private",
  "protected",
  "readonly",
  "static",
  "export",
  "import",
  "from",
  "as",
  "async",
  "await",
  "new",
  "this",
  "super",
  "extends",
  "implements",
  "void",
  "typeof",
  "keyof",
  "in",
  "of",
  "def",
  "fn",
  "pub",
  "mut",
  "impl",
  "trait",
  "mod",
  "use",
  "func",
  "package",
  "var",
  "val",
  "final",
  "override",
  "protocol",
  "actor",
  "guard",
  "defer",
  "true",
  "false",
  "null",
  "undefined",
  "nil",
  "None",
  "True",
  "False",
  "self",
  "Self",
]);

const CONTROLS = new Set([
  "if",
  "else",
  "for",
  "while",
  "do",
  "switch",
  "case",
  "default",
  "break",
  "continue",
  "return",
  "throw",
  "try",
  "catch",
  "finally",
  "yield",
  "match",
  "when",
  "then",
  "fi",
  "done",
  "elif",
  "esac",
  "raise",
  "except",
  "with",
  "pass",
]);

function isIdentStart(ch) {
  return (ch >= 65 && ch <= 90) || (ch >= 97 && ch <= 122) || ch === 95 || ch === 36;
}

function isIdentPart(ch) {
  return isIdentStart(ch) || (ch >= 48 && ch <= 57);
}

function isDigit(ch) {
  return ch >= 48 && ch <= 57;
}

function tokenizeLine(code, lineStart, lineEnd, out) {
  let i = lineStart;
  while (i < lineEnd) {
    const ch = code.charCodeAt(i);

    // Whitespace
    if (ch === 32 || ch === 9) {
      let j = i + 1;
      while (j < lineEnd && (code.charCodeAt(j) === 32 || code.charCodeAt(j) === 9)) j++;
      out.push(j, STYLE_PLAIN);
      i = j;
      continue;
    }

    // Line comments: // or # (at start or after space) or --
    if (
      (ch === 47 && i + 1 < lineEnd && code.charCodeAt(i + 1) === 47) ||
      (ch === 35 &&
        (i === lineStart || code.charCodeAt(i - 1) === 32 || code.charCodeAt(i - 1) === 9)) ||
      (ch === 45 &&
        i + 1 < lineEnd &&
        code.charCodeAt(i + 1) === 45 &&
        (i === lineStart || code.charCodeAt(i - 1) === 32))
    ) {
      out.push(lineEnd, STYLE_COMMENT);
      return;
    }

    // Block comment /* ... */ on same line
    if (ch === 47 && i + 1 < lineEnd && code.charCodeAt(i + 1) === 42) {
      const close = code.indexOf("*/", i + 2);
      const end = close !== -1 && close + 2 <= lineEnd ? close + 2 : lineEnd;
      out.push(end, STYLE_COMMENT);
      i = end;
      continue;
    }

    // Strings: ' " `
    if (ch === 34 || ch === 39 || ch === 96) {
      let j = i + 1;
      while (j < lineEnd) {
        const c = code.charCodeAt(j);
        if (c === 92 && j + 1 < lineEnd) {
          j += 2;
          continue;
        }
        if (c === ch) {
          j += 1;
          break;
        }
        j += 1;
      }
      out.push(j, STYLE_STRING);
      i = j;
      continue;
    }

    // Numbers
    if (isDigit(ch)) {
      let j = i + 1;
      while (j < lineEnd) {
        const c = code.charCodeAt(j);
        if (
          isDigit(c) ||
          c === 46 ||
          c === 120 ||
          c === 88 ||
          c === 95 ||
          (c >= 97 && c <= 102) ||
          (c >= 65 && c <= 70)
        ) {
          j += 1;
        } else {
          break;
        }
      }
      out.push(j, STYLE_NUMBER);
      i = j;
      continue;
    }

    // CLI flags like --foo / -f
    if (
      ch === 45 &&
      i + 1 < lineEnd &&
      (isIdentStart(code.charCodeAt(i + 1)) || code.charCodeAt(i + 1) === 45)
    ) {
      if (i === lineStart || code.charCodeAt(i - 1) === 32 || code.charCodeAt(i - 1) === 9) {
        let j = i + 1;
        while (j < lineEnd && (isIdentPart(code.charCodeAt(j)) || code.charCodeAt(j) === 45)) j++;
        out.push(j, STYLE_ATTR);
        i = j;
        continue;
      }
    }

    // Identifiers / keywords / types / functions
    if (isIdentStart(ch)) {
      let j = i + 1;
      while (j < lineEnd && isIdentPart(code.charCodeAt(j))) j++;
      const word = code.slice(i, j);
      let style = STYLE_PLAIN;
      if (CONTROLS.has(word)) {
        style = STYLE_CONTROL;
      } else if (KEYWORDS.has(word)) {
        style = STYLE_KEYWORD;
      } else if (ch >= 65 && ch <= 90 && word.length > 1) {
        style = STYLE_TYPE;
      } else if (j < lineEnd && code.charCodeAt(j) === 40) {
        style = STYLE_FUNC;
      } else if (j < lineEnd && code.charCodeAt(j) === 58) {
        style = STYLE_ATTR;
      }
      out.push(j, style);
      i = j;
      continue;
    }

    // Punctuation & operators
    let j = i + 1;
    while (
      j < lineEnd &&
      !isIdentStart(code.charCodeAt(j)) &&
      !isDigit(code.charCodeAt(j)) &&
      code.charCodeAt(j) !== 32 &&
      code.charCodeAt(j) !== 9 &&
      code.charCodeAt(j) !== 34 &&
      code.charCodeAt(j) !== 39 &&
      code.charCodeAt(j) !== 96 &&
      code.charCodeAt(j) !== 47 &&
      code.charCodeAt(j) !== 35
    ) {
      j += 1;
    }
    out.push(j, STYLE_PUNCT);
    i = j;
  }
}

const t3HighlightsHybrid = {
  tokenize(code, languageId) {
    if (typeof code !== "string" || code.length === 0 || !languageId) {
      return null;
    }
    const records = [];
    let pos = 0;
    const len = code.length;
    while (pos <= len) {
      const nl = code.indexOf("\n", pos);
      const hasNl = nl !== -1;
      const lineEnd = hasNl ? (nl > pos && code.charCodeAt(nl - 1) === 13 ? nl - 1 : nl) : len;
      if (lineEnd > pos && lineEnd - pos <= 1000) {
        tokenizeLine(code, pos, lineEnd, records);
      } else if (lineEnd > pos) {
        records.push(lineEnd, STYLE_PLAIN);
      }
      if (!hasNl) break;
      records.push(nl + 1, LINE_END);
      pos = nl + 1;
    }
    return Uint32Array.from(records).buffer;
  },
};

const noopObj = new Proxy(
  {},
  {
    get(_t, p) {
      if (p === "then") return undefined;
      return function () {
        return undefined;
      };
    },
  },
);

exports.NitroModules = {
  hasHybridObject(name) {
    return name === "T3Highlights";
  },
  createHybridObject(name) {
    if (name === "T3Highlights") {
      return t3HighlightsHybrid;
    }
    return noopObj;
  },
  hasNativeState() {
    return false;
  },
  box(v) {
    return v;
  },
  unbox(v) {
    return v;
  },
};

exports.getHostComponent = function getHostComponent() {
  return function NitroNoopView() {
    return null;
  };
};

exports.callback = function callback(fn) {
  return fn;
};
