import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';
import {
  ModelOptionItem,
  ModelSelectionPayload,
  ProviderOptionChoice,
  ProviderOptionDescriptor,
  ProviderOptionSelection,
  descriptorSupportsPromptValue,
  isUltrathinkPrompt,
  modelOptionMemory,
  resolveCurrentModelOption,
  resolveDescriptorChoiceLabel,
  withImplicitFastModeDefault,
} from './ComposerModelControl';
import { ProviderIcon } from './ProviderIcon';

export interface ProviderGroupItem {
  providerKey: string;
  providerLabel: string;
  providerDriver: string;
  providerIconUrl?: string;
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
  @Prop reportedSelection: ModelSelectionPayload | null = null;
  @Prop currentRuntimeMode: string = 'approval-required';
  @Prop prompt: string = '';

  onSelectModel: (selection: object) => void = (_selection: object): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onToggleFavorite: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onToggleHidden: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onRefreshCatalog: () => void = (): void => {};
  onPromptChange: (text: string) => void = (_text: string): void => {};
  onClose: () => void = (): void => {};

  @State searchQuery: string = '';
  @State favoritesOnly: boolean = false;
  @State providerFilter: string = '';
  @State showLegacy: boolean = false;
  @State manageHidden: boolean = false;
  @State refreshingCatalog: boolean = false;
  @State collapsedProviderKeys: string[] = [];
  @State pendingSelection: ModelSelectionPayload | null = null;
  @State pendingRuntimeMode: string = '';
  /** '' = main sheet; 'runtime' = runtime mode subpage; 'desc:<id>' = select descriptor subpage. */
  @State activeChoiceScreen: string = '';

  private effectiveSelection(): ModelSelectionPayload | null {
    return this.pendingSelection !== null ? this.pendingSelection : this.currentSelection;
  }

  private effectiveRuntimeMode(): string {
    return this.pendingRuntimeMode.length > 0 ? this.pendingRuntimeMode : this.currentRuntimeMode;
  }

  private hasPendingModelSwitch(): boolean {
    if (this.pendingSelection === null) {
      return false;
    }
    if (this.currentSelection === null) {
      return true;
    }
    return (
      this.pendingSelection.instanceId !== this.currentSelection.instanceId ||
      this.pendingSelection.model !== this.currentSelection.model
    );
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

  private hasHideableModels(): boolean {
    for (let i: number = 0; i < this.modelOptions.length; i++) {
      if (this.modelOptions[i].canHide === true || this.modelOptions[i].isHidden === true) {
        return true;
      }
    }
    return false;
  }

  private hasCustomFilter(): boolean {
    return this.favoritesOnly || this.providerFilter.length > 0 || this.showLegacy || this.manageHidden;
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
          providerIconUrl: opt.providerIconUrl,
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
        if (!this.manageHidden && opt.isHidden === true && !this.isOptionSelected(opt)) {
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
          providerIconUrl: group.providerIconUrl,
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
      this.manageHidden ||
      this.searchQuery.trim().length > 0
    );
  }

  private providerContainsSelection(group: ProviderGroupItem): boolean {
    for (let i: number = 0; i < group.models.length; i++) {
      if (this.isOptionSelected(group.models[i])) {
        return true;
      }
    }
    return false;
  }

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
    const current: ModelSelectionPayload | null = this.effectiveSelection();
    if (current !== null) {
      modelOptionMemory.save(current.instanceId, current.model, current.options);
    }
    const initialOptions: ProviderOptionSelection[] | undefined =
      opt.selection.options !== undefined && opt.selection.options.length > 0
        ? opt.selection.options.slice()
        : modelOptionMemory.read(opt.selection.instanceId, opt.selection.model);
    const normalized: ModelSelectionPayload = {
      instanceId: opt.selection.instanceId,
      model: opt.selection.model,
      options: withImplicitFastModeDefault(opt, initialOptions),
    };
    if (
      this.currentSelection !== null &&
      normalized.instanceId === this.currentSelection.instanceId &&
      normalized.model === this.currentSelection.model
    ) {
      this.pendingSelection = null;
      return;
    }
    this.pendingSelection = normalized;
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

  private findDescriptorById(descriptorId: string): ProviderOptionDescriptor | null {
    const descriptors: ProviderOptionDescriptor[] = this.displayedDescriptors();
    for (let i: number = 0; i < descriptors.length; i++) {
      if (descriptors[i].id === descriptorId) {
        return descriptors[i];
      }
    }
    return null;
  }

  private isUltrathinkActiveFor(desc: ProviderOptionDescriptor): boolean {
    return descriptorSupportsPromptValue(desc, 'ultrathink') && isUltrathinkPrompt(this.prompt);
  }

  private hasUltrathinkNotice(): boolean {
    if (!isUltrathinkPrompt(this.prompt)) {
      return false;
    }
    const descriptors: ProviderOptionDescriptor[] = this.displayedDescriptors();
    for (let i: number = 0; i < descriptors.length; i++) {
      if (descriptorSupportsPromptValue(descriptors[i], 'ultrathink')) {
        return true;
      }
    }
    return false;
  }

  private syncUltrathinkInPrompt(enable: boolean): void {
    const hasUltra: boolean = isUltrathinkPrompt(this.prompt);
    if (enable && !hasUltra) {
      const next: string = this.prompt.trim().length > 0 ? `ultrathink ${this.prompt}` : 'ultrathink';
      this.onPromptChange(next);
    } else if (!enable && hasUltra) {
      const cleaned: string = this.prompt
        .replace(/\bultrathink\b/gi, '')
        .replace(/^\s+/, '')
        .replace(/\s{2,}/g, ' ');
      this.onPromptChange(cleaned);
    }
  }

  private descriptorDisplayLabel(desc: ProviderOptionDescriptor): string {
    if (this.isUltrathinkActiveFor(desc)) {
      const choices: ProviderOptionChoice[] = desc.options !== undefined ? desc.options : [];
      for (let i: number = 0; i < choices.length; i++) {
        if (choices[i].id.toLowerCase() === 'ultrathink') {
          return choices[i].label;
        }
      }
      return 'Ultrathink';
    }
    return resolveDescriptorChoiceLabel(desc, this.effectiveSelection(), this.reportedSelection);
  }

  private isChoiceSelected(desc: ProviderOptionDescriptor, choice: ProviderOptionChoice): boolean {
    if (this.isUltrathinkActiveFor(desc)) {
      return choice.id.toLowerCase() === 'ultrathink';
    }
    const label: string = resolveDescriptorChoiceLabel(desc, this.effectiveSelection(), this.reportedSelection);
    return choice.label === label;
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
    if (this.reportedSelection !== null && this.reportedSelection.options !== undefined) {
      for (let i: number = 0; i < this.reportedSelection.options.length; i++) {
        if (this.reportedSelection.options[i].id === desc.id) {
          return this.reportedSelection.options[i].value === true;
        }
      }
    }
    return desc.currentValue === true;
  }

  private applyDescriptorValue(desc: ProviderOptionDescriptor, value: string | boolean): void {
    if (typeof value === 'string' && descriptorSupportsPromptValue(desc, 'ultrathink')) {
      if (value.toLowerCase() === 'ultrathink') {
        this.syncUltrathinkInPrompt(true);
        return;
      }
      if (isUltrathinkPrompt(this.prompt)) {
        this.syncUltrathinkInPrompt(false);
      }
    }
    const base: ModelSelectionPayload | null = this.effectiveSelection();
    if (base === null) {
      return;
    }
    const currentOpts: ProviderOptionSelection[] =
      base.options !== undefined ? base.options.slice() : [];
    const nextOpts: ProviderOptionSelection[] = [];
    let replaced: boolean = false;
    for (let i: number = 0; i < currentOpts.length; i++) {
      if (currentOpts[i].id === desc.id) {
        nextOpts.push({ id: desc.id, value: value });
        replaced = true;
      } else {
        nextOpts.push(currentOpts[i]);
      }
    }
    if (!replaced) {
      nextOpts.push({ id: desc.id, value: value });
    }
    const nextSelection: ModelSelectionPayload = {
      instanceId: base.instanceId,
      model: base.model,
      options: nextOpts,
    };
    modelOptionMemory.save(nextSelection.instanceId, nextSelection.model, nextSelection.options);
    if (this.hasPendingModelSwitch()) {
      this.pendingSelection = nextSelection;
    } else {
      // iOS parity: changing an option on the current model applies immediately.
      this.pendingSelection = null;
      this.onSelectModel(nextSelection as object);
    }
  }

  private applyRuntimeMode(mode: string): void {
    if (this.hasPendingModelSwitch()) {
      this.pendingRuntimeMode = mode;
    } else {
      this.pendingRuntimeMode = '';
      if (mode !== this.currentRuntimeMode) {
        this.onUpdateRuntimeMode(mode);
      }
    }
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
      modelOptionMemory.save(payload.instanceId, payload.model, payload.options);
      this.onSelectModel(payload as object);
    }
    if (this.pendingRuntimeMode.length > 0 && this.pendingRuntimeMode !== this.currentRuntimeMode) {
      this.onUpdateRuntimeMode(this.pendingRuntimeMode);
    }
    this.onClose();
  }

  private triggerRefreshCatalog(): void {
    if (this.refreshingCatalog) {
      return;
    }
    this.refreshingCatalog = true;
    this.onRefreshCatalog();
    setTimeout((): void => {
      this.refreshingCatalog = false;
    }, 900);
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
    if (this.hasHideableModels()) {
      items.push({
        value: `${this.manageHidden ? '✓ ' : ''}Manage hidden models`,
        action: (): void => {
          this.manageHidden = !this.manageHidden;
        },
      });
    }
    items.push({
      value: this.refreshingCatalog ? 'Refreshing models…' : 'Refresh models',
      action: (): void => {
        this.triggerRefreshCatalog();
      },
    });
    return items;
  }

  private activeSubpageDescriptor(): ProviderOptionDescriptor | null {
    if (!this.activeChoiceScreen.startsWith('desc:')) {
      return null;
    }
    return this.findDescriptorById(this.activeChoiceScreen.substring(5));
  }

  @Builder
  private ChoiceSubpage() {
    Column() {
      Row({ space: 8 }) {
        Row() {
          Text('‹')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.activeChoiceScreen = '';
        });

        Text(
          this.activeChoiceScreen === 'runtime'
            ? 'Runtime'
            : (this.activeSubpageDescriptor()?.label ?? 'Option'),
        )
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1);

        Blank().width(34);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 });

      Scroll() {
        Column({ space: 12 }) {
          if (this.activeChoiceScreen === 'runtime') {
            Column() {
              ForEach(
                this.availableRuntimeModes(),
                (choice: RuntimeModeOption, idx: number) => {
                  Column() {
                    Row({ space: 10 }) {
                      Column({ space: 2 }) {
                        Text(choice.label)
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(IosTheme.FOREGROUND);
                        Text(choice.description)
                          .fontSize(12)
                          .fontColor(IosTheme.FOREGROUND_MUTED);
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start);

                      if (choice.mode === this.effectiveRuntimeMode()) {
                        Text('✓')
                          .fontSize(16)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(IosTheme.PRIMARY);
                      }
                    }
                    .width('100%')
                    .constraintSize({ minHeight: 52 })
                    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                    .onClick(() => {
                      this.applyRuntimeMode(choice.mode);
                      this.activeChoiceScreen = '';
                    });

                    if (idx < this.availableRuntimeModes().length - 1) {
                      Divider()
                        .strokeWidth('1px')
                        .color(IosTheme.BORDER_SUBTLE)
                        .margin({ left: 16 });
                    }
                  }
                },
                (choice: RuntimeModeOption): string => `${choice.mode}:${choice.mode === this.effectiveRuntimeMode() ? '1' : '0'}`,
              );
            }
            .margin({ left: 16, right: 16 })
            .borderRadius(16)
            .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
            .clip(true);
          } else if (this.activeSubpageDescriptor() !== null) {
            if ((this.activeSubpageDescriptor()?.description ?? '').length > 0) {
              Text(this.activeSubpageDescriptor()?.description ?? '')
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .padding({ left: 20, right: 20, top: 4 });
            }

            Column() {
              ForEach(
                this.activeSubpageDescriptor()?.options ?? [],
                (choice: ProviderOptionChoice, idx: number) => {
                  Column() {
                    Row({ space: 10 }) {
                      Column({ space: 2 }) {
                        Text(choice.label)
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(IosTheme.FOREGROUND);
                        if ((choice.description ?? '').length > 0) {
                          Text(choice.description ?? '')
                            .fontSize(12)
                            .fontColor(IosTheme.FOREGROUND_MUTED);
                        }
                      }
                      .layoutWeight(1)
                      .alignItems(HorizontalAlign.Start);

                      if (
                        this.activeSubpageDescriptor() !== null &&
                        this.isChoiceSelected(this.activeSubpageDescriptor() as ProviderOptionDescriptor, choice)
                      ) {
                        Text('✓')
                          .fontSize(16)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(IosTheme.PRIMARY);
                      }
                    }
                    .width('100%')
                    .constraintSize({ minHeight: 50 })
                    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                    .onClick(() => {
                      const desc: ProviderOptionDescriptor | null = this.activeSubpageDescriptor();
                      if (desc !== null) {
                        this.applyDescriptorValue(desc, choice.id);
                      }
                      this.activeChoiceScreen = '';
                    });

                    if (idx < (this.activeSubpageDescriptor()?.options?.length ?? 0) - 1) {
                      Divider()
                        .strokeWidth('1px')
                        .color(IosTheme.BORDER_SUBTLE)
                        .margin({ left: 16 });
                    }
                  }
                },
                (choice: ProviderOptionChoice): string => `${choice.id}:${choice.label}`,
              );
            }
            .margin({ left: 16, right: 16 })
            .borderRadius(16)
            .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
            .clip(true);
          }
        }
        .width('100%')
        .padding({ bottom: 24 });
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%');
  }

  build() {
    Column() {
      if (this.activeChoiceScreen.length > 0) {
        this.ChoiceSubpage();
      } else {
        // Duo/iOS AppBar: Close + Title + filter icon menu + Save/Done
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

        if (this.manageHidden) {
          Row({ space: 8 }) {
            Text('Managing hidden models')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.PRIMARY)
              .layoutWeight(1);
            Text('Done')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.PRIMARY)
              .onClick(() => {
                this.manageHidden = false;
              });
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 4, bottom: 4 });
        }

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
                      ProviderIcon({ driver: group.providerDriver, fallbackHint: group.providerLabel, iconUrl: group.providerIconUrl ?? '', iconSize: 15 })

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

                                    if (opt.isHidden === true) {
                                      Text('Hidden')
                                        .fontSize(10)
                                        .fontWeight(FontWeight.Bold)
                                        .fontColor(IosTheme.WARNING_FG)
                                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                                        .borderRadius(6)
                                        .backgroundColor(IosTheme.WARNING_BG);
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
                                .opacity(opt.isUnavailable === true || opt.isHidden === true ? 0.55 : 1)
                                .onClick(() => {
                                  this.selectModelOption(opt);
                                });

                                if (this.isOptionSelected(opt)) {
                                  Text('✓')
                                    .fontSize(16)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(IosTheme.PRIMARY);
                                }

                                if (this.manageHidden && opt.canHide === true) {
                                  Button(opt.isHidden === true ? 'Show' : 'Hide')
                                    .height(28)
                                    .fontSize(12)
                                    .fontColor(opt.isHidden === true ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED)
                                    .backgroundColor(IosTheme.ROW_HOVER_BG)
                                    .borderRadius(10)
                                    .onClick(() => {
                                      this.onToggleHidden(opt);
                                    });
                                } else {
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
                          (opt: ModelOptionItem): string =>
                            `${opt.key}:${opt.isFavorite === true ? '1' : '0'}:${opt.isHidden === true ? '1' : '0'}:${this.manageHidden ? '1' : '0'}`,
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
                  `${group.providerKey}|${this.searchQuery}|${this.favoritesOnly ? '1' : '0'}|${this.showLegacy ? '1' : '0'}|${this.manageHidden ? '1' : '0'}|${this.isProviderCollapsed(group.providerKey) ? '1' : '0'}|${group.models.length}`,
              );
            }

            // Bottom Options section: model traits (e.g. Reasoning Effort, Fast Mode) + Runtime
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
                          Column({ space: 2 }) {
                            Text(desc.label)
                              .fontSize(14)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(IosTheme.FOREGROUND);
                            if ((desc.description ?? '').length > 0) {
                              Text(desc.description ?? '')
                                .fontSize(11)
                                .fontColor(IosTheme.FOREGROUND_MUTED)
                                .maxLines(2);
                            }
                          }
                          .layoutWeight(1)
                          .alignItems(HorizontalAlign.Start);

                          Toggle({
                            type: ToggleType.Switch,
                            isOn: this.isBooleanDescriptorOn(desc),
                          })
                            .selectedColor(IosTheme.PRIMARY)
                            .onChange((isOn: boolean) => {
                              this.applyDescriptorValue(desc, isOn);
                            });
                        }
                        .width('100%')
                        .constraintSize({ minHeight: 44 })
                        .padding({ left: 16, right: 14, top: 6, bottom: 6 });
                      } else {
                        Row({ space: 8 }) {
                          Text(desc.label)
                            .fontSize(14)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(IosTheme.FOREGROUND)
                            .layoutWeight(1);

                          Text(this.descriptorDisplayLabel(desc))
                            .fontSize(14)
                            .fontColor(
                              this.isUltrathinkActiveFor(desc)
                                ? IosTheme.PRIMARY
                                : IosTheme.FOREGROUND_MUTED,
                            )
                            .maxLines(1);

                          Text('›')
                            .fontSize(16)
                            .fontColor(IosTheme.FOREGROUND_TERTIARY);
                        }
                        .width('100%')
                        .constraintSize({ minHeight: 44 })
                        .padding({ left: 16, right: 14, top: 6, bottom: 6 })
                        .onClick(() => {
                          this.activeChoiceScreen = `desc:${desc.id}`;
                        });
                      }

                      Divider()
                        .strokeWidth('1px')
                        .color(IosTheme.BORDER_SUBTLE)
                        .margin({ left: 16 });
                    }
                  },
                  (desc: ProviderOptionDescriptor): string =>
                    `${desc.id}:${desc.type}:${this.descriptorDisplayLabel(desc)}`,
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
                .onClick(() => {
                  this.activeChoiceScreen = 'runtime';
                });
              }
              .margin({ left: 16, right: 16 })
              .borderRadius(16)
              .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
              .clip(true);

              if (this.hasUltrathinkNotice()) {
                Text('Ultrathink is active because your draft contains "ultrathink".')
                  .fontSize(12)
                  .fontColor(IosTheme.PRIMARY)
                  .padding({ left: 20, right: 20, top: 2 });
              }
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ComposerTokens.SHEET_BG);
  }
}
