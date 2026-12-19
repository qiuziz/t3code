import { util } from "@kit.ArkTS";
import { fileIo as fs } from "@kit.CoreFileKit";
import { RNComponentContext, RNViewBase, Tag } from "@rnoh/react-native-openharmony";

const writtenSvgCache: Set<string> = new Set();

function fnv1aHex(input: string): string {
  let h: number = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    h ^= input.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h.toString(16).padStart(8, "0") + "_" + input.length.toString(16);
}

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

interface RgbaColor {
  color: string;
  opacity: number;
}

function escapeXml(value: string): string {
  return value.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function argbToCss(argb: number): RgbaColor {
  const u = argb >>> 0;
  const a = (u >>> 24) & 0xff;
  const r = (u >>> 16) & 0xff;
  const g = (u >>> 8) & 0xff;
  const b = u & 0xff;
  const hex = "#" + r.toString(16).padStart(2, "0") + g.toString(16).padStart(2, "0") + b.toString(16).padStart(2, "0");
  return { color: hex, opacity: Math.round((a / 255) * 1000) / 1000 };
}

function argbToCssString(argb: number): string {
  const parsed = argbToCss(argb);
  if (parsed.opacity >= 0.999) {
    return parsed.color;
  }
  const u = argb >>> 0;
  return `rgba(${(u >>> 16) & 0xff},${(u >>> 8) & 0xff},${u & 0xff},${parsed.opacity})`;
}

function resolveColorProp(val: Object | undefined, inherited: string): string {
  if (typeof val === "number") return argbToCssString(val);
  if (typeof val === "string" && val.length > 0) return val;
  return inherited;
}

function resolveBrush(val: Object | undefined, currentColor: string): string | undefined {
  if (val === undefined || val === null) return undefined;
  if (typeof val === "string") return val === "currentColor" ? currentColor : val;
  if (typeof val === "number") return argbToCssString(val);
  if (typeof val === "object") {
    const brush = val as SvgBrush;
    if (brush.type === 0 && typeof brush.payload === "number") return argbToCssString(brush.payload);
    if (brush.type === 1 && typeof brush.brushRef === "string" && brush.brushRef.length > 0) {
      return `url(#${escapeXml(brush.brushRef)})`;
    }
    if (brush.type === 2) return currentColor;
  }
  return undefined;
}

function asDim(val: Object | undefined): string | undefined {
  if (typeof val === "number" && Number.isFinite(val)) return String(val);
  if (typeof val === "string" && val.length > 0) return escapeXml(val);
  return undefined;
}

function buildCommonAttrs(raw: Record<string, Object>, currentColor: string): string {
  const attrs: string[] = [];
  const fill = resolveBrush(raw["fill"], currentColor);
  if (fill !== undefined) attrs.push(`fill="${fill}"`);
  const stroke = resolveBrush(raw["stroke"], currentColor);
  if (stroke !== undefined) attrs.push(`stroke="${stroke}"`);
  const fillOpacity = raw["fillOpacity"];
  if (typeof fillOpacity === "number" && Number.isFinite(fillOpacity)) attrs.push(`fill-opacity="${fillOpacity}"`);
  const strokeOpacity = raw["strokeOpacity"];
  if (typeof strokeOpacity === "number" && Number.isFinite(strokeOpacity)) attrs.push(`stroke-opacity="${strokeOpacity}"`);
  const opacity = raw["opacity"];
  if (typeof opacity === "number" && Number.isFinite(opacity) && opacity < 1) attrs.push(`opacity="${opacity}"`);
  const strokeWidth = asDim(raw["strokeWidth"]);
  if (strokeWidth !== undefined) attrs.push(`stroke-width="${strokeWidth}"`);
  const fillRule = raw["fillRule"];
  if (fillRule === 0 || fillRule === "evenodd") attrs.push(`fill-rule="evenodd"`);
  else if (fillRule === 1 || fillRule === "nonzero") attrs.push(`fill-rule="nonzero"`);
  const linecap = raw["strokeLinecap"];
  if (linecap === 0) attrs.push(`stroke-linecap="butt"`);
  else if (linecap === 1) attrs.push(`stroke-linecap="round"`);
  else if (linecap === 2) attrs.push(`stroke-linecap="square"`);
  const linejoin = raw["strokeLinejoin"];
  if (linejoin === 0) attrs.push(`stroke-linejoin="miter"`);
  else if (linejoin === 1) attrs.push(`stroke-linejoin="round"`);
  else if (linejoin === 2) attrs.push(`stroke-linejoin="bevel"`);
  const dashArray = raw["strokeDasharray"];
  if (Array.isArray(dashArray) && dashArray.length > 0) {
    attrs.push(`stroke-dasharray="${(dashArray as Object[]).map((v) => String(v)).join(",")}"`);
  }
  const dashOffset = raw["strokeDashoffset"];
  if (typeof dashOffset === "number" && Number.isFinite(dashOffset)) attrs.push(`stroke-dashoffset="${dashOffset}"`);
  const matrix = raw["matrix"];
  if (Array.isArray(matrix) && matrix.length >= 6) {
    const m = matrix as number[];
    if (!(m[0] === 1 && m[1] === 0 && m[2] === 0 && m[3] === 1 && m[4] === 0 && m[5] === 0)) {
      attrs.push(`transform="matrix(${m[0]} ${m[1]} ${m[2]} ${m[3]} ${m[4]} ${m[5]})"`);
    }
  }
  const clipPath = raw["clipPath"];
  if (typeof clipPath === "string" && clipPath.length > 0) attrs.push(`clip-path="url(#${escapeXml(clipPath)})"`);
  return attrs.length > 0 ? " " + attrs.join(" ") : "";
}

function buildGradientStops(raw: Record<string, Object>): string {
  const arr = raw["gradient"];
  if (!Array.isArray(arr) || arr.length < 2) return "";
  const nums = arr as number[];
  const stops: string[] = [];
  for (let i = 0; i + 1 < nums.length; i += 2) {
    const offset = Math.max(0, Math.min(1, Number(nums[i]) || 0));
    const parsed = argbToCss(Number(nums[i + 1]) || 0);
    stops.push(`<stop offset="${Math.round(offset * 10000) / 100}%" stop-color="${parsed.color}" stop-opacity="${parsed.opacity}" />`);
  }
  return stops.join("");
}

@Component
export struct OriginalSvgView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;
  @State private svgDataUri: string = "";
  private unsubscribers: Array<() => void> = [];
  private subscribedTags: Set<Tag> = new Set();
  private lastSvgXml: string = "";
  private rebuildTimer: number = -1;

  aboutToAppear(): void {
    this.rebuildSvg();
  }

  aboutToDisappear(): void {
    if (this.rebuildTimer !== -1) {
      clearTimeout(this.rebuildTimer);
      this.rebuildTimer = -1;
    }
    for (const unsub of this.unsubscribers) {
      try { unsub(); } catch (_) {}
    }
    this.unsubscribers = [];
    this.subscribedTags.clear();
  }

  private scheduleRebuild(): void {
    if (this.rebuildTimer !== -1) return;
    this.rebuildTimer = setTimeout((): void => {
      this.rebuildTimer = -1;
      this.rebuildSvg();
    }, 0);
  }

  private ensureSubscribed(tag: Tag): void {
    if (this.subscribedTags.has(tag)) return;
    this.subscribedTags.add(tag);
    this.unsubscribers.push(this.ctx.descriptorRegistry.subscribeToDescriptorChanges(tag, () => {
      this.scheduleRebuild();
    }));
  }

  private getDesc(tag: Tag): SvgDescriptorLike | undefined {
    const desc = this.ctx.descriptorRegistry.getDescriptor(tag) as Object | undefined;
    return desc ? (desc as SvgDescriptorLike) : undefined;
  }

  private renderNode(tag: Tag, inheritedColor: string): string {
    this.ensureSubscribed(tag);
    const desc = this.getDesc(tag);
    if (!desc) return "";
    const raw: Record<string, Object> = desc.rawProps ?? {};
    const currentColor = resolveColorProp(raw["color"], inheritedColor);
    const type = desc.type ?? "";
    const childrenTags: Tag[] = desc.childrenTags ?? [];
    const renderChildren = (): string => {
      let out = "";
      for (const childTag of childrenTags) out += this.renderNode(childTag, currentColor);
      return out;
    };

    if (type === "RNSVGDefs") return `<defs>${renderChildren()}</defs>`;
    if (type === "RNSVGClipPath") {
      const id = typeof raw["name"] === "string" ? escapeXml(raw["name"] as string) : "";
      return `<clipPath id="${id}">${renderChildren()}</clipPath>`;
    }
    if (type === "RNSVGLinearGradient") {
      const id = typeof raw["name"] === "string" ? escapeXml(raw["name"] as string) : "";
      const units = raw["gradientUnits"] === 1 ? "userSpaceOnUse" : "objectBoundingBox";
      const x1 = asDim(raw["x1"]) ?? "0%";
      const y1 = asDim(raw["y1"]) ?? "0%";
      const x2 = asDim(raw["x2"]) ?? "100%";
      const y2 = asDim(raw["y2"]) ?? "0%";
      return `<linearGradient id="${id}" gradientUnits="${units}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">${buildGradientStops(raw)}</linearGradient>`;
    }
    if (type === "RNSVGRadialGradient") {
      const id = typeof raw["name"] === "string" ? escapeXml(raw["name"] as string) : "";
      const units = raw["gradientUnits"] === 1 ? "userSpaceOnUse" : "objectBoundingBox";
      const cx = asDim(raw["cx"]) ?? "50%";
      const cy = asDim(raw["cy"]) ?? "50%";
      const fx = asDim(raw["fx"]) ?? cx;
      const fy = asDim(raw["fy"]) ?? cy;
      const r = asDim(raw["rx"]) ?? asDim(raw["ry"]) ?? "50%";
      return `<radialGradient id="${id}" gradientUnits="${units}" cx="${cx}" cy="${cy}" fx="${fx}" fy="${fy}" r="${r}">${buildGradientStops(raw)}</radialGradient>`;
    }
    if (type === "RNSVGGroup") return `<g${buildCommonAttrs(raw, currentColor)}>${renderChildren()}</g>`;
    if (type === "RNSVGPath") {
      const d = typeof raw["d"] === "string" ? escapeXml(raw["d"] as string) : "";
      return `<path d="${d}"${buildCommonAttrs(raw, currentColor)} />`;
    }
    if (type === "RNSVGCircle") {
      return `<circle cx="${asDim(raw["cx"]) ?? "0"}" cy="${asDim(raw["cy"]) ?? "0"}" r="${asDim(raw["r"]) ?? "0"}"${buildCommonAttrs(raw, currentColor)} />`;
    }
    if (type === "RNSVGRect") {
      const rx = asDim(raw["rx"]);
      const ry = asDim(raw["ry"]);
      const rAttr = (rx ? ` rx="${rx}"` : "") + (ry ? ` ry="${ry}"` : "");
      return `<rect x="${asDim(raw["x"]) ?? "0"}" y="${asDim(raw["y"]) ?? "0"}" width="${asDim(raw["width"]) ?? "0"}" height="${asDim(raw["height"]) ?? "0"}"${rAttr}${buildCommonAttrs(raw, currentColor)} />`;
    }
    if (type === "RNSVGEllipse") {
      return `<ellipse cx="${asDim(raw["cx"]) ?? "0"}" cy="${asDim(raw["cy"]) ?? "0"}" rx="${asDim(raw["rx"]) ?? "0"}" ry="${asDim(raw["ry"]) ?? "0"}"${buildCommonAttrs(raw, currentColor)} />`;
    }
    if (type === "RNSVGLine") {
      return `<line x1="${asDim(raw["x1"]) ?? "0"}" y1="${asDim(raw["y1"]) ?? "0"}" x2="${asDim(raw["x2"]) ?? "0"}" y2="${asDim(raw["y2"]) ?? "0"}"${buildCommonAttrs(raw, currentColor)} />`;
    }
    if (type === "RNSVGText" || type === "RNSVGTSpan") {
      const tagName = type === "RNSVGText" ? "text" : "tspan";
      const content = typeof raw["content"] === "string" ? escapeXml(raw["content"] as string) : "";
      const xArr = raw["x"];
      const yArr = raw["y"];
      const x = Array.isArray(xArr) && xArr.length > 0 ? String((xArr as Object[])[0]) : asDim(xArr);
      const y = Array.isArray(yArr) && yArr.length > 0 ? String((yArr as Object[])[0]) : asDim(yArr);
      const pos = (x ? ` x="${escapeXml(x)}"` : "") + (y ? ` y="${escapeXml(y)}"` : "");
      const font = raw["font"] as Record<string, Object> | undefined;
      let fontAttrs = "";
      if (font) {
        if (font["fontSize"] !== undefined) fontAttrs += ` font-size="${String(font["fontSize"])}"`;
        if (font["fontWeight"] !== undefined) fontAttrs += ` font-weight="${String(font["fontWeight"])}"`;
        if (typeof font["textAnchor"] === "string") fontAttrs += ` text-anchor="${escapeXml(font["textAnchor"] as string)}"`;
      }
      return `<${tagName}${pos}${fontAttrs}${buildCommonAttrs(raw, currentColor)}>${content}${renderChildren()}</${tagName}>`;
    }
    return renderChildren();
  }

  private rebuildSvg(): void {
    this.ensureSubscribed(this.tag);
    const root = this.getDesc(this.tag);
    if (!root) return;
    const raw: Record<string, Object> = root.rawProps ?? {};
    const rootColor = resolveColorProp(raw["color"], "#000000");
    const frameW = root.layoutMetrics?.frame?.size?.width ?? 24;
    const frameH = root.layoutMetrics?.frame?.size?.height ?? 24;
    const minX = typeof raw["minX"] === "number" ? (raw["minX"] as number) : 0;
    const minY = typeof raw["minY"] === "number" ? (raw["minY"] as number) : 0;
    const vbW = typeof raw["vbWidth"] === "number" && (raw["vbWidth"] as number) > 0 ? (raw["vbWidth"] as number) : frameW;
    const vbH = typeof raw["vbHeight"] === "number" && (raw["vbHeight"] as number) > 0 ? (raw["vbHeight"] as number) : frameH;

    let body = "";
    for (const childTag of (root.childrenTags ?? [])) {
      body += this.renderNode(childTag, rootColor);
    }
    if (body.length === 0) {
      this.svgDataUri = "";
      return;
    }
    const svgXml = `<svg xmlns="http://www.w3.org/2000/svg" width="${vbW}" height="${vbH}" viewBox="${minX} ${minY} ${vbW} ${vbH}">${body}</svg>`;
    if (svgXml === this.lastSvgXml && this.svgDataUri.length > 0) return;
    this.lastSvgXml = svgXml;
    try {
      const cacheDir = this.ctx.uiAbilityContext.cacheDir;
      const key = fnv1aHex(svgXml);
      const filePath = `${cacheDir}/rnsvg_${key}.svg`;
      if (!writtenSvgCache.has(key)) {
        const bytes = new util.TextEncoder().encodeInto(svgXml);
        const file = fs.openSync(filePath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(file.fd, bytes.buffer);
        } finally {
          fs.closeSync(file);
        }
        writtenSvgCache.add(key);
      }
      this.svgDataUri = `file://${filePath}`;
    } catch (_) {
      this.svgDataUri = "";
    }
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      if (this.svgDataUri.length > 0) {
        Image(this.svgDataUri)
          .width("100%")
          .height("100%")
          .objectFit(ImageFit.Contain)
      }
    }
  }
}
