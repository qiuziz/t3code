import { ENRICHED_MARKDOWN_NAME, ENRICHED_MARKDOWN_TEXT_NAME, buildOriginalEnrichedMarkdownView } from './OriginalEnrichedMarkdown';
import {
  ComponentBuilderContext,
  Descriptor,
  RNComponentContext,
  RNOHPackage,
  RNViewBase,
} from '@rnoh/react-native-openharmony';
import { resolveSfSymbolResource } from './OriginalSymbolMap';

const RNS_SCREEN_CONTENT_WRAPPER_NAME: string = 'RNSScreenContentWrapper';
const T3_COMPOSER_EDITOR_NAME: string = 'ViewManagerAdapter_T3ComposerEditor';
const SYMBOL_MODULE_NAME: string = 'ViewManagerAdapter_SymbolModule';
const EXPO_BLUR_VIEW_NAME: string = 'ViewManagerAdapter_ExpoBlur_ExpoBlurView';
const EXPO_GLASS_VIEW_NAME: string = 'ViewManagerAdapter_ExpoGlassEffect_GlassView';
const EXPO_GLASS_CONTAINER_NAME: string = 'ViewManagerAdapter_ExpoGlassEffect_GlassContainer';
const MENU_VIEW_NAME: string = 'MenuView';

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
  private eventCount: number = 0;
  private syncingFromProps: boolean = false;
  private controller: TextAreaController = new TextAreaController();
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
        const incomingCount: number = typeof doc.eventCount === 'number' ? doc.eventCount : 0;
        if (typeof doc.value === 'string' && incomingCount >= this.eventCount && doc.value !== this.textValue) {
          this.syncingFromProps = true;
          this.textValue = doc.value;
          this.syncingFromProps = false;
        }
      } catch (_e) {
      }
    }
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor(this.tag));
    this.unregisterDescriptor = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (newDescriptor: Descriptor) => {
        this.applyDescriptor(newDescriptor);
      }
    );
    this.unregisterCommand = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (commandName: string, args: Object[]) => {
        if (commandName === 'blur') {
          this.controller.stopEditing();
        } else if (commandName === 'setSelection' && args.length >= 2) {
          const start: number = Number(args[0]) || 0;
          const end: number = Number(args[1]) || start;
          try {
            this.controller.setTextSelection(start, end);
          } catch (_e) {
          }
        }
      }
    );
  }

  aboutToDisappear(): void {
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
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Transparent)
        .fontColor(this.textColor)
        .placeholderColor(this.placeholderColor)
        .caretColor(this.caretColor)
        .fontSize(this.fontSizeVp)
        .maxLength(this.maxChars)
        .enabled(this.isEditable)
        .padding({ left: 0, right: 0, top: 2, bottom: 2 })
        .onChange((value: string) => {
          if (this.syncingFromProps || value === this.textValue) {
            return;
          }
          this.textValue = value;
          this.eventCount += 1;
          const payload: ComposerChangePayload = {
            eventCount: this.eventCount,
            value: value,
            selection: { start: value.length, end: value.length },
          };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerChange', payload);
        })
        .onFocus(() => {
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerFocus', new Object());
        })
        .onBlur(() => {
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerBlur', new Object());
        })
        .onSubmit((_enterKey: EnterKeyType) => {
          const payload: ComposerSubmitPayload = { alternate: false };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'composerSubmit', payload);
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
      if (this.symbolName.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph(resolveSfSymbolResource(this.symbolName))
            .fontSize(this.symbolSize)
            .fontWeight(this.symbolWeight)
            .renderingStrategy(this.renderingStrategy)
            .fontColor(this.symbolColors.length > 0 ? this.symbolColors : [Color.White])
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
        this.ctx.wrappedRNChildrenBuilder.builder(this.ctx, this.tag)
      }
      .width('100%')
      .height('100%')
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
  private buildNativeMenu() {
    Menu() {
      if (this.menuTitle.length > 0) {
        MenuItem({ content: this.menuTitle })
          .enabled(false)
      }
      ForEach(this.entries, (entry: FlattenedMenuEntry, index: number) => {
        MenuItem({
          content: entry.title,
          labelInfo: entry.subtitle.length > 0 ? entry.subtitle : undefined,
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
      }, (entry: FlattenedMenuEntry, index: number) => String(index) + ':' + entry.id + ':' + entry.title + ':' + String(entry.selected))
    }
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      if (this.openOnLongPress) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.ctx.wrappedRNChildrenBuilder.builder(this.ctx, this.tag)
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
          this.ctx.wrappedRNChildrenBuilder.builder(this.ctx, this.tag)
        }
        .width('100%')
        .height('100%')
        .bindMenu(this.buildNativeMenu(), {
          onAppear: () => {
            this.emitMenuEvent('openMenu', '');
          },
          onDisappear: () => {
            this.emitMenuEvent('closeMenu', '');
          },
        })
      }
    }
  }
}

@Builder
function buildOriginalPassthroughView(ctx: ComponentBuilderContext): void {
  if (ctx.componentName === RNS_SCREEN_CONTENT_WRAPPER_NAME) {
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
  }
}

export class OriginalPassthroughViewsPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const map: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    map.set(RNS_SCREEN_CONTENT_WRAPPER_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(T3_COMPOSER_EDITOR_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(SYMBOL_MODULE_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(ENRICHED_MARKDOWN_NAME, wrapBuilder(buildOriginalEnrichedMarkdownView));
    map.set(ENRICHED_MARKDOWN_TEXT_NAME, wrapBuilder(buildOriginalEnrichedMarkdownView));
    map.set(EXPO_BLUR_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(EXPO_GLASS_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(EXPO_GLASS_CONTAINER_NAME, wrapBuilder(buildOriginalPassthroughView));
    map.set(MENU_VIEW_NAME, wrapBuilder(buildOriginalPassthroughView));
    return map;
  }
}
