import { IosTheme } from './IosTheme';

/**
 * Model option & selection contracts aligned with packages/contracts/src/modelSelection.ts,
 * packages/contracts/src/model.ts, and apps/mobile/src/lib/modelOptions.ts.
 * TODO(W-C): ThreadStore.modelOptions() should return ModelOptionItem[] derived from
 * server.getSettings / serverConfig providers, and ThreadView.onSelectModel should dispatch
 * orchestration.dispatchCommand("thread.model-selection.set").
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
}

export interface ModelOptionItem {
  key: string;
  label: string;
  shortName?: string;
  subtitle: string;
  providerKey: string;
  providerLabel: string;
  providerDriver: string;
  isDefault: boolean;
  isLegacy: boolean;
  isUnavailable?: boolean;
  isHidden?: boolean;
  isFavorite?: boolean;
  supportedRuntimeModes?: string[];
  optionDescriptors?: ProviderOptionDescriptor[];
  selection: ModelSelectionPayload;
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
): string {
  const selections: ProviderOptionSelection[] =
    selection !== null && selection.options !== undefined ? selection.options : [];
  let selectedValue: string | boolean | undefined = descriptor.currentValue;
  for (let i: number = 0; i < selections.length; i++) {
    if (selections[i].id === descriptor.id) {
      selectedValue = selections[i].value;
      break;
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
    return selectedValue;
  }

  for (let i: number = 0; i < choices.length; i++) {
    if (choices[i].isDefault === true) {
      return choices[i].label;
    }
  }
  return choices.length > 0 ? choices[0].label : '';
}

export function buildTraitSummary(
  option: ModelOptionItem | null,
  selection: ModelSelectionPayload | null,
): string {
  if (option === null || option.optionDescriptors === undefined) {
    return '';
  }
  const parts: string[] = [];
  for (let i: number = 0; i < option.optionDescriptors.length; i++) {
    const desc: ProviderOptionDescriptor = option.optionDescriptors[i];
    const label: string = resolveDescriptorChoiceLabel(desc, selection);
    if (label.length > 0) {
      parts.push(label);
    }
  }
  return parts.join(' · ');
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
    return buildTraitSummary(this.modelOption, this.selection);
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
      Row() {
        Text(this.badgeText())
          .fontSize(this.usesLargeControls ? 11 : 9)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .maxLines(1);
      }
      .width(this.iconSize())
      .height(this.iconSize())
      .borderRadius(this.iconSize() / 2)
      .backgroundColor(resolveProviderAccentColor(this.driverName()))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText(this.providerLabel().length > 0 ? this.providerLabel() : this.badgeText());

      // Expanded: provider name + model/traits (QA: never initials-only).
      // Compact (same row as Ask anything): short model only so the placeholder stays visible.
      if (this.compactMode) {
        Text(this.displayModelName())
          .fontSize(this.usesLargeControls ? 13 : 12)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 96 });
      } else {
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

      Text('▾')
        .fontSize(this.usesLargeControls ? 12 : 10)
        .fontColor(IosTheme.FOREGROUND_MUTED);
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
