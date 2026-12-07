import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

/**
 * The workspace row above the draft composer, matching the iOS client's
 * `workspaceControls`: Current checkout / New worktree toggles in place, and the
 * branch chip (with its chevron) opens the branch sheet. It stays a plain inline
 * row — no card — so the composer remains the loudest surface on screen.
 */
@Component
export struct DraftWorkspaceBar {
  @Prop workspaceLabel: string = 'Current checkout';
  @Prop branchLabel: string = '';
  @Prop branchLoading: boolean = false;
  @Prop switching: boolean = false;
  @Prop disabled: boolean = false;
  /** The parent can turn a worktree mode into a launch; until wired, the label stays static. */
  @Prop modeToggleEnabled: boolean = true;

  onToggleMode: () => void = (): void => {};
  onOpenBranchPicker: () => void = (): void => {};

  @Builder
  private WorkspaceChip() {
    Row({ space: 6 }) {
      NativeIcon({ name: NativeIcons.FOLDER, glyphSize: 15, color: IosTheme.FOREGROUND_MUTED });
      Text(this.workspaceLabel)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .height(30)
    .padding({ left: 8, right: 8 })
    .borderRadius(15)
    .alignItems(VerticalAlign.Center)
    .opacity(this.disabled ? 0.45 : 1)
    .onClick(() => {
      if (!this.disabled && this.modeToggleEnabled) {
        this.onToggleMode();
      }
    });
  }

  @Builder
  private BranchChip() {
    Row({ space: 6 }) {
      if (this.switching || this.branchLoading) {
        LoadingProgress()
          .width(13)
          .height(13)
          .color(IosTheme.FOREGROUND_MUTED);
      } else {
        NativeIcon({ name: NativeIcons.BRANCH, glyphSize: 15, color: IosTheme.FOREGROUND_MUTED });
      }
      Text(this.branchLoading && !this.switching ? 'Loading branches…' : this.branchLabel)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      NativeIcon({ name: NativeIcons.CHEVRON_RIGHT, glyphSize: 10, color: IosTheme.FOREGROUND_MUTED });
    }
    .height(30)
    .padding({ left: 8, right: 6 })
    .borderRadius(15)
    .alignItems(VerticalAlign.Center)
    .constraintSize({ maxWidth: '62%' })
    .opacity(this.disabled ? 0.45 : 1)
    .onClick(() => {
      if (!this.disabled) {
        this.onOpenBranchPicker();
      }
    });
  }

  build() {
    Row({ space: 2 }) {
      this.WorkspaceChip();
      this.BranchChip();
    }
    .width('100%')
    .height(34)
    .padding({ left: 18, right: 18 })
    .alignItems(VerticalAlign.Center);
  }
}
