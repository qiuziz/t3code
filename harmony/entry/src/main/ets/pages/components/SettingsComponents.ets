/**
 * Grouped-list primitives for the native Settings screen, styled against
 * apps/mobile/src/features/settings/components (SettingsSection / SettingsRow /
 * ListRowLayout) and the light theme tokens in generated-uniwind-themes.css.
 */

import { IosTheme, MobileThemePalette } from './IosTheme';

export class SettingsTheme {
  /** generated-uniwind-themes.css: --color-grouped-card */
  static GROUPED_CARD_BG: string = '#F4F4F5';
  /** MOBILE_SHAPE.group.ios */
  static readonly CARD_RADIUS: number = 24;
  static readonly ROW_HEIGHT: number = 52;
  static readonly ROW_PADDING_LEFT: number = 16;
  static readonly ROW_PADDING_RIGHT: number = 14;
  static SECTION_TITLE_COLOR: string = '#6F6F79';
  /** --color-chevron with its 0.42 alpha */
  static CHEVRON_COLOR: string = '#8C71717B';
  static readonly SEPARATOR_INSET: number = 52;

  static applyScheme(dark: boolean): void {
    if (dark) {
      SettingsTheme.GROUPED_CARD_BG = '#1A1B1B';
      SettingsTheme.SECTION_TITLE_COLOR = '#838383';
      SettingsTheme.CHEVRON_COLOR = '#8C818181';
      return;
    }
    SettingsTheme.GROUPED_CARD_BG = '#F4F4F5';
    SettingsTheme.SECTION_TITLE_COLOR = '#6F6F79';
    SettingsTheme.CHEVRON_COLOR = '#8C71717B';
  }

  static applyPalette(palette: MobileThemePalette): void {
    SettingsTheme.GROUPED_CARD_BG = palette.groupedCard;
    SettingsTheme.SECTION_TITLE_COLOR = palette.foregroundMuted;
    SettingsTheme.CHEVRON_COLOR = palette.chevronColor;
  }
}

@Component
struct SettingsGlyph {
  @Prop name: string = '';
  @Prop color: string = IosTheme.FOREGROUND;
  @Prop glyphSize: number = 22;

  private symbol(): Resource {
    switch (this.name) {
      case 'desktop':
        return $r('sys.symbol.display');
      case 'brush':
        return $r('sys.symbol.paintbrush');
      case 'chat':
        return $r('sys.symbol.ellipsis_bubble');
      case 'mic':
        return $r('sys.symbol.mic');
      case 'person':
        return $r('sys.symbol.person_crop_circle_fill');
      case 'threads':
        return $r('sys.symbol.text_bubble_left_2');
      case 'folder':
        return $r('sys.symbol.folder');
      case 'archive':
        return $r('sys.symbol.archivebox');
      case 'bell':
        return $r('sys.symbol.bell');
      case 'compass':
        return $r('sys.symbol.compass');
      case 'globe':
        return $r('sys.symbol.translate');
      case 'clock':
        return $r('sys.symbol.clock');
      default:
        return $r('sys.symbol.info_circle');
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(this.symbol())
        .fontSize(18)
        .fontColor([this.color]);
    }
    .width(this.glyphSize)
    .height(this.glyphSize);
  }
}

/** One tappable row of a grouped card: icon, label, optional trailing value, chevron. */
@Component
export struct SettingsGroupRow {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop dimmed: boolean = false;
  onTap: () => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      SettingsGlyph({
        name: this.icon,
        color: this.dimmed ? IosTheme.FOREGROUND_TERTIARY : IosTheme.FOREGROUND,
      });
      Text(this.label)
        .fontSize(16)
        .fontColor(this.dimmed ? IosTheme.FOREGROUND_TERTIARY : IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (this.value.length > 0) {
        Text(this.value)
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 180 })
          .textAlign(TextAlign.End);
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([SettingsTheme.CHEVRON_COLOR]);
    }
    .width('100%')
    .height(SettingsTheme.ROW_HEIGHT)
    .padding({ left: SettingsTheme.ROW_PADDING_LEFT, right: SettingsTheme.ROW_PADDING_RIGHT })
    .onClick(() => {
      this.onTap();
    });
  }
}

/** A read-only label/value row used by the detail pages. */
@Component
export struct SettingsValueRow {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop subtitle: string = '';

  build() {
    Column({ space: 3 }) {
      Row({ space: 12 }) {
        Text(this.label)
          .fontSize(16)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .layoutWeight(1);
        Text(this.value.length > 0 ? this.value : '—')
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 210 })
          .textAlign(TextAlign.End);
      }
      .width('100%');
      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%');
      }
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsTheme.ROW_HEIGHT })
    .justifyContent(FlexAlign.Center)
    .padding({ left: SettingsTheme.ROW_PADDING_LEFT, right: SettingsTheme.ROW_PADDING_RIGHT, top: 10, bottom: 10 });
  }
}

/** A row whose whole body is a label plus supporting copy, e.g. a provider entry. */
@Component
export struct SettingsInfoRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop detail: string = '';

  build() {
    Column({ space: 3 }) {
      Row({ space: 12 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        if (this.detail.length > 0) {
          Text(this.detail)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1);
        }
      }
      .width('100%');
      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsTheme.ROW_HEIGHT })
    .justifyContent(FlexAlign.Center)
    .padding({ left: SettingsTheme.ROW_PADDING_LEFT, right: SettingsTheme.ROW_PADDING_RIGHT, top: 10, bottom: 10 });
  }
}

/** Section label above a grouped card; callers only mount it for titled sections. */
@Component
export struct SettingsSectionTitle {
  @Prop title: string = '';

  build() {
    Column() {
      if (this.title.length > 0) {
        Text(this.title)
          .fontSize(13)
          .fontColor(SettingsTheme.SECTION_TITLE_COLOR)
          .width('100%')
          .padding({ left: 20, right: 20 });
      }
    }
    .width('100%');
  }
}

export interface SettingsChoiceOption {
  /** Wire value the page writes when this option is picked. */
  id: string;
  label: string;
}

/** Editable switch row: title (+ optional subtitle) on the left, native switch on the right. */
@Component
export struct SettingsToggleRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop checked: boolean = false;
  @Prop rowEnabled: boolean = true;
  onChange: (next: boolean) => void = (_next: boolean): void => {};

  build() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(this.rowEnabled ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_TERTIARY)
          .maxLines(2)
          .width('100%');
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .maxLines(3)
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .selectedColor(IosTheme.PRIMARY)
        .enabled(this.rowEnabled)
        .onChange((isOn: boolean) => {
          this.onChange(isOn);
        });
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsTheme.ROW_HEIGHT })
    .padding({ left: SettingsTheme.ROW_PADDING_LEFT, right: SettingsTheme.ROW_PADDING_RIGHT, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center);
  }
}

/** Editable pick-one row: current label on the right, the whole row opens a menu of options. */
@Component
export struct SettingsChoiceRow {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop valueLabel: string = '';
  @Prop options: SettingsChoiceOption[] = [];
  @Prop rowEnabled: boolean = true;
  onSelect: (id: string) => void = (_id: string): void => {};

  private buildOptionsMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    for (let i: number = 0; i < this.options.length; i++) {
      const option: SettingsChoiceOption = this.options[i];
      items.push({
        value: `${option.label === this.valueLabel ? '✓ ' : ''}${option.label}`,
        action: (): void => {
          this.onSelect(option.id);
        },
      });
    }
    return items;
  }

  build() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(this.rowEnabled ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_TERTIARY)
          .maxLines(2)
          .width('100%');
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .maxLines(3)
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text(this.valueLabel.length > 0 ? this.valueLabel : '—')
        .fontSize(14)
        .fontColor(this.rowEnabled ? IosTheme.FOREGROUND_MUTED : IosTheme.FOREGROUND_TERTIARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 180 })
        .textAlign(TextAlign.End);
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(11)
        .fontColor([SettingsTheme.CHEVRON_COLOR]);
    }
    .width('100%')
    .constraintSize({ minHeight: SettingsTheme.ROW_HEIGHT })
    .padding({ left: SettingsTheme.ROW_PADDING_LEFT, right: SettingsTheme.ROW_PADDING_RIGHT, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .enabled(this.rowEnabled)
    .bindMenu(this.buildOptionsMenu());
  }
}

/** A whole-row action, e.g. "Refresh providers"; shows a spinner while the action runs. */
@Component
export struct SettingsActionRow {
  @Prop title: string = '';
  @Prop busy: boolean = false;
  @Prop rowEnabled: boolean = true;
  onTap: () => void = (): void => {};

  build() {
    Row({ space: 8 }) {
      if (this.busy) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(IosTheme.PRIMARY);
      }
      Text(this.title)
        .fontSize(16)
        .fontColor(this.rowEnabled && !this.busy ? IosTheme.PRIMARY : IosTheme.FOREGROUND_TERTIARY);
    }
    .width('100%')
    .height(SettingsTheme.ROW_HEIGHT)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .enabled(this.rowEnabled && !this.busy)
    .onClick(() => {
      if (this.rowEnabled && !this.busy) {
        this.onTap();
      }
    });
  }
}
