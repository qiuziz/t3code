import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';

/** One row in the composer command/skill popover (iOS ComposerCommandPopover parity). */
export interface ComposerSlashItem {
  id: string;
  /** 'command' inserts "/name "; 'skill' inserts "$name ". */
  kind: string;
  name: string;
  label: string;
  description: string;
  sourceKind?: string;
}

/** Commands first, then skills — keeps /cmd rows visible above long skill catalogs. */
export function orderSlashItems(items: ComposerSlashItem[]): ComposerSlashItem[] {
  const commands: ComposerSlashItem[] = [];
  const skills: ComposerSlashItem[] = [];
  for (let i: number = 0; i < items.length; i++) {
    const item: ComposerSlashItem = items[i];
    if (item.kind === 'command') {
      commands.push(item);
    } else {
      skills.push(item);
    }
  }
  return commands.concat(skills);
}

/**
 * iOS ComposerCommandPopover: Glass float above the composer.
 * - max height ≈180, radius 16
 * - no "Skills & commands" title, no Done, no independent filter field
 * - existing threads may include skills in the command (/) menu; $ stays skills-only
 * - row: icon + label + description
 */
@Component
export struct ComposerSlashSheet {
  @Prop items: ComposerSlashItem[] = [];
  /** 'command' when draft starts with /; 'skill' when draft starts with $. */
  @Prop mode: string = 'command';
  @Prop showSkillsInSlashMenu: boolean = false;
  /** Full draft text; used only to narrow rows by the query after / or $. */
  @Prop draftText: string = '';

  onSelect: (item: ComposerSlashItem) => void = (_item: ComposerSlashItem): void => {};

  private groupLabel(): string {
    return this.mode === 'skill' ? 'Skills' : 'Commands';
  }

  private queryNeedle(): string {
    let raw: string = this.draftText;
    if (raw.startsWith('/') || raw.startsWith('$')) {
      raw = raw.substring(1);
    }
    // Stop at first whitespace — only the token after the trigger filters.
    const space: number = raw.indexOf(' ');
    if (space >= 0) {
      raw = raw.substring(0, space);
    }
    return raw.toLowerCase();
  }

  private visibleItems(): ComposerSlashItem[] {
    const ordered: ComposerSlashItem[] = orderSlashItems(this.items);
    const wantSkill: boolean = this.mode === 'skill';
    const needle: string = this.queryNeedle();
    const out: ComposerSlashItem[] = [];
    for (let i: number = 0; i < ordered.length; i++) {
      const item: ComposerSlashItem = ordered[i];
      const isCommand: boolean = item.kind === 'command';
      if (wantSkill && isCommand) {
        continue;
      }
      if (!wantSkill && !isCommand && !this.showSkillsInSlashMenu) {
        continue;
      }
      const skillNeedle: string = !wantSkill && !isCommand && (needle === 'skill' || needle.startsWith('skill:'))
        ? (needle === 'skill' ? '' : needle.substring('skill:'.length))
        : needle;
      if (skillNeedle.length > 0) {
        const hay: string = `${item.label} ${item.name} ${item.description}`.toLowerCase();
        if (hay.indexOf(skillNeedle) < 0) {
          continue;
        }
      }
      out.push(item);
    }
    return out;
  }

  private emptyText(): string {
    if (this.items.length === 0) {
      return this.mode === 'skill' ? 'No skills found.' : 'No matching commands.';
    }
    return this.mode === 'skill' ? 'No skills found.' : 'No matching commands.';
  }

  private rowIcon(item: ComposerSlashItem): Resource {
    if (item.kind === 'command') {
      return $r('sys.symbol.code_slash');
    }
    if (item.sourceKind === 'system') {
      return $r('sys.symbol.gearshape');
    }
    if (item.sourceKind === 'personal') {
      return $r('sys.symbol.person_crop_circle_fill');
    }
    return $r('sys.symbol.folder');
  }

  @Builder
  ItemRow(item: ComposerSlashItem, isLast: boolean) {
    Row({ space: 10 }) {
      SymbolGlyph(this.rowIcon(item))
        .fontSize(14)
        .fontColor([IosTheme.FOREGROUND_MUTED])
        .width(16)
        .height(16);

      if (this.mode === 'command' && item.kind === 'skill') {
        Text() {
          Span('skill:')
            .fontColor(IosTheme.FOREGROUND_MUTED);
          Span(item.name)
            .fontColor(IosTheme.FOREGROUND);
        }
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(0);
      } else {
        Text(item.label)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(0);
      }

      if (item.description.length > 0) {
        Text(item.description)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .border({
      width: { bottom: isLast ? 0 : 0.5 },
      color: IosTheme.BORDER_SUBTLE,
    })
    .onClick(() => {
      this.onSelect(item);
    });
  }

  build() {
    Column() {
      Text(this.groupLabel().toUpperCase())
        .fontSize(10)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .letterSpacing(0.8)
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 4 });

      if (this.visibleItems().length === 0) {
        Text(this.emptyText())
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .width('100%')
          .padding({ left: 14, right: 14, top: 8, bottom: 12 });
      } else {
        List({ space: 0 }) {
          ForEach(this.visibleItems(), (item: ComposerSlashItem, index: number) => {
            ListItem() {
              this.ItemRow(item, index === this.visibleItems().length - 1);
            };
          }, (item: ComposerSlashItem): string => item.id);
        }
        .width('100%')
        .constraintSize({ maxHeight: 180 })
        .scrollBar(BarState.Off);
      }
    }
    .width('100%')
    .borderRadius(16)
    .clip(true)
    .backgroundColor(ComposerTokens.GLASS_SURFACE)
    .backdropBlur(20)
    .border({ width: 0.5, color: ComposerTokens.BORDER })
    .shadow({
      radius: 18,
      color: ComposerTokens.SHADOW,
      offsetX: 0,
      offsetY: 6,
    });
  }
}

/** Build the insertion text for a slash-panel row. */
export function slashInsertionText(item: ComposerSlashItem): string {
  if (item.kind === 'skill') {
    return `$${item.name} `;
  }
  return `/${item.name} `;
}

/** Slash skill selection only replaces the leading slash token, not the rest of the draft. */
export function insertLeadingSlashSkill(draft: string, insertion: string): string {
  const tail: string = draft.replace(/^\/[^\s]*/, '');
  return insertion + tail.replace(/^[ \t]+/, '');
}

/** Infer popover mode from the live draft. */
export function slashPopoverMode(draft: string): string {
  if (draft.startsWith('$')) {
    return 'skill';
  }
  return 'command';
}

/** Whether the draft should show the popover (leading / or $). */
export function shouldShowSlashPopover(draft: string): boolean {
  return draft.startsWith('/') || draft.startsWith('$');
}
