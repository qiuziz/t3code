import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';
import {
  ModelOptionItem,
  ModelSelectionPayload,
  ProviderOptionChoice,
  ProviderOptionDescriptor,
  ProviderOptionSelection,
  resolveCurrentModelOption,
  resolveDescriptorChoiceLabel,
  resolveProviderAccentColor,
  resolveProviderBadgeText,
} from './ComposerModelControl';
import { ProviderIcon } from './ProviderIcon';

export interface ProviderGroupItem {
  providerKey: string;
  providerLabel: string;
  providerDriver: string;
  models: ModelOptionItem[];
}

export interface RuntimeModeOption {
  mode: string;
  label: string;
  description: string;
}

const RUNTIME_MODE_OPTIONS: RuntimeModeOption[] = [
  {
    mode: 'approval-required',
    label: 'Supervised',
    description: 'Ask before commands and file changes.',
  },
  {
    mode: 'auto-accept-edits',
    label: 'Auto-accept edits',
    description: 'Auto-approve edits, ask before other actions.',
  },
  {
    mode: 'auto',
    label: 'Auto',
    description: 'Supported providers approve routine actions; others still ask.',
  },
  {
    mode: 'full-access',
    label: 'Full access',
    description: 'Allow commands and edits without prompts.',
  },
];

@Component
export struct ModelPickerSheet {
  @Prop modelOptions: ModelOptionItem[] = [];
  @Prop currentSelection: ModelSelectionPayload | null = null;
  @Prop currentRuntimeMode: string = 'approval-required';

  // Wired: onSelectModel → thread.model-selection.set; onUpdateRuntimeMode; onToggleFavorite → setModelFavorites.
  onSelectModel: (selection: object) => void = (_selection: object): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onToggleFavorite: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onClose: () => void = (): void => {};

  @State searchQuery: string = '';
  @State favoritesOnly: boolean = false;
  @State providerFilter: string = '';
  @State showLegacy: boolean = false;
  @State collapsedProviderKeys: string[] = [];
  @State pendingSelection: ModelSelectionPayload | null = null;
  @State pendingRuntimeMode: string = '';

  private effectiveSelection(): ModelSelectionPayload | null {
    return this.pendingSelection !== null ? this.pendingSelection : this.currentSelection;
  }

  private effectiveRuntimeMode(): string {
    return this.pendingRuntimeMode.length > 0 ? this.pendingRuntimeMode : this.currentRuntimeMode;
  }

  private hasPendingChanges(): boolean {
    return this.pendingSelection !== null || this.pendingRuntimeMode.length > 0;
  }

  private hasLegacyModels(): boolean {
    for (let i: number = 0; i < this.modelOptions.length; i++) {
      if (this.modelOptions[i].isLegacy) {
        return true;
      }
    }
    return false;
  }

  private hasCustomFilter(): boolean {
    return this.favoritesOnly || this.providerFilter.length > 0 || this.showLegacy;
  }

  private collectProviders(): ProviderGroupItem[] {
    const groups: ProviderGroupItem[] = [];
    for (let i: number = 0; i < this.modelOptions.length; i++) {
      const opt: ModelOptionItem = this.modelOptions[i];
      let target: ProviderGroupItem | null = null;
      for (let g: number = 0; g < groups.length; g++) {
        if (groups[g].providerKey === opt.providerKey) {
          target = groups[g];
          break;
        }
      }
      if (target === null) {
        target = {
          providerKey: opt.providerKey,
          providerLabel: opt.providerLabel,
          providerDriver: opt.providerDriver,
          models: [],
        };
        groups.push(target);
      }
      target.models.push(opt);
    }
    return groups;
  }

  private filteredProviderGroups(): ProviderGroupItem[] {
    const query: string = this.searchQuery.trim().toLowerCase();
    const allGroups: ProviderGroupItem[] = this.collectProviders();
    const result: ProviderGroupItem[] = [];

    for (let g: number = 0; g < allGroups.length; g++) {
      const group: ProviderGroupItem = allGroups[g];
      if (this.providerFilter.length > 0 && group.providerKey !== this.providerFilter) {
        continue;
      }
      const matched: ModelOptionItem[] = [];
      for (let m: number = 0; m < group.models.length; m++) {
        const opt: ModelOptionItem = group.models[m];
        if (opt.isHidden === true) {
          continue;
        }
        if (this.favoritesOnly && opt.isFavorite !== true) {
          continue;
        }
        if (!this.showLegacy && opt.isLegacy && !this.isOptionSelected(opt)) {
          continue;
        }
        if (query.length > 0) {
          const hay: string =
            `${opt.label} ${opt.shortName ?? ''} ${opt.subtitle} ${opt.providerLabel} ${opt.selection.model}`
              .toLowerCase();
          if (!hay.includes(query)) {
            continue;
          }
        }
        matched.push(opt);
      }
      if (matched.length > 0) {
        result.push({
          providerKey: group.providerKey,
          providerLabel: group.providerLabel,
          providerDriver: group.providerDriver,
          models: this.orderModelsFavoritesFirst(matched),
        });
      }
    }
    return result;
  }

  private isNarrowed(): boolean {
    return (
      this.favoritesOnly ||
      this.providerFilter.length > 0 ||
      this.searchQuery.trim().length > 0
    );
  }

  /** True when this provider group contains the currently applied/pending selection. */
  private providerContainsSelection(group: ProviderGroupItem): boolean {
    for (let i: number = 0; i < group.models.length; i++) {
      if (this.isOptionSelected(group.models[i])) {
        return true;
      }
    }
    return false;
  }

  /**
   * iOS providerSectionIsCollapsed: defaultExpanded when the section holds the
   * applied model; collapsedProviderKeys stores expansion overrides (toggles).
   */
  private isProviderCollapsed(providerKey: string): boolean {
    if (this.isNarrowed()) {
      return false;
    }
    const groups: ProviderGroupItem[] = this.collectProviders();
    let defaultExpanded: boolean = false;
    for (let i: number = 0; i < groups.length; i++) {
      if (groups[i].providerKey === providerKey) {
        defaultExpanded = this.providerContainsSelection(groups[i]);
        break;
      }
    }
    const hasOverride: boolean = this.collapsedProviderKeys.indexOf(providerKey) >= 0;
    // Same boolean as iOS: defaultExpanded ? hasOverride : !hasOverride
    return defaultExpanded ? hasOverride : !hasOverride;
  }

  private toggleProviderCollapsed(providerKey: string): void {
    const next: string[] = [];
    let removed: boolean = false;
    for (let i: number = 0; i < this.collapsedProviderKeys.length; i++) {
      if (this.collapsedProviderKeys[i] === providerKey) {
        removed = true;
      } else {
        next.push(this.collapsedProviderKeys[i]);
      }
    }
    if (!removed) {
      next.push(providerKey);
    }
    this.collapsedProviderKeys = next;
  }

  /** Favorites first within a provider group (iOS favoritesFirst). */
  private orderModelsFavoritesFirst(models: ModelOptionItem[]): ModelOptionItem[] {
    const favorites: ModelOptionItem[] = [];
    const others: ModelOptionItem[] = [];
    for (let i: number = 0; i < models.length; i++) {
      if (models[i].isFavorite === true) {
        favorites.push(models[i]);
      } else {
        others.push(models[i]);
      }
    }
    return favorites.concat(others);
  }

  private isOptionSelected(opt: ModelOptionItem): boolean {
    const sel: ModelSelectionPayload | null = this.effectiveSelection();
    if (sel === null) {
      return false;
    }
    return (
      sel.instanceId === opt.selection.instanceId &&
      sel.model === opt.selection.model
    );
  }

  private selectModelOption(opt: ModelOptionItem): void {
    if (opt.isUnavailable === true) {
      return;
    }
    const nextOptions: ProviderOptionSelection[] | undefined =
      opt.selection.options !== undefined ? opt.selection.options.slice() : undefined;
    const payload: ModelSelectionPayload = {
      instanceId: opt.selection.instanceId,
      model: opt.selection.model,
      options: nextOptions,
    };
    this.pendingSelection = payload;
  }

  private displayedModelOption(): ModelOptionItem | null {
    return resolveCurrentModelOption(this.modelOptions, this.effectiveSelection());
  }

  private displayedDescriptors(): ProviderOptionDescriptor[] {
    const opt: ModelOptionItem | null = this.displayedModelOption();
    if (opt === null || opt.optionDescriptors === undefined) {
      return [];
    }
    return opt.optionDescriptors;
  }

  private isBooleanDescriptorOn(desc: ProviderOptionDescriptor): boolean {
    const sel: ModelSelectionPayload | null = this.effectiveSelection();
    if (sel !== null && sel.options !== undefined) {
      for (let i: number = 0; i < sel.options.length; i++) {
        if (sel.options[i].id === desc.id) {
          return sel.options[i].value === true;
        }
      }
    }
    return desc.currentValue === true;
  }

  private applyDescriptorValue(descriptorId: string, value: string | boolean): void {
    const base: ModelSelectionPayload | null = this.effectiveSelection();
    if (base === null) {
      return;
    }
    const currentOpts: ProviderOptionSelection[] =
      base.options !== undefined ? base.options.slice() : [];
    const nextOpts: ProviderOptionSelection[] = [];
    let replaced: boolean = false;
    for (let i: number = 0; i < currentOpts.length; i++) {
      if (currentOpts[i].id === descriptorId) {
        nextOpts.push({ id: descriptorId, value: value });
        replaced = true;
      } else {
        nextOpts.push(currentOpts[i]);
      }
    }
    if (!replaced) {
      nextOpts.push({ id: descriptorId, value: value });
    }
    this.pendingSelection = {
      instanceId: base.instanceId,
      model: base.model,
      options: nextOpts,
    };
  }

  private availableRuntimeModes(): RuntimeModeOption[] {
    const opt: ModelOptionItem | null = this.displayedModelOption();
    if (opt === null || opt.supportedRuntimeModes === undefined || opt.supportedRuntimeModes.length === 0) {
      return RUNTIME_MODE_OPTIONS;
    }
    const allowed: string[] = opt.supportedRuntimeModes;
    const filtered: RuntimeModeOption[] = [];
    for (let i: number = 0; i < RUNTIME_MODE_OPTIONS.length; i++) {
      if (allowed.indexOf(RUNTIME_MODE_OPTIONS[i].mode) >= 0) {
        filtered.push(RUNTIME_MODE_OPTIONS[i]);
      }
    }
    return filtered.length > 0 ? filtered : RUNTIME_MODE_OPTIONS;
  }

  private runtimeModeLabel(mode: string): string {
    for (let i: number = 0; i < RUNTIME_MODE_OPTIONS.length; i++) {
      if (RUNTIME_MODE_OPTIONS[i].mode === mode) {
        return RUNTIME_MODE_OPTIONS[i].label;
      }
    }
    return mode;
  }

  private commitAndClose(): void {
    if (this.pendingSelection !== null) {
      const payload: ModelSelectionPayload = this.pendingSelection;
      this.onSelectModel(payload as object);
    }
    if (this.pendingRuntimeMode.length > 0 && this.pendingRuntimeMode !== this.currentRuntimeMode) {
      this.onUpdateRuntimeMode(this.pendingRuntimeMode);
    }
    this.onClose();
  }

  private buildFiltersMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: `${this.favoritesOnly ? '✓ ' : ''}Favorites only`,
      action: (): void => {
        this.favoritesOnly = !this.favoritesOnly;
      },
    });
    items.push({
      value: `${this.providerFilter.length === 0 ? '✓ ' : ''}Provider: All`,
      action: (): void => {
        this.providerFilter = '';
      },
    });
    const providers: ProviderGroupItem[] = this.collectProviders();
    for (let i: number = 0; i < providers.length; i++) {
      const p: ProviderGroupItem = providers[i];
      items.push({
        value: `${this.providerFilter === p.providerKey ? '✓ ' : ''}Provider: ${p.providerLabel}`,
        action: (): void => {
          this.providerFilter = p.providerKey;
        },
      });
    }
    if (this.hasLegacyModels()) {
      items.push({
        value: `${this.showLegacy ? '✓ ' : ''}Show legacy models`,
        action: (): void => {
          this.showLegacy = !this.showLegacy;
        },
      });
    }
    return items;
  }

  private buildDescriptorMenu(desc: ProviderOptionDescriptor): MenuElement[] {
    const items: MenuElement[] = [];
    const choices: ProviderOptionChoice[] = desc.options !== undefined ? desc.options : [];
    const currentLabel: string = resolveDescriptorChoiceLabel(desc, this.effectiveSelection(), null);
    for (let i: number = 0; i < choices.length; i++) {
      const choice: ProviderOptionChoice = choices[i];
      items.push({
        value: `${choice.label === currentLabel ? '✓ ' : ''}${choice.label}`,
        action: (): void => {
          this.applyDescriptorValue(desc.id, choice.id);
        },
      });
    }
    return items;
  }

  private buildRuntimeMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    const choices: RuntimeModeOption[] = this.availableRuntimeModes();
    const active: string = this.effectiveRuntimeMode();
    for (let i: number = 0; i < choices.length; i++) {
      const choice: RuntimeModeOption = choices[i];
      items.push({
        value: `${choice.mode === active ? '✓ ' : ''}${choice.label}`,
        action: (): void => {
          this.pendingRuntimeMode = choice.mode;
        },
      });
    }
    return items;
  }

  build() {
    Column() {
      // Duo/iOS AppBar: Close + Title + filter icon menu + Save/Done (check when idle)
      Row({ space: 8 }) {
        Row() {
          Text('✕')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.onClose();
        });

        Text('Thread settings')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1);

        Row() {
          SymbolGlyph($r('sys.symbol.line_3_horizontal'))
            .fontSize(16)
            .fontColor([this.hasCustomFilter() ? IosTheme.PRIMARY : IosTheme.FOREGROUND]);
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(this.hasCustomFilter() ? '#E0E6F7' : IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .bindMenu(this.buildFiltersMenu());

        if (this.hasPendingChanges()) {
          Button('Save')
            .height(34)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .borderRadius(17)
            .onClick(() => {
              this.commitAndClose();
            });
        } else {
          Row() {
            SymbolGlyph($r('sys.symbol.checkmark_circle'))
              .fontSize(16)
              .fontColor([IosTheme.FOREGROUND]);
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.commitAndClose();
          });
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 });

      Scroll() {
        Column({ space: 12 }) {
          if (this.filteredProviderGroups().length === 0) {
            Column({ space: 6 }) {
              Text(
                this.favoritesOnly && this.providerFilter.length === 0 && this.searchQuery.trim().length === 0
                  ? 'No favorite models'
                  : this.hasCustomFilter() || this.searchQuery.trim().length > 0
                    ? 'No matching models'
                    : 'No available models',
              )
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
            .width('100%')
            .padding({ top: 36, bottom: 24, left: 24, right: 24 })
            .alignItems(HorizontalAlign.Center);
          } else {
            ForEach(
              this.filteredProviderGroups(),
              (group: ProviderGroupItem) => {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    // iOS ThreadSettingsSheet: ProviderIcon size 15 next to the provider name.
                    ProviderIcon({ driver: group.providerDriver, iconSize: 15 })

                    Text(group.providerLabel)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(IosTheme.FOREGROUND_MUTED)
                      .layoutWeight(1);

                    if (!this.isNarrowed()) {
                      if (this.isProviderCollapsed(group.providerKey)) {
                        Text(`${group.models.length}`)
                          .fontSize(11)
                          .fontColor(IosTheme.FOREGROUND_TERTIARY);
                      }
                      Text(this.isProviderCollapsed(group.providerKey) ? '▸' : '▾')
                        .fontSize(12)
                        .fontColor(IosTheme.FOREGROUND_TERTIARY);
                    }
                  }
                  .width('100%')
                  .constraintSize({ minHeight: 36 })
                  .padding({ left: 20, right: 20, top: 4 })
                  .onClick(() => {
                    if (!this.isNarrowed()) {
                      this.toggleProviderCollapsed(group.providerKey);
                    }
                  });

                  if (!this.isProviderCollapsed(group.providerKey)) {
                    Column() {
                      ForEach(
                        group.models,
                        (opt: ModelOptionItem, idx: number) => {
                          Column() {
                            Row({ space: 8 }) {
                              Column({ space: 2 }) {
                                Row({ space: 6 }) {
                                  Text(opt.label)
                                    .fontSize(15)
                                    .fontWeight(FontWeight.Medium)
                                    .fontColor(IosTheme.FOREGROUND)
                                    .maxLines(1)
                                    .textOverflow({ overflow: TextOverflow.Ellipsis });

                                  if (opt.isDefault) {
                                    Text('Default')
                                      .fontSize(10)
                                      .fontWeight(FontWeight.Bold)
                                      .fontColor(IosTheme.FOREGROUND_MUTED)
                                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                      .borderRadius(6)
                                      .backgroundColor(IosTheme.CARD_BG);
                                  }

                                  if (opt.isLegacy) {
                                    Text('Legacy')
                                      .fontSize(10)
                                      .fontWeight(FontWeight.Bold)
                                      .fontColor(IosTheme.FOREGROUND_MUTED)
                                      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                      .borderRadius(6)
                                      .backgroundColor(IosTheme.SUBTLE_BG);
                                  }

                                  if (opt.isUnavailable === true) {
                                    Text('Unavailable')
                                      .fontSize(11)
                                      .fontColor(IosTheme.WARNING_FG);
                                  }
                                }

                                if (opt.subtitle.length > 0) {
                                  Text(opt.subtitle)
                                    .fontSize(12)
                                    .fontColor(IosTheme.FOREGROUND_MUTED)
                                    .maxLines(1)
                                    .textOverflow({ overflow: TextOverflow.Ellipsis });
                                }
                              }
                              .layoutWeight(1)
                              .alignItems(HorizontalAlign.Start)
                              .opacity(opt.isUnavailable === true ? 0.5 : 1)
                              .onClick(() => {
                                this.selectModelOption(opt);
                              });

                              if (this.isOptionSelected(opt)) {
                                Text('✓')
                                  .fontSize(16)
                                  .fontWeight(FontWeight.Bold)
                                  .fontColor(IosTheme.PRIMARY);
                              }

                              Row() {
                                Text(opt.isFavorite === true ? '★' : '☆')
                                  .fontSize(17)
                                  .fontColor(
                                    opt.isFavorite === true
                                      ? IosTheme.PRIMARY
                                      : IosTheme.FOREGROUND_TERTIARY,
                                  );
                              }
                              .width(36)
                              .height(44)
                              .justifyContent(FlexAlign.Center)
                              .onClick(() => {
                                this.onToggleFavorite(opt);
                              });
                            }
                            .width('100%')
                            .constraintSize({ minHeight: 44 })
                            .padding({ left: 16, right: 10, top: 6, bottom: 6 });

                            if (idx < group.models.length - 1) {
                              Divider()
                                .strokeWidth('1px')
                                .color(IosTheme.BORDER_SUBTLE)
                                .margin({ left: 16 });
                            }
                          }
                        },
                        (opt: ModelOptionItem): string => `${opt.key}:${opt.isFavorite === true ? '1' : '0'}`,
                      );
                    }
                    .margin({ left: 16, right: 16 })
                    .borderRadius(16)
                    .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
                    .clip(true);
                  }
                }
                .width('100%');
              },
              (group: ProviderGroupItem): string =>
                `${group.providerKey}|${this.searchQuery}|${this.favoritesOnly ? '1' : '0'}|${this.showLegacy ? '1' : '0'}|${this.isProviderCollapsed(group.providerKey) ? '1' : '0'}|${group.models.length}`,
            );
          }

          // Bottom Options section: model traits (e.g. Reasoning) + Runtime
          Column({ space: 6 }) {
            Text('Options')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .padding({ left: 20, right: 20, top: 8 });

            Column() {
              ForEach(
                this.displayedDescriptors(),
                (desc: ProviderOptionDescriptor) => {
                  Column() {
                    if (desc.type === 'boolean') {
                      Row() {
                        Text(desc.label)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(IosTheme.FOREGROUND)
                          .layoutWeight(1);

                        Toggle({
                          type: ToggleType.Switch,
                          isOn: this.isBooleanDescriptorOn(desc),
                        })
                          .selectedColor(IosTheme.PRIMARY)
                          .onChange((isOn: boolean) => {
                            this.applyDescriptorValue(desc.id, isOn);
                          });
                      }
                      .width('100%')
                      .constraintSize({ minHeight: 44 })
                      .padding({ left: 16, right: 14, top: 4, bottom: 4 });
                    } else {
                      Row({ space: 8 }) {
                        Text(desc.label)
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(IosTheme.FOREGROUND)
                          .layoutWeight(1);

                        Text(resolveDescriptorChoiceLabel(desc, this.effectiveSelection(), null))
                          .fontSize(14)
                          .fontColor(IosTheme.FOREGROUND_MUTED)
                          .maxLines(1);

                        Text('›')
                          .fontSize(16)
                          .fontColor(IosTheme.FOREGROUND_TERTIARY);
                      }
                      .width('100%')
                      .constraintSize({ minHeight: 44 })
                      .padding({ left: 16, right: 14, top: 6, bottom: 6 })
                      .bindMenu(this.buildDescriptorMenu(desc));
                    }

                    Divider()
                      .strokeWidth('1px')
                      .color(IosTheme.BORDER_SUBTLE)
                      .margin({ left: 16 });
                  }
                },
                (desc: ProviderOptionDescriptor): string => `${desc.id}:${desc.type}`,
              );

              Row({ space: 8 }) {
                Text('Runtime')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.FOREGROUND)
                  .layoutWeight(1);

                Text(this.runtimeModeLabel(this.effectiveRuntimeMode()))
                  .fontSize(14)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(1);

                Text('›')
                  .fontSize(16)
                  .fontColor(IosTheme.FOREGROUND_TERTIARY);
              }
              .width('100%')
              .constraintSize({ minHeight: 44 })
              .padding({ left: 16, right: 14, top: 6, bottom: 6 })
              .bindMenu(this.buildRuntimeMenu());
            }
            .margin({ left: 16, right: 16 })
            .borderRadius(16)
            .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
            .clip(true);
          }
          .width('100%')
          .padding({ bottom: 24 });
        }
        .width('100%');
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off);

      // Duo AppBar search (inline) sits under the list — Find a model
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(14)
          .fontColor([IosTheme.FOREGROUND_MUTED])
          .margin({ left: 4 });
        TextInput({ placeholder: 'Find a model', text: $$this.searchQuery })
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => {
            this.searchQuery = value;
          });

        if (this.searchQuery.length > 0) {
          Text('✕')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .padding(6)
            .onClick(() => {
              this.searchQuery = '';
            });
        }
      }
      .width('100%')
      .padding({ left: 12, right: 8 })
      .margin({ left: 16, right: 16, top: 4, bottom: 12 })
      .borderRadius(12)
      .backgroundColor(ComposerTokens.GROUPED_CARD_BG);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ComposerTokens.SHEET_BG);
  }
}
