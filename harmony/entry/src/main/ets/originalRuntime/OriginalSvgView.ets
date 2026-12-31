import { RNComponentContext, RNViewBase, Tag } from "@rnoh/react-native-openharmony";

export const RNSVG_SVG_VIEW_NAME: string = "RNSVGSvgView";
export const RNSVG_SVG_VIEW_ANDROID_NAME: string = "RNSVGSvgViewAndroid";
export const RNSVG_CHILD_VIEW_NAMES: readonly string[] = [
  "RNSVGGroup",
  "RNSVGPath",
  "RNSVGCircle",
  "RNSVGRect",
  "RNSVGLine",
  "RNSVGEllipse",
  "RNSVGDefs",
  "RNSVGLinearGradient",
  "RNSVGRadialGradient",
  "RNSVGText",
  "RNSVGTSpan",
  "RNSVGClipPath",
  "RNSVGMask",
  "RNSVGPattern",
  "RNSVGUse",
  "RNSVGImage",
];

interface SvgBrush {
  type?: number;
  payload?: Object;
  brushRef?: string;
}

interface SvgFrameSize {
  width?: number;
  height?: number;
}

interface SvgFrame {
  size?: SvgFrameSize;
}

interface SvgLayoutMetrics {
  frame?: SvgFrame;
}

interface SvgDescriptorLike {
  type?: string;
  childrenTags?: Tag[];
  rawProps?: Record<string, Object>;
  layoutMetrics?: SvgLayoutMetrics;
}

interface InheritedSvgStyle {
  color: string;
  fill: string;
  stroke: string;
  fillOpacity: number;
  strokeOpacity: number;
  opacity: number;
  strokeWidth: number;
  fillRule: CanvasFillRule;
  lineCap: CanvasLineCap;
  lineJoin: CanvasLineJoin;
}

interface PatternDef {
  width: number;
  height: number;
  children: Tag[];
}

interface GradientDef {
  kind: "linear" | "radial";
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  cx: number;
  cy: number;
  fx: number;
  fy: number;
  rx: number;
  stops: Array<[number, string]>;
}

function argbToCss(argb: number): string {
  const u = argb >>> 0;
  const a = (u >>> 24) & 0xff;
  const r = (u >>> 16) & 0xff;
  const g = (u >>> 8) & 0xff;
  const b = u & 0xff;
  if (a >= 255) {
    return "#" + r.toString(16).padStart(2, "0") + g.toString(16).padStart(2, "0") + b.toString(16).padStart(2, "0");
  }
  const alpha = Math.round((a / 255) * 1000) / 1000;
  return `rgba(${r},${g},${b},${alpha})`;
}

function resolveColorProp(val: Object | undefined, inherited: string): string {
  if (typeof val === "number" && Number.isFinite(val)) return argbToCss(val);
  if (typeof val === "string" && val.length > 0) return val;
  if (typeof val === "object" && val !== null) {
    const brush = val as SvgBrush;
    if (brush.type === 0) {
      if (typeof brush.payload === "number") {
        return argbToCss(brush.payload as number);
      }
      if (typeof brush.payload === "string" && (brush.payload as string).length > 0) {
        return brush.payload as string;
      }
    }
  }
  return inherited;
}

function resolveBrushProp(val: Object | undefined, hasProp: boolean, currentColor: string, inherited: string): string {
  if (!hasProp) return inherited;
  if (val === undefined || val === null) return "none";
  if (typeof val === "string") {
    if (val === "none" || val === "transparent") return "none";
    return val === "currentColor" ? currentColor : val;
  }
  if (typeof val === "number" && Number.isFinite(val)) return argbToCss(val);
  if (Array.isArray(val)) {
    const arr = val as Object[];
    if (arr.length > 0) {
      const kind = Number(arr[0]);
      if (kind === 0 && arr.length > 1 && typeof arr[1] === "number") return argbToCss(arr[1] as number);
      if (kind === 1 && arr.length > 1 && typeof arr[1] === "string") return `url(#${arr[1] as string})`;
      if (kind === 2) return currentColor;
      if (kind === -1) return "none";
    }
    return inherited;
  }
  if (typeof val === "object") {
    const brush = val as SvgBrush;
    if (brush.type === 0) {
      if (typeof brush.payload === "number") return argbToCss(brush.payload as number);
      if (typeof brush.payload === "string" && (brush.payload as string).length > 0) return brush.payload as string;
    }
    if (brush.type === 1 && typeof brush.brushRef === "string" && brush.brushRef.length > 0) {
      return `url(#${brush.brushRef})`;
    }
    if (brush.type === 2) return currentColor;
    if (brush.type === -1) return "none";
  }
  return inherited;
}

function parseDimNum(val: Object | undefined, refSize: number, fallback: number): number {
  if (typeof val === "number" && Number.isFinite(val)) return val;
  if (typeof val === "string") {
    const trimmed = val.trim();
    if (trimmed.endsWith("%")) {
      const pct = Number(trimmed.slice(0, -1));
      if (Number.isFinite(pct)) return (pct / 100) * refSize;
    }
    const n = Number(trimmed);
    if (Number.isFinite(n)) return n;
  }
  return fallback;
}

function hasPropKey(raw: Record<string, Object>, propList: Object | undefined, key: string): boolean {
  if (raw[key] !== undefined) return true;
  if (Array.isArray(propList)) {
    const arr = propList as Object[];
    for (let i = 0; i < arr.length; i++) {
      if (arr[i] === key) return true;
    }
  }
  const keys = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    if (keys[i] === key) return true;
  }
  return false;
}

function isSvgCmdChar(ch: string): boolean {
  return (ch >= "A" && ch <= "Z") || (ch >= "a" && ch <= "z");
}

function arcToBeziers(
  c: CanvasRenderingContext2D | OffscreenCanvasRenderingContext2D,
  x1: number,
  y1: number,
  rxIn: number,
  ryIn: number,
  phiDeg: number,
  largeArc: number,
  sweep: number,
  x2: number,
  y2: number
): void {
  if (Math.abs(x1 - x2) < 1e-6 && Math.abs(y1 - y2) < 1e-6) return;
  let rx = Math.abs(rxIn);
  let ry = Math.abs(ryIn);
  if (rx < 1e-6 || ry < 1e-6) {
    c.lineTo(x2, y2);
    return;
  }
  const phi = (phiDeg * Math.PI) / 180;
  const cosPhi = Math.cos(phi);
  const sinPhi = Math.sin(phi);
  const dx2 = (x1 - x2) / 2;
  const dy2 = (y1 - y2) / 2;
  const x1p = cosPhi * dx2 + sinPhi * dy2;
  const y1p = -sinPhi * dx2 + cosPhi * dy2;

  const rxSq0 = rx * rx;
  const rySq0 = ry * ry;
  const x1pSq = x1p * x1p;
  const y1pSq = y1p * y1p;
  const lambda = x1pSq / rxSq0 + y1pSq / rySq0;
  if (lambda > 1) {
    const s = Math.sqrt(lambda);
    rx *= s;
    ry *= s;
  }
  const rxSq = rx * rx;
  const rySq = ry * ry;
  const num = Math.max(0, rxSq * rySq - rxSq * y1pSq - rySq * x1pSq);
  const den = rxSq * y1pSq + rySq * x1pSq;
  const coef = (largeArc === sweep ? -1 : 1) * (den > 1e-12 ? Math.sqrt(num / den) : 0);
  const cxp = coef * ((rx * y1p) / ry);
  const cyp = coef * (-(ry * x1p) / rx);
  const cx = cosPhi * cxp - sinPhi * cyp + (x1 + x2) / 2;
  const cy = sinPhi * cxp + cosPhi * cyp + (y1 + y2) / 2;

  const vecAngle = (ux: number, uy: number, vx: number, vy: number): number => {
    const dot = ux * vx + uy * vy;
    const len = Math.hypot(ux, uy) * Math.hypot(vx, vy);
    const ratio = len > 1e-12 ? Math.max(-1, Math.min(1, dot / len)) : 1;
    const ang = Math.acos(ratio);
    return ux * vy - uy * vx < 0 ? -ang : ang;
  };

  const ux = (x1p - cxp) / rx;
  const uy = (y1p - cyp) / ry;
  const vx = (-x1p - cxp) / rx;
  const vy = (-y1p - cyp) / ry;
  const theta1 = vecAngle(1, 0, ux, uy);
  let dTheta = vecAngle(ux, uy, vx, vy);
  if (sweep === 0 && dTheta > 0) dTheta -= Math.PI * 2;
  else if (sweep !== 0 && dTheta < 0) dTheta += Math.PI * 2;

  const segments = Math.max(1, Math.ceil(Math.abs(dTheta) / (Math.PI / 2)));
  const delta = dTheta / segments;
  const t = (4 / 3) * Math.tan(delta / 4);

  let a1 = theta1;
  for (let i = 0; i < segments; i++) {
    const a2 = a1 + delta;
    const cos1 = Math.cos(a1);
    const sin1 = Math.sin(a1);
    const cos2 = Math.cos(a2);
    const sin2 = Math.sin(a2);
    const p1x = cos1 - t * sin1;
    const p1y = sin1 + t * cos1;
    const p2x = cos2 + t * sin2;
    const p2y = sin2 - t * cos2;
    const cp1x = cx + cosPhi * rx * p1x - sinPhi * ry * p1y;
    const cp1y = cy + sinPhi * rx * p1x + cosPhi * ry * p1y;
    const cp2x = cx + cosPhi * rx * p2x - sinPhi * ry * p2y;
    const cp2y = cy + sinPhi * rx * p2x + cosPhi * ry * p2y;
    const ex = cx + cosPhi * rx * cos2 - sinPhi * ry * sin2;
    const ey = cy + sinPhi * rx * cos2 + cosPhi * ry * sin2;
    c.bezierCurveTo(cp1x, cp1y, cp2x, cp2y, ex, ey);
    a1 = a2;
  }
}

function traceSvgPath(c: CanvasRenderingContext2D | OffscreenCanvasRenderingContext2D, d: string): boolean {
  const len = d.length;
  let pos = 0;

  const skipSep = (): void => {
    while (pos < len) {
      const code = d.charCodeAt(pos);
      if (code === 32 || code === 9 || code === 10 || code === 13 || code === 44) {
        pos++;
      } else {
        break;
      }
    }
  };

  const readNumber = (): number => {
    skipSep();
    if (pos >= len) return NaN;
    const start = pos;
    const ch0 = d.charAt(pos);
    if (ch0 === "+" || ch0 === "-") pos++;
    let hasDigit = false;
    while (pos < len && d.charAt(pos) >= "0" && d.charAt(pos) <= "9") {
      hasDigit = true;
      pos++;
    }
    if (pos < len && d.charAt(pos) === ".") {
      pos++;
      while (pos < len && d.charAt(pos) >= "0" && d.charAt(pos) <= "9") {
        hasDigit = true;
        pos++;
      }
    }
    if (!hasDigit) {
      pos = start;
      return NaN;
    }
    if (pos < len && (d.charAt(pos) === "e" || d.charAt(pos) === "E")) {
      const expStart = pos;
      pos++;
      if (pos < len && (d.charAt(pos) === "+" || d.charAt(pos) === "-")) pos++;
      let hasExpDigit = false;
      while (pos < len && d.charAt(pos) >= "0" && d.charAt(pos) <= "9") {
        hasExpDigit = true;
        pos++;
      }
      if (!hasExpDigit) pos = expStart;
    }
    return Number(d.slice(start, pos));
  };

  const readFlag = (): number => {
    skipSep();
    if (pos >= len) return NaN;
    const ch = d.charAt(pos);
    if (ch === "0" || ch === "1") {
      pos++;
      return ch === "1" ? 1 : 0;
    }
    return NaN;
  };

  const hasMoreNumbers = (): boolean => {
    skipSep();
    if (pos >= len) return false;
    const ch = d.charAt(pos);
    return (ch >= "0" && ch <= "9") || ch === "+" || ch === "-" || ch === ".";
  };

  c.beginPath();
  let cx = 0;
  let cy = 0;
  let sx = 0;
  let sy = 0;
  let lastCx = 0;
  let lastCy = 0;
  let lastCmd = "";
  let drew = false;

  while (pos < len) {
    skipSep();
    if (pos >= len) break;
    let cmd = d.charAt(pos);
    if (isSvgCmdChar(cmd)) {
      pos++;
    } else if (lastCmd.length > 0) {
      cmd = lastCmd === "M" ? "L" : (lastCmd === "m" ? "l" : lastCmd);
    } else {
      break;
    }

    if (cmd === "Z" || cmd === "z") {
      c.closePath();
      cx = sx;
      cy = sy;
      lastCx = cx;
      lastCy = cy;
      lastCmd = cmd;
      drew = true;
      continue;
    }

    if (cmd === "M" || cmd === "m") {
      let first = true;
      while (hasMoreNumbers()) {
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(x) || !Number.isFinite(y)) break;
        const nx = cmd === "m" ? cx + x : x;
        const ny = cmd === "m" ? cy + y : y;
        if (first) {
          c.moveTo(nx, ny);
          sx = nx;
          sy = ny;
          first = false;
        } else {
          c.lineTo(nx, ny);
        }
        cx = nx;
        cy = ny;
        lastCx = cx;
        lastCy = cy;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "L" || cmd === "l") {
      while (hasMoreNumbers()) {
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(x) || !Number.isFinite(y)) break;
        cx = cmd === "l" ? cx + x : x;
        cy = cmd === "l" ? cy + y : y;
        c.lineTo(cx, cy);
        lastCx = cx;
        lastCy = cy;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "H" || cmd === "h") {
      while (hasMoreNumbers()) {
        const x = readNumber();
        if (!Number.isFinite(x)) break;
        cx = cmd === "h" ? cx + x : x;
        c.lineTo(cx, cy);
        lastCx = cx;
        lastCy = cy;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "V" || cmd === "v") {
      while (hasMoreNumbers()) {
        const y = readNumber();
        if (!Number.isFinite(y)) break;
        cy = cmd === "v" ? cy + y : y;
        c.lineTo(cx, cy);
        lastCx = cx;
        lastCy = cy;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "C" || cmd === "c") {
      while (hasMoreNumbers()) {
        const x1 = readNumber();
        const y1 = readNumber();
        const x2 = readNumber();
        const y2 = readNumber();
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(y)) break;
        const rel = cmd === "c";
        const ax1 = rel ? cx + x1 : x1;
        const ay1 = rel ? cy + y1 : y1;
        const ax2 = rel ? cx + x2 : x2;
        const ay2 = rel ? cy + y2 : y2;
        const ax = rel ? cx + x : x;
        const ay = rel ? cy + y : y;
        c.bezierCurveTo(ax1, ay1, ax2, ay2, ax, ay);
        lastCx = ax2;
        lastCy = ay2;
        cx = ax;
        cy = ay;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "S" || cmd === "s") {
      while (hasMoreNumbers()) {
        const x2 = readNumber();
        const y2 = readNumber();
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(y)) break;
        const rel = cmd === "s";
        const ax1 = (lastCmd === "C" || lastCmd === "c" || lastCmd === "S" || lastCmd === "s") ? 2 * cx - lastCx : cx;
        const ay1 = (lastCmd === "C" || lastCmd === "c" || lastCmd === "S" || lastCmd === "s") ? 2 * cy - lastCy : cy;
        const ax2 = rel ? cx + x2 : x2;
        const ay2 = rel ? cy + y2 : y2;
        const ax = rel ? cx + x : x;
        const ay = rel ? cy + y : y;
        c.bezierCurveTo(ax1, ay1, ax2, ay2, ax, ay);
        lastCx = ax2;
        lastCy = ay2;
        cx = ax;
        cy = ay;
        lastCmd = cmd;
        drew = true;
      }
    } else if (cmd === "Q" || cmd === "q") {
      while (hasMoreNumbers()) {
        const x1 = readNumber();
        const y1 = readNumber();
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(y)) break;
        const rel = cmd === "q";
        const ax1 = rel ? cx + x1 : x1;
        const ay1 = rel ? cy + y1 : y1;
        const ax = rel ? cx + x : x;
        const ay = rel ? cy + y : y;
        c.quadraticCurveTo(ax1, ay1, ax, ay);
        lastCx = ax1;
        lastCy = ay1;
        cx = ax;
        cy = ay;
        drew = true;
      }
      lastCmd = cmd;
    } else if (cmd === "T" || cmd === "t") {
      while (hasMoreNumbers()) {
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(y)) break;
        const rel = cmd === "t";
        const ax1 = (lastCmd === "Q" || lastCmd === "q" || lastCmd === "T" || lastCmd === "t") ? 2 * cx - lastCx : cx;
        const ay1 = (lastCmd === "Q" || lastCmd === "q" || lastCmd === "T" || lastCmd === "t") ? 2 * cy - lastCy : cy;
        const ax = rel ? cx + x : x;
        const ay = rel ? cy + y : y;
        c.quadraticCurveTo(ax1, ay1, ax, ay);
        lastCx = ax1;
        lastCy = ay1;
        cx = ax;
        cy = ay;
        lastCmd = cmd;
        drew = true;
      }
    } else if (cmd === "A" || cmd === "a") {
      while (hasMoreNumbers()) {
        const rx = readNumber();
        const ry = readNumber();
        const rot = readNumber();
        const largeArc = readFlag();
        const sweep = readFlag();
        const x = readNumber();
        const y = readNumber();
        if (!Number.isFinite(y) || !Number.isFinite(largeArc) || !Number.isFinite(sweep)) break;
        const rel = cmd === "a";
        const ax = rel ? cx + x : x;
        const ay = rel ? cy + y : y;
        arcToBeziers(c, cx, cy, rx, ry, rot, largeArc, sweep, ax, ay);
        cx = ax;
        cy = ay;
        lastCx = cx;
        lastCy = cy;
        drew = true;
      }
      lastCmd = cmd;
    } else {
      break;
    }
  }
  return drew;
}

@Component
export struct OriginalSvgView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;
  private canvasW: number = 0;
  private canvasH: number = 0;
  private unsubscribers: Array<() => void> = [];
  private subscribedTags: Set<Tag> = new Set();
  private redrawTimer: number = -1;
  private settleTimer: number = -1;
  private gradients: Map<string, GradientDef> = new Map();
  private patterns: Map<string, PatternDef> = new Map();

  aboutToAppear(): void {
    this.ensureSubscribed(this.tag);
  }

  aboutToDisappear(): void {
    if (this.redrawTimer !== -1) {
      clearTimeout(this.redrawTimer);
      this.redrawTimer = -1;
    }
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
      this.settleTimer = -1;
    }
    for (const unsub of this.unsubscribers) {
      try { unsub(); } catch (_) {}
    }
    this.unsubscribers = [];
    this.subscribedTags.clear();
  }

  private scheduleRedraw(): void {
    if (this.redrawTimer !== -1) return;
    this.redrawTimer = setTimeout((): void => {
      this.redrawTimer = -1;
      this.drawSvg();
    }, 0);
  }

  private scheduleSettleRedraw(): void {
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
    }
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1;
      this.drawSvg();
    }, 60);
  }

  private ensureSubscribed(tag: Tag): void {
    if (this.subscribedTags.has(tag)) return;
    this.subscribedTags.add(tag);
    this.unsubscribers.push(this.ctx.descriptorRegistry.subscribeToDescriptorChanges(tag, (): void => {
      this.scheduleRedraw();
    }));
  }

  private getDesc(tag: Tag): SvgDescriptorLike | undefined {
    const desc = this.ctx.descriptorRegistry.getDescriptor(tag) as Object | undefined;
    return desc ? (desc as SvgDescriptorLike) : undefined;
  }

  private collectDefs(tag: Tag, vbW: number, vbH: number): void {
    this.ensureSubscribed(tag);
    const desc = this.getDesc(tag);
    if (!desc) return;
    const type = desc.type ?? "";
    const raw: Record<string, Object> = desc.rawProps ?? {};
    if (type === "RNSVGLinearGradient" || type === "RNSVGRadialGradient") {
      const name = typeof raw["name"] === "string" ? (raw["name"] as string) : "";
      if (name.length > 0) {
        const stops: Array<[number, string]> = [];
        const arr = raw["gradient"];
        if (Array.isArray(arr)) {
          const nums = arr as number[];
          for (let i = 0; i + 1 < nums.length; i += 2) {
            const off = Math.max(0, Math.min(1, Number(nums[i]) || 0));
            stops.push([off, argbToCss(Number(nums[i + 1]) || 0)]);
          }
        }
        const cx = parseDimNum(raw["cx"], vbW, vbW / 2);
        const cy = parseDimNum(raw["cy"], vbH, vbH / 2);
        const fx = parseDimNum(raw["fx"], vbW, cx);
        const fy = parseDimNum(raw["fy"], vbH, cy);
        const rxRaw = raw["rx"] !== undefined ? raw["rx"] : (raw["r"] !== undefined ? raw["r"] : raw["ry"]);
        const rx = parseDimNum(rxRaw, Math.max(vbW, vbH), Math.max(vbW, vbH) / 2);
        const def: GradientDef = {
          kind: type === "RNSVGLinearGradient" ? "linear" : "radial",
          x1: parseDimNum(raw["x1"], vbW, 0),
          y1: parseDimNum(raw["y1"], vbH, 0),
          x2: parseDimNum(raw["x2"], vbW, vbW),
          y2: parseDimNum(raw["y2"], vbH, 0),
          cx: cx,
          cy: cy,
          fx: fx,
          fy: fy,
          rx: rx,
          stops: stops,
        };
        this.gradients.set(name, def);
      }
      return;
    }
    const children = desc.childrenTags ?? [];
    if (type === "RNSVGPattern") {
      const name = typeof raw["name"] === "string" ? (raw["name"] as string) : "";
      if (name.length > 0) {
        const pw = Math.max(1, parseDimNum(raw["width"], vbW, 6));
        const ph = Math.max(1, parseDimNum(raw["height"], vbH, 6));
        const pDef: PatternDef = { width: pw, height: ph, children };
        this.patterns.set(name, pDef);
      }
      return;
    }
    for (let i = 0; i < children.length; i++) {
      this.collectDefs(children[i], vbW, vbH);
    }
  }

  private renderPatternCanvas(pDef: PatternDef): CanvasPattern | undefined {
    try {
      const pw = Math.max(1, Math.ceil(pDef.width));
      const ph = Math.max(1, Math.ceil(pDef.height));
      const off = new OffscreenCanvas(pw, ph);
      const octx = off.getContext("2d");
      const baseStyle: InheritedSvgStyle = {
        color: "#000000",
        fill: "none",
        stroke: "none",
        fillOpacity: 1,
        strokeOpacity: 1,
        opacity: 1,
        strokeWidth: 1,
        fillRule: "nonzero",
        lineCap: "butt",
        lineJoin: "miter",
      };
      for (let i = 0; i < pDef.children.length; i++) {
        const child = this.getDesc(pDef.children[i]);
        if (!child) continue;
        const ctype = child.type ?? "";
        const craw: Record<string, Object> = child.rawProps ?? {};
        const st = this.deriveStyle(craw, baseStyle);
        octx.save();
        if (ctype === "RNSVGPath") {
          const d = typeof craw["d"] === "string" ? (craw["d"] as string) : "";
          if (d.length > 0 && traceSvgPath(octx, d)) {
            if (st.fill && st.fill !== "none" && st.fillOpacity > 0 && st.opacity > 0) {
              octx.globalAlpha = Math.max(0, Math.min(1, st.opacity * st.fillOpacity));
              octx.fillStyle = st.fill;
              octx.fill(st.fillRule);
            }
            if (st.stroke && st.stroke !== "none" && st.strokeWidth > 0 && st.strokeOpacity > 0 && st.opacity > 0) {
              octx.globalAlpha = Math.max(0, Math.min(1, st.opacity * st.strokeOpacity));
              octx.strokeStyle = st.stroke;
              octx.lineWidth = st.strokeWidth;
              octx.lineCap = st.lineCap;
              octx.lineJoin = st.lineJoin;
              octx.stroke();
            }
          }
        } else if (ctype === "RNSVGRect") {
          const rx = parseDimNum(craw["x"], pw, 0);
          const ry = parseDimNum(craw["y"], ph, 0);
          const rw = parseDimNum(craw["width"], pw, pw);
          const rh = parseDimNum(craw["height"], ph, ph);
          if (st.fill && st.fill !== "none" && st.fillOpacity > 0 && st.opacity > 0) {
            octx.globalAlpha = Math.max(0, Math.min(1, st.opacity * st.fillOpacity));
            octx.fillStyle = st.fill;
            octx.fillRect(rx, ry, rw, rh);
          }
        }
        octx.restore();
      }
      const pat = this.canvasCtx.createPattern(off.transferToImageBitmap(), "repeat");
      return pat ?? undefined;
    } catch (_e) {
      return undefined;
    }
  }

  private resolveCanvasStyle(brush: string): string | CanvasGradient | CanvasPattern | undefined {
    if (!brush || brush === "none") return undefined;
    if (brush.startsWith("url(#") && brush.endsWith(")")) {
      const id = brush.slice(5, -1);
      const def = this.gradients.get(id);
      if (def && def.stops.length > 0) {
        const grad = def.kind === "linear"
          ? this.canvasCtx.createLinearGradient(def.x1, def.y1, def.x2, def.y2)
          : this.canvasCtx.createRadialGradient(def.fx, def.fy, 0, def.cx, def.cy, Math.max(0.01, def.rx));
        for (let i = 0; i < def.stops.length; i++) {
          grad.addColorStop(def.stops[i][0], def.stops[i][1]);
        }
        return grad;
      }
      const pDef = this.patterns.get(id);
      if (pDef) {
        return this.renderPatternCanvas(pDef);
      }
      return undefined;
    }
    return brush;
  }

  private deriveStyle(raw: Record<string, Object>, parent: InheritedSvgStyle): InheritedSvgStyle {
    const propList = raw["propList"];
    const color = resolveColorProp(raw["color"] !== undefined ? raw["color"] : raw["tintColor"], parent.color);
    const fill = resolveBrushProp(raw["fill"], hasPropKey(raw, propList, "fill"), color, parent.fill);
    const stroke = resolveBrushProp(raw["stroke"], hasPropKey(raw, propList, "stroke"), color, parent.stroke);
    const fillOpacity = typeof raw["fillOpacity"] === "number" ? (raw["fillOpacity"] as number) : parent.fillOpacity;
    const strokeOpacity = typeof raw["strokeOpacity"] === "number" ? (raw["strokeOpacity"] as number) : parent.strokeOpacity;
    const opacity = typeof raw["opacity"] === "number" ? (raw["opacity"] as number) * parent.opacity : parent.opacity;
    const strokeWidth = hasPropKey(raw, propList, "strokeWidth")
      ? parseDimNum(raw["strokeWidth"], 1, parent.strokeWidth)
      : parent.strokeWidth;
    let fillRule: CanvasFillRule = parent.fillRule;
    if (raw["fillRule"] === 0 || raw["fillRule"] === "evenodd") fillRule = "evenodd";
    else if (raw["fillRule"] === 1 || raw["fillRule"] === "nonzero") fillRule = "nonzero";
    let lineCap: CanvasLineCap = parent.lineCap;
    if (raw["strokeLinecap"] === 0 || raw["strokeLinecap"] === "butt") lineCap = "butt";
    else if (raw["strokeLinecap"] === 1 || raw["strokeLinecap"] === "round") lineCap = "round";
    else if (raw["strokeLinecap"] === 2 || raw["strokeLinecap"] === "square") lineCap = "square";
    let lineJoin: CanvasLineJoin = parent.lineJoin;
    if (raw["strokeLinejoin"] === 0 || raw["strokeLinejoin"] === "miter") lineJoin = "miter";
    else if (raw["strokeLinejoin"] === 1 || raw["strokeLinejoin"] === "round") lineJoin = "round";
    else if (raw["strokeLinejoin"] === 2 || raw["strokeLinejoin"] === "bevel") lineJoin = "bevel";
    return {
      color,
      fill,
      stroke,
      fillOpacity,
      strokeOpacity,
      opacity,
      strokeWidth,
      fillRule,
      lineCap,
      lineJoin,
    };
  }

  private paintCurrentPath(style: InheritedSvgStyle): void {
    const c = this.canvasCtx;
    const fillStyle = this.resolveCanvasStyle(style.fill);
    if (fillStyle !== undefined && style.fillOpacity > 0 && style.opacity > 0) {
      c.save();
      c.globalAlpha = Math.max(0, Math.min(1, style.opacity * style.fillOpacity));
      c.fillStyle = fillStyle;
      c.fill(style.fillRule);
      c.restore();
    }
    const strokeStyle = this.resolveCanvasStyle(style.stroke);
    if (strokeStyle !== undefined && style.strokeWidth > 0 && style.strokeOpacity > 0 && style.opacity > 0) {
      c.save();
      c.globalAlpha = Math.max(0, Math.min(1, style.opacity * style.strokeOpacity));
      c.strokeStyle = strokeStyle;
      c.lineWidth = style.strokeWidth;
      c.lineCap = style.lineCap;
      c.lineJoin = style.lineJoin;
      c.stroke();
      c.restore();
    }
  }

  private drawNode(tag: Tag, parentStyle: InheritedSvgStyle, vbW: number, vbH: number): void {
    this.ensureSubscribed(tag);
    const desc = this.getDesc(tag);
    if (!desc) return;
    const type = desc.type ?? "";
    if (type === "RNSVGDefs" || type === "RNSVGLinearGradient" || type === "RNSVGRadialGradient" || type === "RNSVGClipPath" || type === "RNSVGPattern") {
      return;
    }
    const raw: Record<string, Object> = desc.rawProps ?? {};
    const style = this.deriveStyle(raw, parentStyle);
    const c = this.canvasCtx;

    c.save();
    const matrix = raw["matrix"];
    if (Array.isArray(matrix) && matrix.length >= 6) {
      const m = matrix as number[];
      if (!(m[0] === 1 && m[1] === 0 && m[2] === 0 && m[3] === 1 && m[4] === 0 && m[5] === 0)) {
        c.transform(m[0], m[1], m[2], m[3], m[4], m[5]);
      }
    }

    if (type === "RNSVGPath") {
      const d = typeof raw["d"] === "string" ? (raw["d"] as string) : "";
      if (d.length > 0 && traceSvgPath(c, d)) {
        this.paintCurrentPath(style);
      }
    } else if (type === "RNSVGCircle") {
      const cx = parseDimNum(raw["cx"], vbW, 0);
      const cy = parseDimNum(raw["cy"], vbH, 0);
      const r = parseDimNum(raw["r"], Math.min(vbW, vbH), 0);
      if (r > 0) {
        c.beginPath();
        c.arc(cx, cy, r, 0, Math.PI * 2);
        c.closePath();
        this.paintCurrentPath(style);
      }
    } else if (type === "RNSVGRect") {
      const x = parseDimNum(raw["x"], vbW, 0);
      const y = parseDimNum(raw["y"], vbH, 0);
      const w = parseDimNum(raw["width"], vbW, 0);
      const h = parseDimNum(raw["height"], vbH, 0);
      const rx = Math.min(w / 2, parseDimNum(raw["rx"], vbW, 0));
      const ry = Math.min(h / 2, parseDimNum(raw["ry"], vbH, rx));
      if (w > 0 && h > 0) {
        c.beginPath();
        if (rx > 0 || ry > 0) {
          const r = Math.max(rx, ry);
          c.moveTo(x + r, y);
          c.lineTo(x + w - r, y);
          c.arcTo(x + w, y, x + w, y + r, r);
          c.lineTo(x + w, y + h - r);
          c.arcTo(x + w, y + h, x + w - r, y + h, r);
          c.lineTo(x + r, y + h);
          c.arcTo(x, y + h, x, y + h - r, r);
          c.lineTo(x, y + r);
          c.arcTo(x, y, x + r, y, r);
          c.closePath();
        } else {
          c.rect(x, y, w, h);
        }
        this.paintCurrentPath(style);
      }
    } else if (type === "RNSVGEllipse") {
      const cx = parseDimNum(raw["cx"], vbW, 0);
      const cy = parseDimNum(raw["cy"], vbH, 0);
      const rx = parseDimNum(raw["rx"], vbW, 0);
      const ry = parseDimNum(raw["ry"], vbH, 0);
      if (rx > 0 && ry > 0) {
        c.beginPath();
        c.ellipse(cx, cy, rx, ry, 0, 0, Math.PI * 2);
        c.closePath();
        this.paintCurrentPath(style);
      }
    } else if (type === "RNSVGLine") {
      const x1 = parseDimNum(raw["x1"], vbW, 0);
      const y1 = parseDimNum(raw["y1"], vbH, 0);
      const x2 = parseDimNum(raw["x2"], vbW, 0);
      const y2 = parseDimNum(raw["y2"], vbH, 0);
      c.beginPath();
      c.moveTo(x1, y1);
      c.lineTo(x2, y2);
      this.paintCurrentPath(style);
    } else if (type === "RNSVGPolyline" || type === "RNSVGPolygon") {
      const ptsRaw = typeof raw["points"] === "string" ? (raw["points"] as string) : "";
      const nums = ptsRaw.trim().length > 0 ? ptsRaw.trim().split(/[\s,]+/).map((s: string) => Number(s)).filter((n: number) => Number.isFinite(n)) : [];
      if (nums.length >= 4) {
        c.beginPath();
        c.moveTo(nums[0], nums[1]);
        for (let idx = 2; idx + 1 < nums.length; idx += 2) {
          c.lineTo(nums[idx], nums[idx + 1]);
        }
        if (type === "RNSVGPolygon") {
          c.closePath();
        }
        this.paintCurrentPath(style);
      }
    } else {
      const children = desc.childrenTags ?? [];
      for (let i = 0; i < children.length; i++) {
        this.drawNode(children[i], style, vbW, vbH);
      }
    }

    c.restore();
  }

  private drawSvg(): void {
    if (!this.canvasReady) return;
    this.ensureSubscribed(this.tag);
    const root = this.getDesc(this.tag);
    if (!root) return;

    const c = this.canvasCtx;
    const ctxW = Number(c.width);
    const ctxH = Number(c.height);
    const frameW = root.layoutMetrics?.frame?.size?.width ?? 0;
    const frameH = root.layoutMetrics?.frame?.size?.height ?? 0;
    const drawW = this.canvasW > 0 ? this.canvasW : (Number.isFinite(ctxW) && ctxW > 0 ? ctxW : frameW);
    const drawH = this.canvasH > 0 ? this.canvasH : (Number.isFinite(ctxH) && ctxH > 0 ? ctxH : frameH);
    if (drawW <= 0 || drawH <= 0) return;

    c.clearRect(0, 0, drawW, drawH);

    const raw: Record<string, Object> = root.rawProps ?? {};
    const minX = typeof raw["minX"] === "number" ? (raw["minX"] as number) : 0;
    const minY = typeof raw["minY"] === "number" ? (raw["minY"] as number) : 0;
    const vbW = typeof raw["vbWidth"] === "number" && (raw["vbWidth"] as number) > 0 ? (raw["vbWidth"] as number) : drawW;
    const vbH = typeof raw["vbHeight"] === "number" && (raw["vbHeight"] as number) > 0 ? (raw["vbHeight"] as number) : drawH;

    this.gradients.clear();
    this.patterns.clear();
    const children = root.childrenTags ?? [];
    for (let i = 0; i < children.length; i++) {
      this.collectDefs(children[i], vbW, vbH);
    }

    const rootColor = resolveColorProp(raw["color"] !== undefined ? raw["color"] : raw["tintColor"], "#000000");
    const baseRootStyle: InheritedSvgStyle = {
      color: rootColor,
      fill: "#000000",
      stroke: "none",
      fillOpacity: 1,
      strokeOpacity: 1,
      opacity: 1,
      strokeWidth: 1,
      fillRule: "nonzero",
      lineCap: "butt",
      lineJoin: "miter",
    };
    const rootStyle: InheritedSvgStyle = this.deriveStyle(raw, baseRootStyle);

    const scale = Math.min(drawW / vbW, drawH / vbH);
    const offsetX = (drawW - vbW * scale) / 2;
    const offsetY = (drawH - vbH * scale) / 2;

    c.save();
    c.translate(offsetX, offsetY);
    c.scale(scale, scale);
    c.translate(-minX, -minY);
    for (let i = 0; i < children.length; i++) {
      this.drawNode(children[i], rootStyle, vbW, vbH);
    }
    c.restore();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Canvas(this.canvasCtx)
        .width("100%")
        .height("100%")
        .hitTestBehavior(HitTestMode.None)
        .onReady((): void => {
          this.canvasReady = true;
          this.drawSvg();
          this.scheduleSettleRedraw();
        })
        .onAreaChange((_oldVal: Area, newVal: Area): void => {
          const w = Number(newVal.width);
          const h = Number(newVal.height);
          if (Number.isFinite(w) && Number.isFinite(h) && (Math.abs(w - this.canvasW) >= 0.5 || Math.abs(h - this.canvasH) >= 0.5)) {
            this.canvasW = w;
            this.canvasH = h;
            this.scheduleRedraw();
          }
        })
    }
  }
}

@Component
export struct OriginalSvgChildNoop {
  build() {
  }
}
