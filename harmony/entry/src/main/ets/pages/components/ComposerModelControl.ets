import { IosTheme } from './IosTheme';
import { ProviderIcon } from './ProviderIcon';

/**
 * Model option & selection contracts aligned with packages/contracts/src/modelSelection.ts,
 * packages/contracts/src/model.ts, and apps/mobile/src/lib/modelOptions.ts.
 * Catalog comes from ThreadStore.modelOptions(); selection writes via thread.model-selection.set.
 * Favorites write via server.updateSettings setModelFavorites (R27).
 */
export interface ProviderOptionSelection {
  id: string;
  value: string | boolean;
}

export interface ModelSelectionPayload {
  instanceId: string;
  model: string;
  options?: ProviderOptionSelection[];
}

export interface ProviderOptionChoice {
  id: string;
  label: string;
  description?: string;
  isDefault?: boolean;
}

export interface ProviderOptionDescriptor {
  id: string;
  label: string;
  description?: string;
  type: 'select' | 'boolean';
  options?: ProviderOptionChoice[];
  currentValue?: string | boolean;
  role?: string;
  promptInjectedValues?: string[];
}

export interface ModelOptionItem {
  key: string;
  label: string;
  shortName?: string;
  subtitle: string;
  providerKey: string;
  providerLabel: string;
  providerDriver: string;
  providerIconUrl?: string;
  isDefault: boolean;
  isLegacy: boolean;
  isUnavailable?: boolean;
  isHidden?: boolean;
  canHide?: boolean;
  isFavorite?: boolean;
  supportedRuntimeModes?: string[];
  optionDescriptors?: ProviderOptionDescriptor[];
  selection: ModelSelectionPayload;
}

/** Per-model remembered option selections (aligned with iOS thread settings option memory). */
export class ModelOptionMemoryStore {
  private readonly entries: Map<string, ProviderOptionSelection[]> =
    new Map<string, ProviderOptionSelection[]>();

  private keyFor(instanceId: string, model: string): string {
    return `${instanceId}:${model}`;
  }

  save(instanceId: string, model: string, options: ProviderOptionSelection[] | undefined): void {
    const k: string = this.keyFor(instanceId, model);
    if (options === undefined || options.length === 0) {
      this.entries.delete(k);
      return;
    }
    const copy: ProviderOptionSelection[] = [];
    for (let i: number = 0; i < options.length; i++) {
      copy.push({ id: options[i].id, value: options[i].value });
    }
    this.entries.set(k, copy);
  }

  read(instanceId: string, model: string): ProviderOptionSelection[] | undefined {
    const found: ProviderOptionSelection[] | undefined = this.entries.get(this.keyFor(instanceId, model));
    if (found === undefined || found.length === 0) {
      return undefined;
    }
    const copy: ProviderOptionSelection[] = [];
    for (let i: number = 0; i < found.length; i++) {
      copy.push({ id: found[i].id, value: found[i].value });
    }
    return copy;
  }
}

export const modelOptionMemory: ModelOptionMemoryStore = new ModelOptionMemoryStore();

export function isUltrathinkPrompt(text: string): boolean {
  return /\bultrathink\b/i.test(text);
}

export function descriptorSupportsPromptValue(
  desc: ProviderOptionDescriptor,
  valueId: string,
): boolean {
  if (desc.promptInjectedValues !== undefined && desc.promptInjectedValues.indexOf(valueId) >= 0) {
    return true;
  }
  if (desc.options !== undefined) {
    for (let i: number = 0; i < desc.options.length; i++) {
      if (desc.options[i].id === valueId) {
        return true;
      }
    }
  }
  return false;
}

/** Cursor ACP can default Fast to true; T3 requires explicit fastMode: false when omitted. */
export function withImplicitFastModeDefault(
  option: ModelOptionItem | null,
  selections: ProviderOptionSelection[] | undefined,
): ProviderOptionSelection[] | undefined {
  if (option === null || option.optionDescriptors === undefined) {
    return selections;
  }
  let hasFastModeDesc: boolean = false;
  for (let i: number = 0; i < option.optionDescriptors.length; i++) {
    const d: ProviderOptionDescriptor = option.optionDescriptors[i];
    if (d.type === 'boolean' && d.id === 'fastMode') {
      hasFastModeDesc = true;
      break;
    }
  }
  if (!hasFastModeDesc) {
    return selections;
  }
  const base: ProviderOptionSelection[] = selections !== undefined ? selections.slice() : [];
  for (let i: number = 0; i < base.length; i++) {
    if (base[i].id === 'fastMode') {
      return base;
    }
  }
  base.push({ id: 'fastMode', value: false });
  return base;
}

export function resolveCurrentModelOption(
  options: ModelOptionItem[],
  selection: ModelSelectionPayload | null,
): ModelOptionItem | null {
  if (selection === null) {
    return null;
  }
  for (let i: number = 0; i < options.length; i++) {
    const candidate: ModelOptionItem = options[i];
    if (
      candidate.selection.instanceId === selection.instanceId &&
      candidate.selection.model === selection.model
    ) {
      return candidate;
    }
  }
  return null;
}

export function resolveDescriptorChoiceLabel(
  descriptor: ProviderOptionDescriptor,
  selection: ModelSelectionPayload | null,
  reportedSelection: ModelSelectionPayload | null,
): string {
  const selections: ProviderOptionSelection[] =
    selection !== null && selection.options !== undefined ? selection.options : [];
  let selectedValue: string | boolean | undefined = descriptor.currentValue;
  let foundExplicit: boolean = false;
  for (let i: number = 0; i < selections.length; i++) {
    if (selections[i].id === descriptor.id) {
      selectedValue = selections[i].value;
      foundExplicit = true;
      break;
    }
  }
  // iOS getReportedOptionValue: only when local selection omitted this id.
  if (!foundExplicit && reportedSelection !== null && reportedSelection.options !== undefined) {
    if (selection === null ||
      (selection.instanceId === reportedSelection.instanceId &&
        selection.model === reportedSelection.model)) {
      for (let i: number = 0; i < reportedSelection.options.length; i++) {
        if (reportedSelection.options[i].id === descriptor.id) {
          selectedValue = reportedSelection.options[i].value;
          break;
        }
      }
    }
  }

  if (descriptor.type === 'boolean') {
    return selectedValue === true ? descriptor.label : '';
  }

  const choices: ProviderOptionChoice[] = descriptor.options !== undefined ? descriptor.options : [];
  if (typeof selectedValue === 'string') {
    for (let i: number = 0; i < choices.length; i++) {
      if (choices[i].id === selectedValue) {
        return choices[i].label;
      }
    }
    if (selectedValue === 'default') {
      return 'Default';
    }
    return selectedValue;
  }

  for (let i: number = 0; i < choices.length; i++) {
    if (choices[i].isDefault === true) {
      return choices[i].label;
    }
  }
  return choices.length > 0 ? choices[0].label : '';
}

function isReasoningDescriptor(desc: ProviderOptionDescriptor): boolean {
  if (desc.role === 'reasoning') {
    return true;
  }
  const id: string = desc.id;
  return id === 'reasoningEffort' || id === 'effort' || id === 'reasoning' ||
    id === 'variant' || id === 'reasoning_effort' || id === 'thinking_level' ||
    id === 'thought_level' || id === 'thinking';
}

/**
 * Aligns with packages/client-runtime buildTraitsTriggerDisplay:
 * skip Off booleans, fold Fast/Ultrafast into the reasoning label, prefer reported
 * selection values when the local selection omitted that option id.
 */
export function buildTraitSummary(
  option: ModelOptionItem | null,
  selection: ModelSelectionPayload | null,
  reportedSelection: ModelSelectionPayload | null,
  prompt: string = '',
): string {
  if (option === null || option.optionDescriptors === undefined) {
    return '';
  }
  const promptHasUltrathink: boolean = prompt.length > 0 && isUltrathinkPrompt(prompt);
  const parts: string[] = [];
  let reasoningIndex: number = -1;
  let speedLabel: string = '';
  for (let i: number = 0; i < option.optionDescriptors.length; i++) {
    const desc: ProviderOptionDescriptor = option.optionDescriptors[i];
    if (desc.id === 'fastMode' && desc.type === 'boolean') {
      const on: boolean = resolveDescriptorBoolean(desc, selection, reportedSelection);
      if (on) {
        speedLabel = 'Fast';
      }
      continue;
    }
    if (desc.id === 'ultracode' && desc.type === 'boolean') {
      const on: boolean = resolveDescriptorBoolean(desc, selection, reportedSelection);
      if (on) {
        parts.push(desc.label);
      }
      continue;
    }
    if (desc.id === 'serviceTier' && desc.type === 'select') {
      const value: string = resolveDescriptorChoiceId(desc, selection, reportedSelection);
      const label: string = resolveDescriptorChoiceLabel(desc, selection, reportedSelection);
      if (value === 'default' || label === 'Fast' || label === 'Ultrafast') {
        if (label === 'Fast' || label === 'Ultrafast') {
          speedLabel = label;
        }
        continue;
      }
    }
    if (desc.type === 'boolean') {
      const on: boolean = resolveDescriptorBoolean(desc, selection, reportedSelection);
      if (on) {
        parts.push(`${desc.label} On`);
      }
      continue;
    }
    let label: string = resolveDescriptorChoiceLabel(desc, selection, reportedSelection);
    if (promptHasUltrathink && isReasoningDescriptor(desc) && descriptorSupportsPromptValue(desc, 'ultrathink')) {
      label = 'Ultrathink';
    }
    if (label.length === 0) {
      continue;
    }
    if (reasoningIndex < 0 && isReasoningDescriptor(desc)) {
      reasoningIndex = parts.length;
    }
    parts.push(label);
  }
  if (parts.length === 0 && speedLabel.length > 0) {
    return speedLabel;
  }
  if (speedLabel.length > 0) {
    if (reasoningIndex >= 0) {
      parts[reasoningIndex] = `${parts[reasoningIndex]} ${speedLabel}`;
    } else {
      parts.push(speedLabel);
    }
  }
  return parts.join(' · ');
}

function resolveDescriptorBoolean(
  descriptor: ProviderOptionDescriptor,
  selection: ModelSelectionPayload | null,
  reportedSelection: ModelSelectionPayload | null,
): boolean {
  const selections: ProviderOptionSelection[] =
    selection !== null && selection.options !== undefined ? selection.options : [];
  for (let i: number = 0; i < selections.length; i++) {
    if (selections[i].id === descriptor.id) {
      return selections[i].value === true;
    }
  }
  if (reportedSelection !== null && reportedSelection.options !== undefined) {
    for (let i: number = 0; i < reportedSelection.options.length; i++) {
      if (reportedSelection.options[i].id === descriptor.id) {
        return reportedSelection.options[i].value === true;
      }
    }
  }
  return descriptor.currentValue === true;
}

function resolveDescriptorChoiceId(
  descriptor: ProviderOptionDescriptor,
  selection: ModelSelectionPayload | null,
  reportedSelection: ModelSelectionPayload | null,
): string {
  const selections: ProviderOptionSelection[] =
    selection !== null && selection.options !== undefined ? selection.options : [];
  for (let i: number = 0; i < selections.length; i++) {
    if (selections[i].id === descriptor.id) {
      const raw: string | boolean = selections[i].value;
      if (typeof raw === 'string') {
        return raw;
      }
    }
  }
  if (reportedSelection !== null && reportedSelection.options !== undefined) {
    for (let i: number = 0; i < reportedSelection.options.length; i++) {
      const opt: ProviderOptionSelection = reportedSelection.options[i];
      if (opt.id === descriptor.id) {
        const raw: string | boolean = opt.value;
        if (typeof raw === 'string') {
          return raw;
        }
      }
    }
  }
  if (typeof descriptor.currentValue === 'string') {
    return descriptor.currentValue;
  }
  return '';
}

export function resolveProviderAccentColor(driver: string): string {
  if (driver === 'claudeAgent') {
    return '#D97757';
  }
  if (driver === 'codex') {
    return '#18181B';
  }
  if (driver === 'antigravity') {
    return '#4F46E5';
  }
  if (driver === 'pi') {
    return '#047857';
  }
  if (driver === 'cursor') {
    return '#0284C7';
  }
  return IosTheme.FOREGROUND_MUTED;
}

export function resolveProviderBadgeText(driver: string, providerLabel: string): string {
  if (driver === 'claudeAgent') {
    return 'C';
  }
  if (driver === 'codex') {
    return 'X';
  }
  if (driver === 'antigravity') {
    return 'A';
  }
  if (driver === 'pi') {
    return 'π';
  }
  const trimmed: string = providerLabel.trim();
  if (trimmed.length > 0) {
    return trimmed.slice(0, 1).toUpperCase();
  }
  return 'M';
}

/**
 * Up to two initials for the provider chip. Punctuation and camel-case humps
 * split words, so "Codex (hub)" reads CH and "ClaudeProx" reads CP.
 */
export function formatProviderInitials(label: string): string {
  const trimmed: string = label.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const words: string[] = [];
  let current: string = '';
  for (let i: number = 0; i < trimmed.length; i++) {
    const code: number = trimmed.charCodeAt(i);
    const isUpper: boolean = code >= 0x41 && code <= 0x5a;
    const prevIsLower: boolean =
      i > 0 && trimmed.charCodeAt(i - 1) >= 0x61 && trimmed.charCodeAt(i - 1) <= 0x7a;
    if (isUpper && prevIsLower && current.length > 0) {
      words.push(current);
      current = '';
    }
    const isWordChar: boolean =
      (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x5a) ||
      (code >= 0x61 && code <= 0x7a) ||
      (code >= 0x2e80 && code <= 0x9fff);
    if (isWordChar) {
      current += trimmed.charAt(i);
    } else if (current.length > 0) {
      words.push(current);
      current = '';
    }
  }
  if (current.length > 0) {
    words.push(current);
  }
  if (words.length === 0) {
    return '';
  }
  if (words.length === 1) {
    return words[0].substring(0, 2).toUpperCase();
  }
  return (words[0].substring(0, 1) + words[1].substring(0, 1)).toUpperCase();
}

export function formatCompactTokenCount(tokens: number): string {
  if (tokens >= 1000000) {
    const m: number = Math.round(tokens / 100000) / 10;
    return `${m}M`;
  }
  if (tokens >= 1000) {
    const k: number = Math.round(tokens / 1000);
    return `${k}k`;
  }
  return `${tokens}`;
}

@Component
export struct ComposerModelControl {
  @Prop modelOption: ModelOptionItem | null = null;
  @Prop selection: ModelSelectionPayload | null = null;
  /** iOS reportedSelection — session-reported options fill gaps the picker left unset. */
  @Prop reportedSelection: ModelSelectionPayload | null = null;
  /** Draft prompt text used to detect prompt-injected options like ultrathink. */
  @Prop prompt: string = '';
  @Prop disabled: boolean = false;
  @Prop usesLargeControls: boolean = false;
  @Prop compactMode: boolean = false;

  onPress: () => void = (): void => {};

  private displayModelName(): string {
    if (this.modelOption !== null) {
      if (this.modelOption.shortName !== undefined && this.modelOption.shortName.length > 0) {
        return this.modelOption.shortName;
      }
      if (this.modelOption.label.length > 0) {
        return this.modelOption.label;
      }
    }
    if (this.selection !== null && this.selection.model.length > 0) {
      return this.selection.model;
    }
    return 'Choose model';
  }

  private driverName(): string {
    if (this.modelOption !== null && this.modelOption.providerDriver.length > 0) {
      return this.modelOption.providerDriver;
    }
    return '';
  }

  private providerIconUrl(): string {
    if (this.modelOption !== null && this.modelOption.providerIconUrl !== undefined) {
      return this.modelOption.providerIconUrl;
    }
    return '';
  }

  private providerLabel(): string {
    if (this.modelOption !== null && this.modelOption.providerLabel.length > 0) {
      return this.modelOption.providerLabel;
    }
    if (this.selection !== null && this.selection.instanceId.length > 0) {
      return this.selection.instanceId;
    }
    return '';
  }

  private summaryText(): string {
    return buildTraitSummary(this.modelOption, this.selection, this.reportedSelection, this.prompt);
  }

  private iconSize(): number {
    if (this.compactMode) {
      return 20;
    }
    return this.usesLargeControls ? 20 : 16;
  }

  /**
   * Accent chip: prefer the driver mark (C/X/…) or a single provider letter.
   * Never lead with two-letter initials like "RD" — iOS shows an icon + name/model.
   */
  private badgeText(): string {
    const driver: string = this.driverName();
    if (driver.length > 0) {
      const mark: string = resolveProviderBadgeText(driver, this.providerLabel());
      if (mark.length > 0 && mark !== 'M') {
        return mark.substring(0, 1);
      }
    }
    const initials: string = formatProviderInitials(this.providerLabel());
    if (initials.length > 0) {
      return initials.substring(0, 1);
    }
    return resolveProviderBadgeText(driver, this.providerLabel());
  }

  /** Primary label: provider display name when known, else the model short name. */
  private primaryLabel(): string {
    const provider: string = this.providerLabel().trim();
    if (provider.length > 0) {
      return provider;
    }
    return this.displayModelName();
  }

  /** Suffix: model · effort when provider is the primary label; else effort only. */
  private suffixLabel(): string {
    const summary: string = this.summaryText();
    const provider: string = this.providerLabel().trim();
    if (provider.length > 0) {
      const model: string = this.displayModelName();
      if (model.length > 0 && summary.length > 0) {
        return `${model} · ${summary}`;
      }
      return model.length > 0 ? model : summary;
    }
    return summary;
  }

  build() {
    Row({ space: 6 }) {
      // iOS ComposerModelControl uses ProviderIcon (PNG/SVG), not a letter-in-circle badge.
      ProviderIcon({ driver: this.driverName(), fallbackHint: this.providerLabel(), iconUrl: this.providerIconUrl(), iconSize: this.iconSize() })

      // Expanded: provider name + model/traits (QA: never initials-only).
      // Compact (same row as Ask anything): iOS iconOnly — provider icon + chevron only, so
      // the "Ask anything" placeholder stays on one line.
      if (!this.compactMode) {
        Text(this.primaryLabel())
          .fontSize(this.usesLargeControls ? 15 : 14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 110 });

        if (this.suffixLabel().length > 0) {
          Text(this.suffixLabel())
            .fontSize(this.usesLargeControls ? 13 : 12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 140 });
        }
      }

      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(this.usesLargeControls ? 12 : 10)
        .fontColor([IosTheme.FOREGROUND_MUTED])
        .opacity(0.7);
    }
    .height(44)
    .padding({ left: 8, right: 8 })
    .borderRadius(12)
    .alignItems(VerticalAlign.Center)
    .enabled(!this.disabled)
    .opacity(this.disabled ? 0.45 : 1)
    .accessibilityText((this.compactMode ? `${this.providerLabel()} ${this.displayModelName()}` : `${this.primaryLabel()} ${this.suffixLabel()}`).trim())
    .onClick(() => {
      if (!this.disabled) {
        this.onPress();
      }
    });
  }
}
