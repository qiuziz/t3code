import { RNComponentContext, RNViewBase, Tag } from "@rnoh/react-native-openharmony";

export const RNSVG_SVG_VIEW_NAME: string = "RNSVGSvgView";
export const RNSVG_SVG_VIEW_ANDROID_NAME: string = "RNSVGSvgViewAndroid";

interface SvgBrush {
  type?: number;
  payload?: number;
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

interface GradientDef {
  kind: "linear" | "radial";
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  cx: number;
  cy: number;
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
  if (typeof val === "number") return argbToCss(val);
  if (typeof val === "string" && val.length > 0) return val;
  return inherited;
}

function resolveBrushProp(val: Object | undefined, hasProp: boolean, currentColor: string, inherited: string): string {
  if (!hasProp) return inherited;
  if (val === undefined || val === null) return "none";
  if (typeof val === "string") {
    if (val === "none" || val === "transparent") return "none";
    return val === "currentColor" ? currentColor : val;
  }
  if (typeof val === "number") return argbToCss(val);
  if (typeof val === "object") {
    const brush = val as SvgBrush;
    if (brush.type === 0 && typeof brush.payload === "number") return argbToCss(brush.payload);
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
  if (raw[key] !== undefined || Object.keys(raw).indexOf(key) >= 0) return true;
  if (Array.isArray(propList)) {
    const arr = propList as Object[];
    for (let i = 0; i < arr.length; i++) {
      if (arr[i] === key) return true;
    }
  }
  return false;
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
  private gradients: Map<string, GradientDef> = new Map();

  aboutToAppear(): void {
    this.ensureSubscribed(this.tag);
  }

  aboutToDisappear(): void {
    if (this.redrawTimer !== -1) {
      clearTimeout(this.redrawTimer);
      this.redrawTimer = -1;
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
        const def: GradientDef = {
          kind: type === "RNSVGLinearGradient" ? "linear" : "radial",
          x1: parseDimNum(raw["x1"], vbW, 0),
          y1: parseDimNum(raw["y1"], vbH, 0),
          x2: parseDimNum(raw["x2"], vbW, vbW),
          y2: parseDimNum(raw["y2"], vbH, 0),
          cx: parseDimNum(raw["cx"], vbW, vbW / 2),
          cy: parseDimNum(raw["cy"], vbH, vbH / 2),
          rx: parseDimNum(raw["rx"], vbW, vbW / 2),
          stops: stops,
        };
        this.gradients.set(name, def);
      }
      return;
    }
    const children = desc.childrenTags ?? [];
    for (let i = 0; i < children.length; i++) {
      this.collectDefs(children[i], vbW, vbH);
    }
  }

  private resolveCanvasStyle(brush: string): string | CanvasGradient | undefined {
    if (!brush || brush === "none") return undefined;
    if (brush.startsWith("url(#") && brush.endsWith(")")) {
      const id = brush.slice(5, -1);
      const def = this.gradients.get(id);
      if (def) {
        const grad = def.kind === "linear"
          ? this.canvasCtx.createLinearGradient(def.x1, def.y1, def.x2, def.y2)
          : this.canvasCtx.createRadialGradient(def.cx, def.cy, 0, def.cx, def.cy, Math.max(0.01, def.rx));
        for (let i = 0; i < def.stops.length; i++) {
          grad.addColorStop(def.stops[i][0], def.stops[i][1]);
        }
        return grad;
      }
      return undefined;
    }
    return brush;
  }

  private deriveStyle(raw: Record<string, Object>, parent: InheritedSvgStyle): InheritedSvgStyle {
    const propList = raw["propList"];
    const color = resolveColorProp(raw["color"], parent.color);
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
    if (raw["strokeLinecap"] === 0) lineCap = "butt";
    else if (raw["strokeLinecap"] === 1) lineCap = "round";
    else if (raw["strokeLinecap"] === 2) lineCap = "square";
    let lineJoin: CanvasLineJoin = parent.lineJoin;
    if (raw["strokeLinejoin"] === 0) lineJoin = "miter";
    else if (raw["strokeLinejoin"] === 1) lineJoin = "round";
    else if (raw["strokeLinejoin"] === 2) lineJoin = "bevel";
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

  private paintCurrentPath(style: InheritedSvgStyle, path2d?: Path2D): void {
    const c = this.canvasCtx;
    const fillStyle = this.resolveCanvasStyle(style.fill);
    if (fillStyle !== undefined && style.fillOpacity > 0 && style.opacity > 0) {
      c.save();
      c.globalAlpha = Math.max(0, Math.min(1, style.opacity * style.fillOpacity));
      c.fillStyle = fillStyle;
      if (path2d) {
        c.fill(path2d, style.fillRule);
      } else {
        c.fill(style.fillRule);
      }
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
      if (path2d) {
        c.stroke(path2d);
      } else {
        c.stroke();
      }
      c.restore();
    }
  }

  private drawNode(tag: Tag, parentStyle: InheritedSvgStyle, vbW: number, vbH: number): void {
    this.ensureSubscribed(tag);
    const desc = this.getDesc(tag);
    if (!desc) return;
    const type = desc.type ?? "";
    if (type === "RNSVGDefs" || type === "RNSVGLinearGradient" || type === "RNSVGRadialGradient" || type === "RNSVGClipPath") {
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
      if (d.length > 0) {
        try {
          const p = new Path2D(d);
          this.paintCurrentPath(style, p);
        } catch (_) {}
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
    const drawW = this.canvasW > 0 ? this.canvasW : (root.layoutMetrics?.frame?.size?.width ?? 24);
    const drawH = this.canvasH > 0 ? this.canvasH : (root.layoutMetrics?.frame?.size?.height ?? 24);
    if (drawW <= 0 || drawH <= 0) return;

    c.clearRect(0, 0, drawW, drawH);

    const raw: Record<string, Object> = root.rawProps ?? {};
    const minX = typeof raw["minX"] === "number" ? (raw["minX"] as number) : 0;
    const minY = typeof raw["minY"] === "number" ? (raw["minY"] as number) : 0;
    const vbW = typeof raw["vbWidth"] === "number" && (raw["vbWidth"] as number) > 0 ? (raw["vbWidth"] as number) : drawW;
    const vbH = typeof raw["vbHeight"] === "number" && (raw["vbHeight"] as number) > 0 ? (raw["vbHeight"] as number) : drawH;

    this.gradients.clear();
    const children = root.childrenTags ?? [];
    for (let i = 0; i < children.length; i++) {
      this.collectDefs(children[i], vbW, vbH);
    }

    const rootColor = resolveColorProp(raw["color"], "#000000");
    const rootStyle: InheritedSvgStyle = {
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
