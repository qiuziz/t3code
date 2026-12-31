import { OriginalWebView } from './OriginalWebView';
import { OriginalTunnelWebView, T3_PREVIEW_TUNNEL_NAME } from './OriginalTunnelWebView';
import { OriginalReviewDiffView } from './OriginalReviewDiffView';
import { ENRICHED_MARKDOWN_NAME, ENRICHED_MARKDOWN_TEXT_NAME, buildOriginalEnrichedMarkdownView } from './OriginalEnrichedMarkdown';
import { OriginalSvgView, OriginalSvgChildNoop, RNSVG_SVG_VIEW_NAME, RNSVG_SVG_VIEW_ANDROID_NAME, RNSVG_CHILD_VIEW_NAMES } from './OriginalSvgView';
import { customScan, scanBarcode, scanCore } from '@kit.ScanKit';
import { common } from '@kit.AbilityKit';
import {
  ComponentBuilderContext,
  Descriptor,
  RNComponentContext,
  RNOHPackage,
  RNViewBase,
  Tag,
} from '@rnoh/react-native-openharmony';
import { display, window } from '@kit.ArkUI';
import { BusinessError, deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { KeyCode } from '@kit.InputKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { resolveSfSymbolResource } from './OriginalSymbolMap';
import {
  clearOriginalComposerLiveState,
  updateOriginalComposerLiveState,
} from './OriginalT3ComposerEditorModule';

const RNS_SCREEN_CONTENT_WRAPPER_NAME: string = 'RNSScreenContentWrapper';
const RNS_SCROLL_VIEW_MARKER_NAME: string = 'RNSScrollViewMarker';
const T3_COMPOSER_EDITOR_NAME: string = 'ViewManagerAdapter_T3ComposerEditor';
const SYMBOL_MODULE_NAME: string = 'ViewManagerAdapter_SymbolModule';
const EXPO_BLUR_VIEW_NAME: string = 'ViewManagerAdapter_ExpoBlur_ExpoBlurView';
const EXPO_GLASS_VIEW_NAME: string = 'ViewManagerAdapter_ExpoGlassEffect_GlassView';
const EXPO_GLASS_CONTAINER_NAME: string = 'ViewManagerAdapter_ExpoGlassEffect_GlassContainer';
const MENU_VIEW_NAME: string = 'MenuView';
const T3_TERMINAL_SURFACE_NAME: string = 'ViewManagerAdapter_T3TerminalSurface';
const T3_REVIEW_DIFF_SURFACE_NAME: string = 'ViewManagerAdapter_T3ReviewDiffSurface';
const EXPO_CAMERA_VIEW_NAME: string = 'ViewManagerAdapter_ExpoCamera';
const T3_LAYOUT_METRICS_NAME: string = 'ViewManagerAdapter_T3NativeControls_LayoutMetrics';
const RNS_SEARCH_BAR_NAME: string = 'RNSSearchBar';
const T3_SEGMENTED_CONTROL_NAME: string = 'ViewManagerAdapter_T3NativeControls_SegmentedControl';
const T3_PRESENTATION_SOURCE_NAME: string = 'ViewManagerAdapter_T3NativeControls_PresentationSource';
const HARMONY_WEB_VIEW_NAME: string = 'HarmonyWebView';
const FROSTED_CUTOUT_NAME: string = 'ViewManagerAdapter_T3NativeControls_FrostedCutout';
const T3_KEYBOARD_COMMANDS_NAME: string = 'ViewManagerAdapter_T3KeyboardCommands';

interface LayoutSafeAreaPayload {
  top: number;
  bottom: number;
  left: number;
  right: number;
}

interface LayoutReservedRegion {
  kind: string;
  x: number;
  y: number;
  width: number;
  height: number;
}

interface LayoutMetricsPayload {
  width: number;
  height: number;
  hasHinge: boolean;
  horizontalSizeClass: string;
  verticalBarEdge: string;
  safeArea: LayoutSafeAreaPayload;
  reservedRegions: LayoutReservedRegion[];
}

interface BarcodeScannedPayload {
  type: string;
  data: string;
  raw: string;
}

interface CameraMountErrorPayload {
  message: string;
}

interface TerminalSurfaceRawProps {
  terminalKey?: string;
  initialBuffer?: string;
  fontSize?: number;
  fontFamily?: string;
  focusRequest?: number;
  captureRequest?: number;
  autoFocus?: boolean;
  readOnly?: boolean;
  backgroundColor?: string;
  foregroundColor?: string;
}

interface TerminalResizePayload {
  cols: number;
  rows: number;
}

interface TerminalInputPayload {
  data: string;
}

interface TerminalCapturePayload {
  text: string;
}

function stripAnsiEscapeCodes(input: string): string {
  return input.replace(/\u001b\[[0-9;?]*[ -/]*[@-~]/g, '').replace(/\r\n/g, '\n');
}

interface MenuActionAttributes {
  destructive?: boolean;
  disabled?: boolean;
  hidden?: boolean;
}

interface MenuActionItem {
  id?: string;
  title?: string;
  subtitle?: string;
  state?: string;
  image?: string;
  displayInline?: boolean;
  attributes?: MenuActionAttributes;
  subactions?: Array<MenuActionItem>;
}

interface MenuViewRawProps {
  actions?: Array<MenuActionItem>;
  actionsHash?: string;
  title?: string;
  shouldOpenOnLongPress?: boolean;
}

interface MenuEventPayload {
  event: string;
}

interface FlattenedMenuEntry {
  id: string;
  title: string;
  subtitle: string;
  destructive: boolean;
  disabled: boolean;
  selected: boolean;
  symbolName: string;
}

function flattenMenuActions(actions: Array<MenuActionItem> | undefined, out: Array<FlattenedMenuEntry>): void {
  if (!actions || !Array.isArray(actions)) {
    return;
  }
  for (let i = 0; i < actions.length; i++) {
    const item = actions[i];
    if (!item || item.attributes?.hidden === true) {
      continue;
    }
    const sub = item.subactions;
    if (sub && Array.isArray(sub) && sub.length > 0) {
      flattenMenuActions(sub, out);
      continue;
    }
    const title: string = typeof item.title === 'string' ? item.title : '';
    const id: string = typeof item.id === 'string' && item.id.length > 0 ? item.id : title;
    if (title.length === 0 && id.length === 0) {
      continue;
    }
    out.push({
      id: id,
      title: title.length > 0 ? title : id,
      subtitle: typeof item.subtitle === 'string' ? item.subtitle : '',
      destructive: item.attributes?.destructive === true,
      disabled: item.attributes?.disabled === true,
      selected: item.state === 'on',
      symbolName: typeof item.image === 'string' ? item.image : '',
    });
  }
}

interface BlurGlassRawProps {
  tint?: string;
  intensity?: number;
  glassEffectStyle?: string;
  colorScheme?: string;
}

function resolveBlurStyle(raw: BlurGlassRawProps, isGlass: boolean): BlurStyle {
  if (isGlass) {
    return raw.glassEffectStyle === 'clear' ? BlurStyle.COMPONENT_ULTRA_THIN : BlurStyle.Thin;
  }
  const intensity: number = typeof raw.intensity === 'number' ? raw.intensity : 50;
  if (intensity <= 20) {
    return BlurStyle.COMPONENT_ULTRA_THIN;
  }
  if (intensity >= 75) {
    return BlurStyle.Thick;
  }
  return BlurStyle.Regular;
}

function resolveBlurColorMode(raw: BlurGlassRawProps): ThemeColorMode {
  const hint: string = (raw.tint ?? raw.colorScheme ?? '').toLowerCase();
  if (hint.includes('dark')) {
    return ThemeColorMode.DARK;
  }
  if (hint.includes('light')) {
    return ThemeColorMode.LIGHT;
  }
  return ThemeColorMode.SYSTEM;
}

interface SymbolRawProps {
  name?: string;
  tint?: number | string;
  tintColor?: number | string;
  colors?: Array<number | string>;
  size?: number;
  weight?: string;
  type?: string;
}

function parseRnColorToHex(value: number | string | undefined): string {
  if (typeof value === 'string' && value.length > 0) {
    return value;
  }
  if (typeof value === 'number' && Number.isFinite(value)) {
    const u32: number = (value >>> 0);
    const hex: string = u32.toString(16).padStart(8, '0');
    return '#' + hex;
  }
  return '';
}

function mapSymbolFontWeight(weight: string | undefined): FontWeight {
  switch (weight) {
    case 'ultraLight':
    case 'thin':
      return FontWeight.Lighter;
    case 'light':
      return FontWeight.Lighter;
    case 'medium':
      return FontWeight.Medium;
    case 'semibold':
    case 'bold':
      return FontWeight.Bold;
    case 'heavy':
    case 'black':
      return FontWeight.Bolder;
    default:
      return FontWeight.Regular;
  }
}

function mapSymbolRenderingStrategy(type: string | undefined): SymbolRenderingStrategy {
  switch (type) {
    case 'hierarchical':
      return SymbolRenderingStrategy.MULTIPLE_OPACITY;
    case 'palette':
    case 'multicolor':
      return SymbolRenderingStrategy.MULTIPLE_COLOR;
    default:
      return SymbolRenderingStrategy.SINGLE;
  }
}

interface ComposerRawProps {
  controlledDocumentJson?: string;
  themeJson?: string;
  placeholder?: string;
  fontSize?: number;
  lineHeight?: number;
  editable?: boolean;
  readOnly?: boolean;
  enterBehavior?: string;
  maxInputChars?: number;
}

interface ComposerControlledDoc {
  value?: string;
  eventCount?: number;
  mostRecentEventCount?: number;
  resetGeneration?: number;
}

interface ComposerPasteImagesPayload {
  uris: string[];
}

interface ComposerTheme {
  text?: string;
  placeholder?: string;
  tint?: string;
}

interface ComposerSelectionPayload {
  start: number;
  end: number;
}

interface ComposerChangePayload {
  eventCount: number;
  resetGeneration: number;
  value: string;
  selection: ComposerSelectionPayload;
}

interface ComposerSizePayload {
  width: number;
  height: number;
}

interface ComposerSubmitPayload {
  alternate: boolean;
}
interface ComposerPastePayload {
  pasteEventCount: number;
  text: string;
}
interface TerminalPastePayload {
  text: string;
}

interface KeyboardCommandPayload {
  command: string;
}

@Component
struct OriginalPassthroughView {
  public ctx!: RNComponentContext;
  public tag: number = 0;

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      ContentSlot(this.ctx.getContentForTag(this.tag))
    }
  }
}

@Component
struct OriginalComposerEditorView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private textValue: string = '';
  @State private placeholderText: string = '';
  @State private textColor: string = '#E5E7EB';
  @State private placeholderColor: string = '#9CA3AF';
  @State private caretColor: string = '#D9468F';
  @State private fontSizeVp: number = 16;
  @State private isEditable: boolean = true;
  @State private maxChars: number = 100000;
  @State private enterBehavior: string = 'newline';
  private eventCount: number = 0;
  private resetGeneration: number = 0;
  private pasteEventCount: number = 0;
  private selectionStart: number = 0;
  private selectionEnd: number = 0;
  private syncingFromProps: boolean = false;
  private controller: TextAreaController = new TextAreaController();

  // NATIVE-04 image paste. iOS T3ComposerEditorView.swift:285-296 sends pasted images as
  // temporary files and does not insert them as text; :589-609 writes
  // temporaryDirectory/t3-composer-paste/<uuid>.png and returns url.absoluteString;
  // :712-714 emits onComposerPasteImages { uris, resetGeneration }.
  private handleComposerPaste(value: string, event: PasteEvent): void {
    // preventDefault only works synchronously inside onPaste, so read the pasteboard synchronously.
    let data: pasteboard.PasteData | undefined = undefined;
    try {
      data = pasteboard.getSystemPasteboard().getDataSync();
    } catch (_err) {
      data = undefined;
    }
    if (data !== undefined && data.hasType(pasteboard.MIMETYPE_PIXELMAP)) {
      if (event && event.preventDefault) {
        event.preventDefault();
      }
      this.pasteClipboardImages(data);
      return;
    }
    this.emitTextPaste(value);
  }

  private emitTextPaste(value: string): void {
    this.pasteEventCount += 1;
    this.publishLiveState();
    const payload: ComposerPastePayload = {
      pasteEventCount: this.pasteEventCount,
      text: value,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerPaste', payload);
  }

  private async pasteClipboardImages(data: pasteboard.PasteData): Promise<void> {
    try {
      const uris: string[] = [];
      const count: number = data.getRecordCount();
      for (let i = 0; i < count; i++) {
        const record: pasteboard.PasteDataRecord = data.getRecord(i);
        if (!record || record.mimeType !== pasteboard.MIMETYPE_PIXELMAP) {
          continue;
        }
        const pixelMap: image.PixelMap | undefined = record.pixelMap;
        if (!pixelMap) {
          continue;
        }
        const uri: string | null = await this.writeTemporaryPastedImage(pixelMap);
        if (uri !== null) {
          uris.push(uri);
        }
      }
      if (uris.length === 0 && data.hasType(pasteboard.MIMETYPE_PIXELMAP)) {
        const primary: image.PixelMap = data.getPrimaryPixelMap();
        const uri: string | null = primary ? await this.writeTemporaryPastedImage(primary) : null;
        if (uri !== null) {
          uris.push(uri);
        }
      }
      if (uris.length === 0) {
        // iOS T3ComposerEditorView.swift:563 still returns the destination URL when a copy fails,
        // so JS reports the missing file. Do the same instead of dropping the paste silently.
        uris.push(this.failedPasteImageUri());
      }
      const payload: ComposerPasteImagesPayload = { uris: uris };
      this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerPasteImages', payload);
    } catch (err) {
      hilog.warn(0x0000, 'T3Paste', 'pasteClipboardImages failed: %{public}s', String(err));
      const payload: ComposerPasteImagesPayload = { uris: [this.failedPasteImageUri()] };
      this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerPasteImages', payload);
    }
  }

  private failedPasteImageUri(): string {
    try {
      const cacheDir: string = (getContext(this) as common.UIAbilityContext).cacheDir;
      return 'file://' + cacheDir + '/t3-composer-paste/' + util.generateRandomUUID(true) + '.png';
    } catch (_err) {
      return 'file:///dev/null/t3-composer-paste-failed.png';
    }
  }

  private async writeTemporaryPastedImage(pixelMap: image.PixelMap): Promise<string | null> {
    let packer: image.ImagePacker | undefined = undefined;
    try {
      const cacheDir: string = (getContext(this) as common.UIAbilityContext).cacheDir;
      const dir: string = cacheDir + '/t3-composer-paste';
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      this.removeStalePastedImages(dir);
      const path: string = dir + '/' + util.generateRandomUUID(true) + '.png';
      try {
        packer = image.createImagePacker();
        const options: image.PackingOption = { format: 'image/png', quality: 100 };
        const bytes: ArrayBuffer = await packer.packToData(pixelMap, options);
        const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
        try {
          fileIo.writeSync(file.fd, bytes);
        } finally {
          fileIo.closeSync(file);
        }
        return 'file://' + path;
      } catch (err) {
        // Keep the destination URI. JS then reports the missing file instead of seeing no event.
        hilog.warn(0x0000, 'T3Paste', 'writeTemporaryPastedImage failed: %{public}s', String(err));
        return 'file://' + path;
      }
    } catch (err) {
      hilog.warn(0x0000, 'T3Paste', 'writeTemporaryPastedImage directory failed: %{public}s', String(err));
      return this.failedPasteImageUri();
    } finally {
      if (packer !== undefined) {
        try {
          packer.release();
        } catch (_e) {
        }
      }
    }
  }

  private removeStalePastedImages(dir: string): void {
    try {
      const cutoff: number = Date.now() - 60 * 60 * 1000;
      const names: string[] = fileIo.listFileSync(dir);
      for (const name of names) {
        const path: string = dir + '/' + name;
        try {
          const stat = fileIo.statSync(path);
          if (stat.isFile() && stat.mtime * 1000 < cutoff) {
            fileIo.unlinkSync(path);
          }
        } catch (_e) {
        }
      }
    } catch (_e) {
    }
  }

  private publishLiveState(): void {
    updateOriginalComposerLiveState(
      this.tag,
      this.textValue,
      this.selectionStart,
      this.selectionEnd,
      this.eventCount,
      this.pasteEventCount,
    );
  }

  private requestEditorFocus(): void {
    if (!this.isEditable) return;
    try {
      this.getUIContext().getFocusController().requestFocus(`t3-composer-editor-${this.tag}`);
    } catch (_e) {
    }
  }
  private unregisterDescriptor?: () => void;
  private unregisterCommand?: () => void;

  private applyDescriptor(desc: Descriptor | undefined): void {
    if (!desc || !desc.rawProps) {
      return;
    }
    const raw: ComposerRawProps = desc.rawProps as ComposerRawProps;
    if (typeof raw.placeholder === 'string') {
      this.placeholderText = raw.placeholder;
    }
    if (typeof raw.fontSize === 'number' && raw.fontSize > 8 && raw.fontSize < 64) {
      this.fontSizeVp = raw.fontSize;
    }
    if (typeof raw.maxInputChars === 'number' && raw.maxInputChars > 0) {
      this.maxChars = raw.maxInputChars;
    }
    const editableProp: boolean = raw.editable !== false;
    const readOnlyProp: boolean = raw.readOnly === true;
    this.isEditable = editableProp && !readOnlyProp;
    const rawRec = desc.rawProps as Record<string, Object>;
    if (typeof rawRec['enterBehavior'] === 'string') {
      this.enterBehavior = rawRec['enterBehavior'] as string;
    }

    if (typeof raw.themeJson === 'string' && raw.themeJson.length > 0) {
      try {
        const theme: ComposerTheme = JSON.parse(raw.themeJson) as ComposerTheme;
        if (typeof theme.text === 'string' && theme.text.length > 0) {
          this.textColor = theme.text;
        }
        if (typeof theme.placeholder === 'string' && theme.placeholder.length > 0) {
          this.placeholderColor = theme.placeholder;
        }
        if (typeof theme.tint === 'string' && theme.tint.length > 0) {
          this.caretColor = theme.tint;
        }
      } catch (_e) {
      }
    }

    if (typeof raw.controlledDocumentJson === 'string' && raw.controlledDocumentJson.length > 0) {
      try {
        const doc: ComposerControlledDoc = JSON.parse(raw.controlledDocumentJson) as ComposerControlledDoc;
        const incomingGen: number = typeof doc.resetGeneration === 'number' ? doc.resetGeneration : this.resetGeneration;
        const genAdvanced: boolean = incomingGen > this.resetGeneration;
        if (genAdvanced) {
          this.resetGeneration = incomingGen;
        }
        const incomingCount: number = typeof doc.mostRecentEventCount === 'number'
          ? doc.mostRecentEventCount
          : (typeof doc.eventCount === 'number' ? doc.eventCount : 0);
        if (typeof doc.value === 'string' && (genAdvanced || incomingCount >= this.eventCount) && doc.value !== this.textValue) {
          this.syncingFromProps = true;
          this.textValue = doc.value;
          this.selectionStart = doc.value.length;
          this.selectionEnd = doc.value.length;
          this.syncingFromProps = false;
        }
      } catch (_e) {
      }
    }
  }

  aboutToAppear(): void {
    const desc = this.ctx.descriptorRegistry.getDescriptor(this.tag);
    this.applyDescriptor(desc);
    this.publishLiveState();
    const rawProps = (desc?.rawProps ?? {}) as Record<string, Object>;
    if (rawProps['autoFocus'] === true) {
      this.requestEditorFocus();
    }
    this.unregisterDescriptor = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor: Descriptor) => {
        this.applyDescriptor(newDescriptor);
        this.publishLiveState();
      }
    );
    this.unregisterCommand = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (commandName: string, args: Object[]) => {
        if (commandName === 'focus') {
          this.requestEditorFocus();
        } else if (commandName === 'blur') {
          this.controller.stopEditing();
          try {
            this.getUIContext().getFocusController().clearFocus();
          } catch (_e) {
          }
        } else if (commandName === 'setSelection' && args.length >= 2) {
          const start: number = Math.max(0, Number(args[0]) || 0);
          const end: number = Math.max(start, Number(args[1]) || start);
          this.selectionStart = start;
          this.selectionEnd = end;
          this.publishLiveState();
          try {
            this.controller.setTextSelection(start, end);
          } catch (_e) {
          }
        }
      }
    );
  }

  aboutToDisappear(): void {
    clearOriginalComposerLiveState(this.tag);
    if (this.unregisterDescriptor) {
      this.unregisterDescriptor();
      this.unregisterDescriptor = undefined;
    }
    if (this.unregisterCommand) {
      this.unregisterCommand();
      this.unregisterCommand = undefined;
    }
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      TextArea({
        text: this.textValue,
        placeholder: this.placeholderText,
        controller: this.controller,
      })
        .id(`t3-composer-editor-${this.tag}`)
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .fontColor(this.textColor)
        .placeholderColor(this.placeholderColor)
        .caretColor(this.caretColor)
        .fontSize(this.fontSizeVp)
        .placeholderFont({ size: this.fontSizeVp })
        .lineHeight(Math.round(this.fontSizeVp * 1.3))
        .maxLength(this.maxChars)
        .enabled(this.isEditable)
        .padding({ left: 0, right: 0, top: 6, bottom: 10 })
        .onChange((value: string) => {
          if (this.syncingFromProps || value === this.textValue) {
            return;
          }
          this.textValue = value;
          this.eventCount += 1;
          this.selectionStart = value.length;
          this.selectionEnd = value.length;
          this.publishLiveState();
          const payload: ComposerChangePayload = {
            eventCount: this.eventCount,
            resetGeneration: this.resetGeneration,
            value: value,
            selection: { start: this.selectionStart, end: this.selectionEnd },
          };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerChange', payload);
        })
        .onTextSelectionChange((selStart: number, selEnd: number) => {
          this.selectionStart = selStart;
          this.selectionEnd = selEnd;
          this.publishLiveState();
        })
        .onFocus(() => {
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerFocus', new Object());
        })
        .onBlur(() => {
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerBlur', new Object());
        })
        .enterKeyType(this.enterBehavior === 'submit' ? EnterKeyType.Send : EnterKeyType.NEW_LINE)
        .onPaste((value: string, event: PasteEvent) => {
          this.handleComposerPaste(value ?? '', event);
        })
        .onSubmit((_enterKey: EnterKeyType) => {
          if (this.enterBehavior === 'submit') {
            const payload: ComposerSubmitPayload = { alternate: false };
            this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerSubmit', payload);
          }
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          const w: number = Number(newArea.width) || 0;
          const h: number = Number(newArea.height) || 0;
          if (w > 0 && h > 0) {
            const payload: ComposerSizePayload = { width: w, height: h };
            this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerContentSizeChange', payload);
          }
        })
    }
  }
}

@Component
struct OriginalSymbolView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private descriptor: Descriptor = {} as Descriptor;
  @State private symbolName: string = '';
  @State private symbolSize: number = 20;
  @State private symbolColors: Array<ResourceColor> = [];
  @State private symbolWeight: FontWeight = FontWeight.Regular;
  @State private renderingStrategy: SymbolRenderingStrategy = SymbolRenderingStrategy.SINGLE;
  private unregisterDescriptorChangesListener?: () => void = undefined;

  private applyDescriptor(desc: Descriptor): void {
    this.descriptor = desc;
    const raw = (desc.rawProps ?? {}) as SymbolRawProps;
    this.symbolName = typeof raw.name === 'string' ? raw.name : '';
    const layoutW: number = desc.layoutMetrics?.frame?.size?.width ?? 0;
    const layoutH: number = desc.layoutMetrics?.frame?.size?.height ?? 0;
    const minLayout: number = (layoutW > 0 && layoutH > 0) ? Math.min(layoutW, layoutH) : 0;
    if (typeof raw.size === 'number' && raw.size > 0) {
      this.symbolSize = raw.size;
    } else if (minLayout > 0) {
      this.symbolSize = minLayout;
    } else {
      this.symbolSize = 20;
    }
    const resolvedColors: Array<ResourceColor> = [];
    if (Array.isArray(raw.colors) && raw.colors.length > 0) {
      for (let i = 0; i < raw.colors.length; i++) {
        const hex: string = parseRnColorToHex(raw.colors[i]);
        if (hex.length > 0) {
          resolvedColors.push(hex);
        }
      }
    }
    if (resolvedColors.length === 0) {
      const tintHex: string = parseRnColorToHex(raw.tint !== undefined ? raw.tint : raw.tintColor);
      if (tintHex.length > 0) {
        resolvedColors.push(tintHex);
      }
    }
    this.symbolColors = resolvedColors;
    this.symbolWeight = mapSymbolFontWeight(raw.weight);
    this.renderingStrategy = mapSymbolRenderingStrategy(raw.type);
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag));
    this.unregisterDescriptorChangesListener = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor) => {
        this.applyDescriptor(newDescriptor as Descriptor);
      }
    );
  }

  aboutToDisappear(): void {
    this.unregisterDescriptorChangesListener?.();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      if (this.symbolName.length > 0 && resolveSfSymbolResource(this.symbolName) !== undefined) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(resolveSfSymbolResource(this.symbolName) as Resource)
            .fontSize(this.symbolSize)
            .fontWeight(this.symbolWeight)
            .renderingStrategy(this.renderingStrategy)
            .fontColor(this.symbolColors.length > 0 ? this.symbolColors : ['#8E8E93'])
        }
        .width('100%')
        .height('100%')
      }
    }
  }
}

@Component
struct OriginalBlurGlassView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  public isGlass: boolean = false;
  @State private blurStyle: BlurStyle = BlurStyle.Thin;
  @State private blurColorMode: ThemeColorMode = ThemeColorMode.SYSTEM;
  @State private blurScale: number = 1.0;
  @State private cornerRadius: number = 0;
  private unregisterDescriptorChangesListener?: () => void = undefined;

  private applyDescriptor(desc: Descriptor): void {
    const raw = (desc.rawProps ?? {}) as BlurGlassRawProps;
    this.blurStyle = resolveBlurStyle(raw, this.isGlass);
    this.blurColorMode = resolveBlurColorMode(raw);
    if (!this.isGlass && typeof raw.intensity === 'number' && Number.isFinite(raw.intensity)) {
      this.blurScale = Math.max(0, Math.min(1, raw.intensity / 100));
    } else {
      this.blurScale = 1.0;
    }
    const rawMap = (desc.rawProps ?? {}) as Record<string, Object>;
    const br = rawMap['borderRadius'] ?? rawMap['borderTopLeftRadius'];
    if (typeof br === 'number' && Number.isFinite(br) && br >= 0) {
      this.cornerRadius = br;
    } else {
      this.cornerRadius = 0;
    }
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag));
    this.unregisterDescriptorChangesListener = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor) => {
        this.applyDescriptor(newDescriptor as Descriptor);
      }
    );
  }

  aboutToDisappear(): void {
    this.unregisterDescriptorChangesListener?.();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ContentSlot(this.ctx.getContentForTag(this.tag))
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.isGlass ? (this.blurColorMode === ThemeColorMode.DARK ? '#1AFFFFFF' : '#B8FFFFFF') : Color.Transparent)
      .border(this.isGlass ? { width: 1, color: this.blurColorMode === ThemeColorMode.DARK ? '#29FFFFFF' : '#1A000000' } : { width: 0 })
      .borderRadius(this.cornerRadius)
      .clip(this.cornerRadius > 0)
      .backgroundBlurStyle(this.blurStyle, {
        colorMode: this.blurColorMode,
        scale: this.blurScale,
      })
    }
  }
}

@Component
struct OriginalMenuView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private entries: Array<FlattenedMenuEntry> = [];
  @State private menuTitle: string = '';
  @State private openOnLongPress: boolean = false;
  @State private isMenuShown: boolean = false;
  private unregisterDescriptorChangesListener?: () => void = undefined;

  private applyDescriptor(desc: Descriptor): void {
    const raw = (desc.rawProps ?? {}) as MenuViewRawProps;
    const flat: Array<FlattenedMenuEntry> = [];
    flattenMenuActions(raw.actions, flat);
    this.entries = flat;
    this.menuTitle = typeof raw.title === 'string' ? raw.title : '';
    this.openOnLongPress = raw.shouldOpenOnLongPress === true;
  }

  private emitMenuEvent(name: string, eventValue: string): void {
    const payload: MenuEventPayload = { event: eventValue };
    this.ctx.rnInstance.emitComponentEvent(this.tag, name, payload);
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag));
    this.unregisterDescriptorChangesListener = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor) => {
        this.applyDescriptor(newDescriptor as Descriptor);
      }
    );
  }

  aboutToDisappear(): void {
    this.unregisterDescriptorChangesListener?.();
  }

  @Builder
  private buildSubtitleMenuItem(entry: FlattenedMenuEntry) {
    Column({ space: 2 }) {
      Text(entry.selected ? ('✓ ' + entry.title) : entry.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(entry.destructive ? Color.Red : undefined)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(entry.subtitle)
        .fontSize(12)
        .opacity(0.65)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .width(260)
  }

  @Builder
  private buildNativeMenu() {
    Menu() {
      if (this.menuTitle.length > 0) {
        MenuItem({ content: this.menuTitle })
          .enabled(false)
      }
      ForEach(this.entries, (entry: FlattenedMenuEntry, index: number) => {
        if (entry.subtitle.length > 0) {
          MenuItem({
            builder: (): void => {
              this.buildSubtitleMenuItem(entry);
            },
          })
            .enabled(!entry.disabled)
            .onClick(() => {
              if (!entry.disabled) {
                this.emitMenuEvent('pressAction', entry.id);
              }
            })
        } else {
          MenuItem({
            content: entry.title,
          })
            .selected(entry.selected)
            .selectIcon(entry.selected)
            .enabled(!entry.disabled)
            .contentFontColor(entry.destructive ? Color.Red : undefined)
            .onClick(() => {
              if (!entry.disabled) {
                this.emitMenuEvent('pressAction', entry.id);
              }
            })
        }
      }, (entry: FlattenedMenuEntry, index: number) => String(index) + ':' + entry.id + ':' + entry.title + ':' + String(entry.selected))
    }
    .constraintSize({ minWidth: 220, maxWidth: 280 })
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      if (this.openOnLongPress) {
        Stack({ alignContent: Alignment.TopStart }) {
          ContentSlot(this.ctx.getContentForTag(this.tag))
        }
        .width('100%')
        .height('100%')
        .bindContextMenu(this.buildNativeMenu(), ResponseType.LongPress, {
          onAppear: () => {
            this.emitMenuEvent('openMenu', '');
          },
          onDisappear: () => {
            this.emitMenuEvent('closeMenu', '');
          },
        })
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          ContentSlot(this.ctx.getContentForTag(this.tag))
          Stack()
            .width('100%')
            .height('100%')
            .backgroundColor(Color.Transparent)
            .onClick(() => {
              if (this.entries.length > 0) {
                this.isMenuShown = true;
              }
            })
        }
        .width('100%')
        .height('100%')
        .bindMenu(this.isMenuShown, this.buildNativeMenu(), {
          onAppear: () => {
            this.emitMenuEvent('openMenu', '');
          },
          onDisappear: () => {
            this.isMenuShown = false;
            this.emitMenuEvent('closeMenu', '');
          },
        })
      }
    }
  }
}

interface TerminalAnsiSpan {
  text: string;
  color: string;
  backgroundColor: string;
  bold: boolean;
  italic: boolean;
  underline: boolean;
}

const ANSI_16_COLORS: string[] = [
  '#4B5563', '#EF4444', '#22C55E', '#EAB308', '#3B82F6', '#D946EF', '#06B6D4', '#E5E7EB',
  '#6B7280', '#F87171', '#4ADE80', '#FACC15', '#60A5FA', '#E879F9', '#22D3EE', '#FFFFFF',
];

function ansi256ToHex(idx: number): string {
  if (idx < 0 || idx > 255) return '#E5E7EB';
  if (idx < 16) return ANSI_16_COLORS[idx];
  if (idx < 232) {
    const n = idx - 16;
    const r = Math.floor(n / 36);
    const g = Math.floor((n % 36) / 6);
    const b = n % 6;
    const toByte = (v: number): string => (v === 0 ? 0 : 55 + v * 40).toString(16).padStart(2, '0');
    return `#${toByte(r)}${toByte(g)}${toByte(b)}`;
  }
  const gray = (8 + (idx - 232) * 10).toString(16).padStart(2, '0');
  return `#${gray}${gray}${gray}`;
}

function ansiComponentToHex(value: number): string {
  const clamped = Number.isFinite(value) ? Math.max(0, Math.min(255, Math.floor(value))) : 0;
  return clamped.toString(16).padStart(2, '0');
}

function parseAnsiTerminalSpans(raw: string, defaultFg: string, defaultBg: string): TerminalAnsiSpan[] {
  if (!raw) return [];
  // Strip OSC sequences and non-SGR CSI sequences while preserving SGR (\x1b[...m)
  const cleaned = raw
    .replace(/\x1b\][^\x07]*(?:\x07|\x1b\\)/g, '')
    .replace(/\x1b\[[0-9;?]*[A-LN-Za-ln-z]/g, '')
    .replace(/\r\n/g, '\n')
    .replace(/\r/g, '');
  const out: TerminalAnsiSpan[] = [];
  let fg = defaultFg;
  let bg = '';
  let bold = false;
  let italic = false;
  let underline = false;
  let inverse = false;
  let i = 0;
  let segStart = 0;
  const pushSeg = (end: number): void => {
    if (end > segStart) {
      const inverseFg = bg.length > 0 ? bg : defaultBg;
      out.push({
        text: cleaned.slice(segStart, end),
        color: inverse ? inverseFg : fg,
        backgroundColor: inverse ? fg : bg,
        bold,
        italic,
        underline,
      });
    }
  };
  while (i < cleaned.length) {
    if (cleaned.charCodeAt(i) === 0x1b && i + 1 < cleaned.length && cleaned.charAt(i + 1) === '[') {
      const mIdx = cleaned.indexOf('m', i + 2);
      if (mIdx > i + 1 && mIdx - i < 48) {
        pushSeg(i);
        const paramStr = cleaned.slice(i + 2, mIdx);
        const parts = paramStr.length === 0 ? [0] : paramStr.split(';').map((s: string) => Number(s));
        let p = 0;
        while (p < parts.length) {
          const code = Number.isFinite(parts[p]) ? parts[p] : 0;
          if (code === 0) {
            fg = defaultFg;
            bg = '';
            bold = false;
            italic = false;
            underline = false;
            inverse = false;
          } else if (code === 1) {
            bold = true;
          } else if (code === 2) {
            fg = '#9CA3AF';
          } else if (code === 3) {
            italic = true;
          } else if (code === 4) {
            underline = true;
          } else if (code === 7) {
            inverse = true;
          } else if (code === 22) {
            bold = false;
          } else if (code === 23) {
            italic = false;
          } else if (code === 24) {
            underline = false;
          } else if (code === 27) {
            inverse = false;
          } else if (code === 39) {
            fg = defaultFg;
          } else if (code === 49) {
            bg = '';
          } else if (code >= 30 && code <= 37) {
            fg = ANSI_16_COLORS[code - 30];
          } else if (code >= 40 && code <= 47) {
            bg = ANSI_16_COLORS[code - 40];
          } else if (code >= 90 && code <= 97) {
            fg = ANSI_16_COLORS[8 + (code - 90)];
          } else if (code >= 100 && code <= 107) {
            bg = ANSI_16_COLORS[8 + (code - 100)];
          } else if (code === 38 && p + 2 < parts.length && parts[p + 1] === 5) {
            fg = ansi256ToHex(parts[p + 2]);
            p += 2;
          } else if (code === 38 && p + 4 < parts.length && parts[p + 1] === 2) {
            fg = `#${ansiComponentToHex(parts[p + 2])}${ansiComponentToHex(parts[p + 3])}${ansiComponentToHex(parts[p + 4])}`;
            p += 4;
          } else if (code === 48 && p + 2 < parts.length && parts[p + 1] === 5) {
            bg = ansi256ToHex(parts[p + 2]);
            p += 2;
          } else if (code === 48 && p + 4 < parts.length && parts[p + 1] === 2) {
            bg = `#${ansiComponentToHex(parts[p + 2])}${ansiComponentToHex(parts[p + 3])}${ansiComponentToHex(parts[p + 4])}`;
            p += 4;
          }
          p += 1;
        }
        i = mIdx + 1;
        segStart = i;
        continue;
      }
    }
    i += 1;
  }
  pushSeg(cleaned.length);
  return out;
}

@Component
struct OriginalTerminalSurfaceView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private bufferText: string = '';
  @State private renderedSpans: TerminalAnsiSpan[] = [];
  private rawBuffer: string = '';

  private updateTerminalBuffer(nextRaw: string): void {
    const capped = nextRaw.length > 200000 ? nextRaw.slice(nextRaw.length - 200000) : nextRaw;
    this.rawBuffer = capped;
    this.bufferText = stripAnsiEscapeCodes(capped);
    this.renderedSpans = parseAnsiTerminalSpans(capped, this.fgColor, this.bgColor);
  }
  @State private fontSizeVp: number = 12;
  @State private bgColor: string = '#111318';
  @State private fgColor: string = '#E5E7EB';
  @State private isReadOnly: boolean = false;
  @State private pendingInput: string = '';
  private terminalKey: string = '';
  private lastFocusRequest: number = 0;
  private lastCaptureRequest: number = 0;
  private lastCols: number = 0;
  private lastRows: number = 0;
  private outputScroller: Scroller = new Scroller();
  private unregisterDescriptorChangesListener?: () => void = undefined;
  private unregisterCommandListener?: () => void = undefined;

  private requestInputFocus(): void {
    if (this.isReadOnly) return;
    try {
      this.getUIContext().getFocusController().requestFocus(`t3-terminal-input-${this.tag}`);
    } catch {
      // ignore focus error before mount
    }
  }

  private scrollOutputToEnd(): void {
    try {
      this.outputScroller.scrollEdge(Edge.Bottom);
    } catch {
      // ignore scroll error before mount
    }
  }

  private applyDescriptor(desc: Descriptor): void {
    const raw = (desc.rawProps ?? {}) as TerminalSurfaceRawProps;
    if (typeof raw.fontSize === 'number' && raw.fontSize > 6 && raw.fontSize < 36) {
      this.fontSizeVp = raw.fontSize;
    }
    const prevFg = this.fgColor;
    const prevBg = this.bgColor;
    if (typeof raw.backgroundColor === 'string' && raw.backgroundColor.length > 0) {
      this.bgColor = raw.backgroundColor;
    }
    if (typeof raw.foregroundColor === 'string' && raw.foregroundColor.length > 0) {
      this.fgColor = raw.foregroundColor;
    }
    if ((prevFg !== this.fgColor || prevBg !== this.bgColor) && this.rawBuffer.length > 0) {
      this.renderedSpans = parseAnsiTerminalSpans(this.rawBuffer, this.fgColor, this.bgColor);
    }
    const nextKey = typeof raw.terminalKey === 'string' ? raw.terminalKey : '';
    if (nextKey !== this.terminalKey) {
      this.terminalKey = nextKey;
      this.updateTerminalBuffer(typeof raw.initialBuffer === 'string' ? raw.initialBuffer : '');
      this.scrollOutputToEnd();
    } else if (typeof raw.initialBuffer === 'string' && raw.initialBuffer.length > 0 && this.rawBuffer.length === 0) {
      this.updateTerminalBuffer(raw.initialBuffer);
      this.scrollOutputToEnd();
    }
    this.isReadOnly = raw.readOnly === true;
    if (typeof raw.focusRequest === 'number' && raw.focusRequest > this.lastFocusRequest) {
      this.lastFocusRequest = raw.focusRequest;
      this.requestInputFocus();
    }
    if (typeof raw.captureRequest === 'number' && raw.captureRequest > this.lastCaptureRequest) {
      this.lastCaptureRequest = raw.captureRequest;
      const capPayload: TerminalCapturePayload = { text: this.bufferText };
      this.ctx.rnInstance.emitComponentEvent(this.tag, 'topCapture', capPayload);
    }
  }

  private handleCommand(commandName: string, args: Object[]): void {
    if (commandName === 'writeOutput') {
      const chunk = args.length > 0 && typeof args[0] === 'string' ? (args[0] as string) : '';
      const reset = args.length > 1 && args[1] === true;
      if (reset) {
        this.updateTerminalBuffer(chunk);
      } else if (chunk.length > 0) {
        this.updateTerminalBuffer(this.rawBuffer + chunk);
      }
      this.scrollOutputToEnd();
      return;
    }
    if (commandName === 'resetInput') {
      this.pendingInput = '';
    }
  }

  aboutToAppear(): void {
    const desc = this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag);
    this.applyDescriptor(desc);
    const raw = (desc?.rawProps ?? {}) as TerminalSurfaceRawProps;
    if (raw.autoFocus === true && !this.isReadOnly) {
      this.requestInputFocus();
    }
    this.unregisterDescriptorChangesListener = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor) => {
        this.applyDescriptor(newDescriptor as Descriptor);
      }
    );
    this.unregisterCommandListener = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (commandName: string, args: Object[]) => {
        this.handleCommand(commandName, args);
      }
    );
  }

  aboutToDisappear(): void {
    this.unregisterDescriptorChangesListener?.();
    this.unregisterCommandListener?.();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Column() {
        Scroll(this.outputScroller) {
          Text() {
            ForEach(this.renderedSpans, (span: TerminalAnsiSpan, idx: number) => {
              Span(span.text)
                .fontColor(span.color)
                .fontWeight(span.bold ? FontWeight.Bold : FontWeight.Normal)
                .fontStyle(span.italic ? FontStyle.Italic : FontStyle.Normal)
                .decoration({
                  type: span.underline ? TextDecorationType.Underline : TextDecorationType.None,
                  color: span.color,
                })
                .textBackgroundStyle({
                  color: span.backgroundColor.length > 0 ? span.backgroundColor : Color.Transparent,
                })
            }, (_span: TerminalAnsiSpan, idx: number) => `term-${idx}`)
          }
            .width('100%')
            .fontSize(this.fontSizeVp)
            .fontColor(this.fgColor)
            .fontFamily('monospace')
            .copyOption(CopyOptions.InApp)
            .padding(8)
        }
        .layoutWeight(1)
        .width('100%')
        .align(Alignment.TopStart)

        if (!this.isReadOnly) {
          TextInput({ text: this.pendingInput, placeholder: '>' })
            .id(`t3-terminal-input-${this.tag}`)
            .width('100%')
            .height(36)
            .fontSize(this.fontSizeVp)
            .fontColor(this.fgColor)
            .backgroundColor('#1C1F26')
            .enterKeyType(EnterKeyType.Send)
            .onChange((val: string) => {
              this.pendingInput = val;
            })
            .onPaste((val: string, event: PasteEvent) => {
              if (val && val.length > 0) {
                if (event && event.preventDefault) {
                  event.preventDefault();
                }
                const payload: TerminalPastePayload = { text: val };
                this.ctx.rnInstance.emitComponentEvent(this.tag, 'topPaste', payload);
              }
            })
            .onSubmit(() => {
              const payload: TerminalInputPayload = { data: this.pendingInput + '\r' };
              this.ctx.rnInstance.emitComponentEvent(this.tag, 'topInput', payload);
              this.pendingInput = '';
            })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.bgColor)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const w: number = Number(newArea.width) || 0;
        const h: number = Number(newArea.height) || 0;
        const charW: number = Math.max(6, this.fontSizeVp * 0.6);
        const lineH: number = Math.max(12, this.fontSizeVp * 1.35);
        const cols: number = Math.max(20, Math.floor((w - 16) / charW));
        const rows: number = Math.max(6, Math.floor((h - (this.isReadOnly ? 16 : 52)) / lineH));
        if (cols !== this.lastCols || rows !== this.lastRows) {
          this.lastCols = cols;
          this.lastRows = rows;
          const payload: TerminalResizePayload = { cols: cols, rows: rows };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'topResize', payload);
        }
      })
    }
  }
}

@Component
struct OriginalExpoCameraView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private xComponentController: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private surfaceWidthVp: number = 360;
  private surfaceHeightVp: number = 360;
  private scanInitialized: boolean = false;
  private scanStarted: boolean = false;
  private disappeared: boolean = false;
  private rescanTimer: number = -1;
  private unregister?: () => void;

  aboutToAppear(): void {
    this.disappeared = false;
    this.unregister = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (): void => {
      this.syncProps();
    });
  }

  aboutToDisappear(): void {
    this.disappeared = true;
    this.clearRescanTimer();
    this.unregister?.();
    this.unregister = undefined;
    void this.stopAndReleaseScanner();
  }

  private clearRescanTimer(): void {
    if (this.rescanTimer >= 0) {
      clearTimeout(this.rescanTimer);
      this.rescanTimer = -1;
    }
  }

  private getRawProps(): Record<string, Object> {
    const desc = this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag);
    return (desc?.rawProps ?? {}) as Record<string, Object>;
  }

  private isActiveProp(): boolean {
    const raw = this.getRawProps();
    return raw['active'] !== false;
  }

  private buildScanOptions(): scanBarcode.ScanOptions {
    const raw = this.getRawProps();
    const settings = raw['barcodeScannerSettings'] as Record<string, Object> | undefined;
    const types = settings?.['barcodeTypes'];
    let scanTypes: Array<scanCore.ScanType> = [scanCore.ScanType.QR_CODE, scanCore.ScanType.ALL];
    if (Array.isArray(types)) {
      const list = types as Array<Object>;
      if (list.length === 1 && list[0] === 'qr') {
        scanTypes = [scanCore.ScanType.QR_CODE];
      }
    }
    return {
      scanTypes: scanTypes,
      enableMultiMode: false,
      enableAlbum: false,
    };
  }

  private syncProps(): void {
    if (this.disappeared) {
      return;
    }
    const active = this.isActiveProp();
    if (!active && this.scanStarted) {
      void this.stopAndReleaseScanner();
      return;
    }
    if (active && !this.scanStarted && this.surfaceId.length > 0) {
      this.startCustomScanIfReady();
    }
    if (this.scanStarted) {
      const raw = this.getRawProps();
      const torch = raw['enableTorch'] === true;
      try {
        if (torch && !customScan.getFlashLightStatus()) {
          customScan.openFlashLight();
        } else if (!torch && customScan.getFlashLightStatus()) {
          customScan.closeFlashLight();
        }
      } catch (_err) {
      }
    }
  }

  private startCustomScanIfReady(): void {
    if (this.disappeared || this.scanStarted || this.surfaceId.length === 0 || !this.isActiveProp()) {
      return;
    }
    try {
      if (!this.scanInitialized) {
        customScan.init(this.buildScanOptions());
        this.scanInitialized = true;
      }
      const width = Math.max(1, Math.round(this.surfaceWidthVp));
      const height = Math.max(1, Math.round(this.surfaceHeightVp));
      const viewControl: customScan.ViewControl = {
        width: width,
        height: height,
        surfaceId: this.surfaceId,
      };
      this.scanStarted = true;
      hilog.info(0x0000, 'T3Camera', 'customScan.start w=%{public}d h=%{public}d', width, height);
      customScan.start(viewControl, (error: BusinessError, result: Array<scanBarcode.ScanResult>): void => {
        if (this.disappeared || !this.scanStarted) {
          return;
        }
        if (error) {
          hilog.warn(0x0000, 'T3Camera', 'customScan callback error code=%{public}d msg=%{public}s', error.code, error.message);
          return;
        }
        if (result && result.length > 0) {
          const first = result[0];
          const value: string = first.originalValue ?? '';
          if (value.length > 0) {
            hilog.info(0x0000, 'T3Camera', 'customScan decoded len=%{public}d', value.length);
            const payload: BarcodeScannedPayload = {
              type: 'qr',
              data: value,
              raw: value,
            };
            this.ctx.rnInstance.emitComponentEvent(this.tag, 'barcodeScanned', payload);
          }
          // Resume scanning after a short cooldown so invalid QR alerts allow re-scanning.
          this.clearRescanTimer();
          this.rescanTimer = setTimeout((): void => {
            this.rescanTimer = -1;
            if (!this.disappeared && this.scanStarted) {
              try {
                customScan.rescan();
              } catch (_err) {
              }
            }
          }, 900);
        }
      });
      this.ctx.rnInstance.emitComponentEvent(this.tag, 'cameraReady', new Object());
    } catch (err) {
      this.scanStarted = false;
      const e = err as BusinessError;
      const msg = e?.message ?? 'Camera scanner failed to start';
      hilog.error(0x0000, 'T3Camera', 'customScan start threw code=%{public}d msg=%{public}s', e?.code ?? -1, msg);
      const errPayload: CameraMountErrorPayload = { message: msg };
      this.ctx.rnInstance.emitComponentEvent(this.tag, 'mountError', errPayload);
    }
  }

  private async stopAndReleaseScanner(): Promise<void> {
    this.clearRescanTimer();
    const wasStarted = this.scanStarted;
    const wasInit = this.scanInitialized;
    this.scanStarted = false;
    this.scanInitialized = false;
    if (wasStarted) {
      try {
        await customScan.stop();
      } catch (_err) {
      }
    }
    if (wasInit) {
      try {
        await customScan.release();
      } catch (_err) {
      }
    }
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack({ alignContent: Alignment.Center }) {
        XComponent({
          id: 't3_expo_camera_' + this.tag,
          type: XComponentType.SURFACE,
          controller: this.xComponentController,
        })
          .width('100%')
          .height('100%')
          .onAreaChange((_oldVal: Area, newVal: Area): void => {
            const w = Number(newVal.width);
            const h = Number(newVal.height);
            if (Number.isFinite(w) && w > 0) this.surfaceWidthVp = w;
            if (Number.isFinite(h) && h > 0) this.surfaceHeightVp = h;
          })
          .onLoad((): void => {
            this.surfaceId = this.xComponentController.getXComponentSurfaceId();
            this.startCustomScanIfReady();
          })

        ContentSlot(this.ctx.getContentForTag(this.tag))
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
    }
  }
}

@Component
struct OriginalLayoutMetricsView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @StorageProp('t3OriginalOwnedPageWidthVp') @Watch('onOwnedPageViewport') private ownedPageWidthVp: number = 0;
  @StorageProp('t3OriginalOwnedPageHeightVp') @Watch('onOwnedPageViewport') private ownedPageHeightVp: number = 0;
  private lastKey: string = '';
  private emitTimer: number = -1;
  private pendingW: number = 0;
  private pendingH: number = 0;
  private safeTopVp: number = 0;
  private safeBottomVp: number = 0;
  private safeLeftVp: number = 0;
  private safeRightVp: number = 0;
  private boundWin: window.Window | undefined = undefined;
  private avoidAreaCallback?: () => void = undefined;
  private sizeChangeCallback?: (size: window.Size) => void = undefined;
  private foldStatusCallback?: (status: display.FoldStatus) => void = undefined;
  private foldStatus: display.FoldStatus = display.FoldStatus.FOLD_STATUS_UNKNOWN;
  private foldReservedRegions: LayoutReservedRegion[] = [];
  private hasFoldMetrics: boolean = false;

  aboutToAppear(): void {
    this.registerFoldStatusListener();
    void this.bindSafeArea();
  }

  private registerFoldStatusListener(): void {
    try {
      if (!display.isFoldable()) {
        return;
      }
      const callback = (_status: display.FoldStatus): void => {
        this.reemitCurrentMetrics();
      };
      this.foldStatusCallback = callback;
      display.on('foldStatusChange', callback);
    } catch (_e) {
      this.foldStatusCallback = undefined;
    }
  }

  private reemitCurrentMetrics(): void {
    if (this.pendingW > 0 && this.pendingH > 0) {
      this.flushArea(this.pendingW, this.pendingH);
    } else if (this.ownedPageWidthVp > 0 && this.ownedPageHeightVp > 0) {
      this.flushArea(this.ownedPageWidthVp, this.ownedPageHeightVp);
    }
  }

  private queryFoldMetrics(): boolean {
    try {
      if (!display.isFoldable()) {
        this.hasFoldMetrics = false;
        this.foldStatus = display.FoldStatus.FOLD_STATUS_UNKNOWN;
        this.foldReservedRegions = [];
        return false;
      }
      const status: display.FoldStatus = display.getFoldStatus();
      const creaseRegion = display.getCurrentFoldCreaseRegion();
      const regions: LayoutReservedRegion[] = [];
      if (creaseRegion && Array.isArray(creaseRegion.creaseRects)) {
        for (let i = 0; i < creaseRegion.creaseRects.length; i++) {
          const rect = creaseRegion.creaseRects[i];
          if (!rect) {
            continue;
          }
          const x = px2vp(rect.left);
          const y = px2vp(rect.top);
          const width = px2vp(rect.width);
          const height = px2vp(rect.height);
          if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(width) || !Number.isFinite(height)) {
            continue;
          }
          if (width <= 0 || height <= 0) {
            continue;
          }
          regions.push({
            kind: 'division',
            x: Math.round(x * 100) / 100,
            y: Math.round(y * 100) / 100,
            width: Math.round(width * 100) / 100,
            height: Math.round(height * 100) / 100,
          });
        }
      }
      this.hasFoldMetrics = true;
      this.foldStatus = status;
      this.foldReservedRegions = regions;
      return true;
    } catch (_e) {
      this.hasFoldMetrics = false;
      this.foldStatus = display.FoldStatus.FOLD_STATUS_UNKNOWN;
      this.foldReservedRegions = [];
      return false;
    }
  }

  private applyWindowAvoidAreas(win: window.Window): void {
    const types: window.AvoidAreaType[] = [
      window.AvoidAreaType.TYPE_SYSTEM,
      window.AvoidAreaType.TYPE_CUTOUT,
      window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR,
    ];
    let topPx = 0;
    let bottomPx = 0;
    let leftPx = 0;
    let rightPx = 0;
    for (let i = 0; i < types.length; i++) {
      const area: window.AvoidArea = win.getWindowAvoidArea(types[i]);
      if (area.topRect.height > topPx) topPx = area.topRect.height;
      if (area.bottomRect.height > bottomPx) bottomPx = area.bottomRect.height;
      if (area.leftRect.width > leftPx) leftPx = area.leftRect.width;
      if (area.rightRect.width > rightPx) rightPx = area.rightRect.width;
    }
    const topVp = Math.round(px2vp(topPx));
    const bottomVp = Math.round(px2vp(bottomPx));
    const leftVp = Math.round(px2vp(leftPx));
    const rightVp = Math.round(px2vp(rightPx));
    if (topVp !== this.safeTopVp || bottomVp !== this.safeBottomVp ||
      leftVp !== this.safeLeftVp || rightVp !== this.safeRightVp) {
      this.safeTopVp = topVp;
      this.safeBottomVp = bottomVp;
      this.safeLeftVp = leftVp;
      this.safeRightVp = rightVp;
      if (this.pendingW > 0 && this.pendingH > 0) {
        this.flushArea(this.pendingW, this.pendingH);
      } else if (this.ownedPageWidthVp > 0 && this.ownedPageHeightVp > 0) {
        this.flushArea(this.ownedPageWidthVp, this.ownedPageHeightVp);
      }
    }
  }

  private async bindSafeArea(): Promise<void> {
    try {
      const win = await window.getLastWindow(getContext(this));
      this.boundWin = win;
      this.applyWindowAvoidAreas(win);
      this.avoidAreaCallback = (): void => {
        if (this.boundWin) {
          this.applyWindowAvoidAreas(this.boundWin);
        }
      };
      win.on('avoidAreaChange', this.avoidAreaCallback);
      this.sizeChangeCallback = (size: window.Size): void => {
        const wVp = Math.round(px2vp(size.width));
        const hVp = Math.round(px2vp(size.height));
        if (Number.isFinite(wVp) && Number.isFinite(hVp) && wVp > 0 && hVp > 0) {
          this.emitArea(wVp, hVp);
        }
      };
      win.on('windowSizeChange', this.sizeChangeCallback);
    } catch (_e) {
    }
  }

  aboutToDisappear(): void {
    if (this.boundWin) {
      if (this.avoidAreaCallback) {
        try {
          this.boundWin.off('avoidAreaChange', this.avoidAreaCallback);
        } catch (_e) {
        }
      }
      if (this.sizeChangeCallback) {
        try {
          this.boundWin.off('windowSizeChange', this.sizeChangeCallback);
        } catch (_e) {
        }
      }
      this.boundWin = undefined;
      this.avoidAreaCallback = undefined;
      this.sizeChangeCallback = undefined;
    }
    if (this.foldStatusCallback) {
      try {
        display.off('foldStatusChange', this.foldStatusCallback);
      } catch (_e) {
      }
      this.foldStatusCallback = undefined;
    }
    if (this.emitTimer !== -1) {
      clearTimeout(this.emitTimer);
      this.emitTimer = -1;
    }
  }

  private flushArea(width: number, height: number): void {
    const w = Math.round(width);
    const h = Math.round(height);
    this.pendingW = w;
    this.pendingH = h;
    // Wide/Duo geometry switches at the same window edge as the native widefold rail
    // (OriginalWorkspaceTabs.isExpandedWide: right edge >= 720vp and height >= 500vp) and the
    // expanded split in apps/mobile/src/lib/layout.ts (EXPANDED_LAYOUT_MIN_WIDTH = 720).
    // Short landscape phone windows keep the compact bottom bar, so they are not wide.
    // Align split-view regular threshold with apps/mobile/src/lib/layout.ts (600vp) and
    // OriginalSplitPolicy.ts so unfolded foldables (e.g. 640-719vp) enter dual-column cleanly,
    // while the right floating rail still follows OriginalWorkspaceTabs.isExpandedWide (>= 720vp).
    const isRegularSplit = w >= 600 && h >= 500;
    const isWideRail = w >= 720 && h >= 500;
    const hasFoldMetrics = this.queryFoldMetrics();
    let hasHinge = isRegularSplit;
    let horizontalSizeClass = isRegularSplit ? 'regular' : 'compact';
    let reservedRegions: LayoutReservedRegion[] = [];
    if (hasFoldMetrics) {
      const isUnfolded = this.foldStatus === display.FoldStatus.FOLD_STATUS_EXPANDED ||
        this.foldStatus === display.FoldStatus.FOLD_STATUS_HALF_FOLDED;
      hasHinge = true;
      horizontalSizeClass = isUnfolded ? 'regular' : 'compact';
      reservedRegions = this.foldReservedRegions;
    }
    let regionKey = '';
    for (let i = 0; i < reservedRegions.length; i++) {
      const region = reservedRegions[i];
      regionKey += `${i > 0 ? ';' : ''}${region.x},${region.y},${region.width},${region.height}`;
    }
    const foldKey = hasFoldMetrics ? `${this.foldStatus}:${regionKey}` : `fallback:${regionKey}`;
    const key = `${w}x${h}:${isRegularSplit ? 1 : 0}:${isWideRail ? 1 : 0}:${hasHinge ? 1 : 0}:${horizontalSizeClass}:${foldKey}:${this.safeTopVp},${this.safeBottomVp},${this.safeLeftVp},${this.safeRightVp}`;
    if (key === this.lastKey) return;
    this.lastKey = key;
    const payload: LayoutMetricsPayload = {
      width: w,
      height: h,
      hasHinge: hasHinge,
      horizontalSizeClass: horizontalSizeClass,
      verticalBarEdge: isWideRail ? 'right' : 'none',
      safeArea: {
        top: this.safeTopVp,
        bottom: this.safeBottomVp,
        left: this.safeLeftVp,
        right: this.safeRightVp,
      },
      reservedRegions: reservedRegions,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'metricsChange', payload);
  }

  private onOwnedPageViewport(): void {
    if (this.ownedPageWidthVp > 0 && this.ownedPageHeightVp > 0) {
      this.emitArea(this.ownedPageWidthVp, this.ownedPageHeightVp);
    }
  }

  private emitArea(width: number, height: number): void {
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) return;
    if (this.lastKey.length === 0) {
      this.flushArea(width, height);
      return;
    }
    this.pendingW = width;
    this.pendingH = height;
    if (this.emitTimer !== -1) clearTimeout(this.emitTimer);
    this.emitTimer = setTimeout((): void => {
      this.emitTimer = -1;
      this.flushArea(this.pendingW, this.pendingH);
    }, 50);
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack()
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
        .onAreaChange((_oldVal: Area, newVal: Area): void => {
          if (this.ownedPageWidthVp > 0 && this.ownedPageHeightVp > 0) {
            this.emitArea(this.ownedPageWidthVp, this.ownedPageHeightVp);
            return;
          }
          this.emitArea(Number(newVal.width), Number(newVal.height));
        })
    }
  }
}


interface SegmentedDescriptorLike {
  rawProps?: Record<string, Object>;
}

interface SegmentedChangePayload {
  index: number;
}

@Component
struct OriginalSegmentedControlView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private labels: string[] = [];
  @State private selectedIndex: number = 0;
  @State private trackColor: string = '#1F242C';
  @State private selectedColor: string = '#323946';
  @State private textColor: string = '#F5F7FA';
  @State private mutedColor: string = '#9AA3B2';
  private unsub?: () => void;

  aboutToAppear(): void {
    this.syncFromDescriptor();
    this.unsub = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (): void => {
      this.syncFromDescriptor();
    });
  }

  aboutToDisappear(): void {
    if (this.unsub) {
      this.unsub();
      this.unsub = undefined;
    }
  }

  private syncFromDescriptor(): void {
    const desc = this.ctx.descriptorRegistry.getDescriptor(this.tag) as Object | undefined;
    if (!desc) return;
    const raw: Record<string, Object> = (desc as SegmentedDescriptorLike).rawProps ?? {};
    const listRaw = raw['labels'] ?? raw['values'] ?? raw['segments'];
    if (Array.isArray(listRaw)) {
      const next: string[] = [];
      for (let i = 0; i < listRaw.length; i++) {
        next.push(String(listRaw[i]));
      }
      this.labels = next;
    }
    const idx = Number(raw['selectedIndex'] ?? 0);
    this.selectedIndex = Number.isFinite(idx) ? idx : 0;
    const isLight = raw['appearance'] === 'light';
    this.trackColor = typeof raw['trackColor'] === 'string' ? (raw['trackColor'] as string) : (isLight ? '#E5E7EB' : '#1F242C');
    this.selectedColor = typeof raw['selectedColor'] === 'string' ? (raw['selectedColor'] as string) : (isLight ? '#FFFFFF' : '#323946');
    this.textColor = typeof raw['textColor'] === 'string' ? (raw['textColor'] as string) : (isLight ? '#111827' : '#F5F7FA');
    this.mutedColor = typeof raw['mutedColor'] === 'string' ? (raw['mutedColor'] as string) : (isLight ? '#6B7280' : '#9AA3B2');
  }

  private selectSegment(index: number): void {
    this.selectedIndex = index;
    const payload: SegmentedChangePayload = { index: index };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'selectionChange', payload);
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Row() {
        ForEach(this.labels, (label: string, idx: number) => {
          Text(label)
            .layoutWeight(1)
            .height('100%')
            .textAlign(TextAlign.Center)
            .fontSize(13)
            .fontWeight(idx === this.selectedIndex ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(idx === this.selectedIndex ? this.textColor : this.mutedColor)
            .backgroundColor(idx === this.selectedIndex ? this.selectedColor : Color.Transparent)
            .borderRadius(999)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 8, right: 8 })
            .onClick((): void => {
              this.selectSegment(idx);
            })
        }, (label: string, idx: number): string => `${idx}:${label}`)
      }
      .width('100%')
      .height('100%')
      .padding(3)
      .borderRadius(999)
      .backgroundColor(this.trackColor)
    }
  }
}

@Component
struct OriginalKeyboardCommandsView {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private enabledCommands: Set<string> = new Set();
  private unsub?: () => void;
  private jumpModifierReported: boolean = false;
  private shouldDefaultFocus: boolean = false;

  aboutToAppear(): void {
    this.syncFromDescriptor();
    // Only the root workspace wrapper (which always enables newTask) takes initial focus so
    // shortcuts work without a focused input. The command palette wrapper must not steal focus
    // from its auto-focused search field.
    this.shouldDefaultFocus = this.enabledCommands.has('newTask');
    this.unsub = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (): void => {
      this.syncFromDescriptor();
    });
  }

  aboutToDisappear(): void {
    if (this.unsub) {
      this.unsub();
      this.unsub = undefined;
    }
    this.resetKeyState();
  }

  private syncFromDescriptor(): void {
    const desc = this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag);
    const raw: Record<string, Object> = (desc?.rawProps ?? {}) as Record<string, Object>;
    const next: Set<string> = new Set();
    const listRaw = raw['enabledCommands'];
    if (Array.isArray(listRaw)) {
      for (let i = 0; i < listRaw.length; i++) {
        if (typeof listRaw[i] === 'string') {
          next.add(String(listRaw[i]));
        }
      }
    }
    this.enabledCommands = next;
    if (!this.enabledCommands.has('thread.jump.1')) {
      this.releaseJumpModifier();
    }
  }

  private modifierPressed(event: KeyEvent, name: string): boolean {
    try {
      return event.getModifierKeyState?.([name]) === true;
    } catch (_e) {
      return false;
    }
  }

  private isPadDevice(): boolean {
    try {
      const deviceType: string = deviceInfo.deviceType;
      if (deviceType === 'tablet' || deviceType === '2in1') {
        return true;
      }
      if (display.isFoldable()) {
        return display.getFoldStatus() === display.FoldStatus.FOLD_STATUS_EXPANDED;
      }
    } catch (_e) {
    }
    return false;
  }

  private isPrimaryModifierKeyCode(keyCode: number): boolean {
    return keyCode === KeyCode.KEYCODE_META_LEFT || keyCode === KeyCode.KEYCODE_META_RIGHT ||
      keyCode === KeyCode.KEYCODE_CTRL_LEFT || keyCode === KeyCode.KEYCODE_CTRL_RIGHT;
  }

  private isModifierKeyCode(keyCode: number): boolean {
    return this.isPrimaryModifierKeyCode(keyCode) ||
      keyCode === KeyCode.KEYCODE_SHIFT_LEFT || keyCode === KeyCode.KEYCODE_SHIFT_RIGHT ||
      keyCode === KeyCode.KEYCODE_ALT_LEFT || keyCode === KeyCode.KEYCODE_ALT_RIGHT;
  }

  private digitFromKeyCode(keyCode: number): number {
    switch (keyCode) {
      case KeyCode.KEYCODE_1:
      case KeyCode.KEYCODE_NUMPAD_1:
        return 1;
      case KeyCode.KEYCODE_2:
      case KeyCode.KEYCODE_NUMPAD_2:
        return 2;
      case KeyCode.KEYCODE_3:
      case KeyCode.KEYCODE_NUMPAD_3:
        return 3;
      case KeyCode.KEYCODE_4:
      case KeyCode.KEYCODE_NUMPAD_4:
        return 4;
      case KeyCode.KEYCODE_5:
      case KeyCode.KEYCODE_NUMPAD_5:
        return 5;
      case KeyCode.KEYCODE_6:
      case KeyCode.KEYCODE_NUMPAD_6:
        return 6;
      case KeyCode.KEYCODE_7:
      case KeyCode.KEYCODE_NUMPAD_7:
        return 7;
      case KeyCode.KEYCODE_8:
      case KeyCode.KEYCODE_NUMPAD_8:
        return 8;
      case KeyCode.KEYCODE_9:
      case KeyCode.KEYCODE_NUMPAD_9:
        return 9;
      default:
        return 0;
    }
  }

  private commandForKey(keyCode: number, primary: boolean, shift: boolean, alt: boolean): string {
    if (alt) {
      return '';
    }
    if (primary) {
      if (shift) {
        switch (keyCode) {
          case KeyCode.KEYCODE_F:
            return 'files';
          case KeyCode.KEYCODE_T:
            return 'terminal';
          case KeyCode.KEYCODE_R:
            return 'review';
          case KeyCode.KEYCODE_C:
            return 'copyThreadReference';
          case KeyCode.KEYCODE_H:
            return 'cycleHost';
          default:
            return '';
        }
      }
      switch (keyCode) {
        case KeyCode.KEYCODE_N:
          return 'newTask';
        case KeyCode.KEYCODE_F:
          return 'focusSearch';
        case KeyCode.KEYCODE_K:
          return this.isPadDevice() ? 'commandPalette' : 'focusSearch';
        case KeyCode.KEYCODE_LEFT_BRACKET:
          return 'back';
        case KeyCode.KEYCODE_BACKSLASH:
          return 'toggleSidebar';
        default:
          break;
      }
      const digit: number = this.digitFromKeyCode(keyCode);
      if (digit > 0) {
        return `thread.jump.${digit}`;
      }
      return '';
    }
    if (shift) {
      return '';
    }
    switch (keyCode) {
      case KeyCode.KEYCODE_ESCAPE:
        return 'paletteDismiss';
      case KeyCode.KEYCODE_DPAD_UP:
        return 'palettePrevious';
      case KeyCode.KEYCODE_DPAD_DOWN:
        return 'paletteNext';
      default:
        return '';
    }
  }

  private emitCommand(command: string): void {
    const payload: KeyboardCommandPayload = { command: command };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'command', payload);
  }

  private reportJumpModifier(held: boolean): void {
    if (held && !this.enabledCommands.has('thread.jump.1')) {
      return;
    }
    if (held === this.jumpModifierReported) {
      return;
    }
    this.jumpModifierReported = held;
    this.emitCommand(held ? 'threadJumpHold' : 'threadJumpRelease');
  }

  private releaseJumpModifier(): void {
    if (!this.jumpModifierReported) {
      return;
    }
    this.jumpModifierReported = false;
    this.emitCommand('threadJumpRelease');
  }

  private resetKeyState(): void {
    this.releaseJumpModifier();
  }

  private handleKeyDown(event: KeyEvent): boolean {
    const keyCode: number = event.keyCode;
    const primary: boolean = event.metaKey !== 0 || this.modifierPressed(event, 'Ctrl');
    const shift: boolean = this.modifierPressed(event, 'Shift');
    const alt: boolean = this.modifierPressed(event, 'Alt');
    if (this.isModifierKeyCode(keyCode)) {
      if (this.isPrimaryModifierKeyCode(keyCode)) {
        if (!shift && !alt) {
          this.reportJumpModifier(true);
        }
      } else {
        this.releaseJumpModifier();
      }
      return false;
    }
    if (this.digitFromKeyCode(keyCode) === 0) {
      this.releaseJumpModifier();
    }

    const command: string = this.commandForKey(keyCode, primary, shift, alt);
    if (command.length === 0 || !this.enabledCommands.has(command)) {
      return false;
    }
    this.emitCommand(command);
    return true;
  }

  private handleKeyUp(event: KeyEvent): void {
    if (this.isPrimaryModifierKeyCode(event.keyCode)) {
      this.releaseJumpModifier();
    }
  }

  private handleKeyEvent(event: KeyEvent): void {
    if (event.type === KeyType.Down) {
      if (this.handleKeyDown(event)) {
        event.stopPropagation();
      }
      return;
    }
    this.handleKeyUp(event);
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack({ alignContent: Alignment.TopStart }) {
        ContentSlot(this.ctx.getContentForTag(this.tag))
      }
      .id(`t3-keyboard-commands-${this.tag}`)
      .width('100%')
      .height('100%')
      .focusable(true)
      .focusOnTouch(true)
      .defaultFocus(this.shouldDefaultFocus)
      .onKeyEvent((event: KeyEvent): void => {
        this.handleKeyEvent(event);
      })
      .onBlur((): void => {
        this.resetKeyState();
      })
    }
  }
}

@Component
struct OriginalSearchBarPlaceholderView {
  public ctx!: RNComponentContext;
  public tag: number = 0;

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack().width(0).height(0).hitTestBehavior(HitTestMode.None)
    }
  }
}

@Builder
function buildOriginalPassthroughView(ctx: ComponentBuilderContext): void {
  if (ctx.componentName === RNS_SCREEN_CONTENT_WRAPPER_NAME || ctx.componentName === RNS_SCROLL_VIEW_MARKER_NAME) {
    OriginalPassthroughView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_COMPOSER_EDITOR_NAME) {
    OriginalComposerEditorView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === SYMBOL_MODULE_NAME) {
    OriginalSymbolView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === EXPO_BLUR_VIEW_NAME) {
    OriginalBlurGlassView({ ctx: ctx.rnComponentContext, tag: ctx.tag, isGlass: false })
  } else if (ctx.componentName === EXPO_GLASS_VIEW_NAME) {
    OriginalBlurGlassView({ ctx: ctx.rnComponentContext, tag: ctx.tag, isGlass: true })
  } else if (ctx.componentName === EXPO_GLASS_CONTAINER_NAME) {
    OriginalPassthroughView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === MENU_VIEW_NAME) {
    OriginalMenuView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_TERMINAL_SURFACE_NAME) {
    OriginalTerminalSurfaceView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_REVIEW_DIFF_SURFACE_NAME) {
    OriginalReviewDiffView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === EXPO_CAMERA_VIEW_NAME) {
    OriginalExpoCameraView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === RNSVG_SVG_VIEW_NAME || ctx.componentName === RNSVG_SVG_VIEW_ANDROID_NAME) {
    OriginalSvgView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_LAYOUT_METRICS_NAME) {
    OriginalLayoutMetricsView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === RNS_SEARCH_BAR_NAME) {
    OriginalSearchBarPlaceholderView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_SEGMENTED_CONTROL_NAME) {
    OriginalSegmentedControlView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_PRESENTATION_SOURCE_NAME) {
    OriginalPassthroughView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === HARMONY_WEB_VIEW_NAME) {
    OriginalWebView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_PREVIEW_TUNNEL_NAME) {
    OriginalTunnelWebView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === FROSTED_CUTOUT_NAME) {
    OriginalFrostedCutoutView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  } else if (ctx.componentName === T3_KEYBOARD_COMMANDS_NAME) {
    OriginalKeyboardCommandsView({ ctx: ctx.rnComponentContext, tag: ctx.tag })
  }
}

@Builder
function buildOriginalSvgChildNoop(_ctx: ComponentBuilderContext) {
  OriginalSvgChildNoop()
}

export class OriginalPassthroughViewsPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const map: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    map.set(RNS_SCREEN_CONTENT_WRAPPER_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(RNS_SCROLL_VIEW_MARKER_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_COMPOSER_EDITOR_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(SYMBOL_MODULE_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(ENRICHED_MARKDOWN_NAME, wrapBuilder(buildOriginalEnrichedMarkdownView));
    map.set(ENRICHED_MARKDOWN_TEXT_NAME, wrapBuilder(buildOriginalEnrichedMarkdownView));
    map.set(EXPO_BLUR_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(EXPO_GLASS_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(EXPO_GLASS_CONTAINER_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(MENU_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_TERMINAL_SURFACE_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_REVIEW_DIFF_SURFACE_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(EXPO_CAMERA_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(RNSVG_SVG_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(RNSVG_SVG_VIEW_ANDROID_NAME, wrapBuilder(buildOriginalPassthroughView));
    for (let i = 0; i < RNSVG_CHILD_VIEW_NAMES.length; i++) {
      map.set(RNSVG_CHILD_VIEW_NAMES[i], wrapBuilder(buildOriginalSvgChildNoop));
    }
    map.set(T3_LAYOUT_METRICS_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(RNS_SEARCH_BAR_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_SEGMENTED_CONTROL_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_PRESENTATION_SOURCE_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(HARMONY_WEB_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_PREVIEW_TUNNEL_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(FROSTED_CUTOUT_NAME, wrapBuilder(buildOriginalPassthroughView));
    return map;
  }
}

@Component
struct OriginalFrostedCutoutView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;

  @State private cutoutTop: number = 0;
  @State private cutoutWidth: number = 0;
  @State private cutoutHeight: number = 0;
  @State private cutoutRadius: number = 0;
  @State private appearance: string = "dark";
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private canvasReady: boolean = false;
  private unregister?: () => void;

  aboutToAppear(): void {
    this.sync();
    this.unregister = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, () => {
      this.sync();
      this.drawCutout();
    });
  }

  aboutToDisappear(): void {
    this.unregister?.();
  }

  private sync(): void {
    const desc = this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag);
    const raw = (desc?.rawProps ?? {}) as Record<string, Object>;
    this.cutoutTop = typeof raw["cutoutTop"] === "number" ? (raw["cutoutTop"] as number) : 0;
    this.cutoutWidth = typeof raw["cutoutWidth"] === "number" ? (raw["cutoutWidth"] as number) : 0;
    this.cutoutHeight = typeof raw["cutoutHeight"] === "number" ? (raw["cutoutHeight"] as number) : 0;
    this.cutoutRadius = typeof raw["cutoutRadius"] === "number" ? (raw["cutoutRadius"] as number) : 0;
    this.appearance = typeof raw["appearance"] === "string" ? (raw["appearance"] as string) : "dark";
  }

  private drawCutout(): void {
    if (!this.canvasReady) return;
    const w = this.canvasCtx.width;
    const h = this.canvasCtx.height;
    if (w <= 0 || h <= 0) return;
    this.canvasCtx.clearRect(0, 0, w, h);
    this.canvasCtx.save();
    this.canvasCtx.fillStyle = this.appearance === "light" ? "rgba(248,250,252,0.82)" : "rgba(11,13,16,0.78)";
    this.canvasCtx.beginPath();
    this.canvasCtx.rect(0, 0, w, h);
    if (this.cutoutWidth > 0 && this.cutoutHeight > 0) {
      const cx = Math.max(0, (w - this.cutoutWidth) / 2);
      const cy = Math.max(0, this.cutoutTop);
      const cw = Math.min(w, this.cutoutWidth);
      const ch = Math.min(h, this.cutoutHeight);
      const r = Math.min(this.cutoutRadius, cw / 2, ch / 2);
      this.canvasCtx.moveTo(cx + r, cy);
      this.canvasCtx.lineTo(cx + cw - r, cy);
      this.canvasCtx.arcTo(cx + cw, cy, cx + cw, cy + r, r);
      this.canvasCtx.lineTo(cx + cw, cy + ch - r);
      this.canvasCtx.arcTo(cx + cw, cy + ch, cx + cw - r, cy + ch, r);
      this.canvasCtx.lineTo(cx + r, cy + ch);
      this.canvasCtx.arcTo(cx, cy + ch, cx, cy + ch - r, r);
      this.canvasCtx.lineTo(cx, cy + r);
      this.canvasCtx.arcTo(cx, cy, cx + r, cy, r);
      this.canvasCtx.closePath();
    }
    this.canvasCtx.fill("evenodd");
    this.canvasCtx.restore();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Canvas(this.canvasCtx)
        .width("100%")
        .height("100%")
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.canvasReady = true;
          this.drawCutout();
        })
    }
  }
}
