import {
  THREAD_HEADER_GIT_ACTION_COMMIT,
  THREAD_HEADER_GIT_ACTION_COMMIT_PUSH,
  THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR,
  THREAD_HEADER_GIT_ACTION_CREATE_PR,
  THREAD_HEADER_GIT_ACTION_INIT,
  THREAD_HEADER_GIT_ACTION_PUSH,
  ThreadHeaderGitStatus,
  threadHeaderGitActionAllowsFeatureBranch,
  threadHeaderGitActionNeedsDefaultBranchConfirm,
} from '../../state/ThreadHeaderStore';
import { ComposerTokens } from './ComposerSurface';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

/**
 * The thread top bar's Git sheets: the form a write action runs through and the read-only
 * "More" overview. Mirrors apps/mobile `GitCommitSheet` / `GitConfirmSheet` /
 * `GitOverviewSheet`.
 *
 * Safety: the sheet never writes Git by itself. It collects the commit message and the
 * feature-branch choice and hands them back through `onConfirm`; the caller runs the action.
 */

/** What the form sheet hands back when the user confirms. */
export interface ThreadHeaderGitSheetConfirm {
  action: string;
  commitMessage: string;
  featureBranch: boolean;
}

/** One row of the overview sheet. */
export interface ThreadHeaderGitOverviewRow {
  label: string;
  value: string;
}

/** The form sheet's title for one stacked action. */
export function threadHeaderGitActionTitle(action: string): string {
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT) {
    return 'Commit changes';
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH) {
    return 'Commit & push';
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR) {
    return 'Commit, push & create PR';
  }
  if (action === THREAD_HEADER_GIT_ACTION_PUSH) {
    return 'Push';
  }
  if (action === THREAD_HEADER_GIT_ACTION_CREATE_PR) {
    return 'Create PR';
  }
  if (action === THREAD_HEADER_GIT_ACTION_INIT) {
    return 'Init Git';
  }
  return 'Git action';
}

/** The label of the button that runs the action. */
export function threadHeaderGitActionConfirmLabel(action: string, branch: string): string {
  const name: string = branch.length > 0 ? branch : 'this branch';
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT) {
    return 'Commit changes';
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH) {
    return `Commit & push to ${name}`;
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR) {
    return 'Commit, push & create PR';
  }
  if (action === THREAD_HEADER_GIT_ACTION_PUSH) {
    return `Push to ${name}`;
  }
  if (action === THREAD_HEADER_GIT_ACTION_CREATE_PR) {
    return 'Push & create PR';
  }
  if (action === THREAD_HEADER_GIT_ACTION_INIT) {
    return 'Init Git';
  }
  return 'Run';
}

/**
 * The warning the default branch needs, mirroring iOS `resolveDefaultBranchActionDialogCopy`.
 * It is empty for the actions that do not write to the branch.
 */
export function threadHeaderGitDefaultBranchWarning(action: string, branch: string): string {
  const name: string = branch.length > 0 ? branch : 'this branch';
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH) {
    return `This action will commit and push changes on "${name}". You can continue on this branch or create a feature branch and run the same action there.`;
  }
  if (action === THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR) {
    return `This action will commit, push, and create a PR on "${name}". You can continue on this branch or create a feature branch and run the same action there.`;
  }
  if (action === THREAD_HEADER_GIT_ACTION_PUSH) {
    return `This action will push local commits on "${name}". You can continue on this branch or create a feature branch and run the same action there.`;
  }
  if (action === THREAD_HEADER_GIT_ACTION_CREATE_PR) {
    return `This action will push local commits and create a PR on "${name}". You can continue on this branch or create a feature branch and run the same action there.`;
  }
  return '';
}

/** The sheet's rows for the read-only overview. */
export function threadHeaderGitOverviewRows(
  status: ThreadHeaderGitStatus | null,
): ThreadHeaderGitOverviewRow[] {
  const rows: ThreadHeaderGitOverviewRow[] = [];
  if (status === null) {
    return rows;
  }
  rows.push({
    label: 'Branch',
    value: status.branch.length > 0 ? status.branch : 'Detached HEAD',
  });
  if (status.isDefaultBranch) {
    rows.push({ label: 'Default branch', value: 'Yes' });
  }
  rows.push({
    label: 'Upstream',
    value: status.hasUpstream ? 'Tracked' : 'No upstream',
  });
  rows.push({
    label: 'Changed files',
    value: status.hasWorkingTreeChanges
      ? `${status.changedFileCount} changed (+${status.insertions} −${status.deletions})`
      : '0 changed',
  });
  rows.push({
    label: 'Ahead / behind',
    value: `${status.aheadCount} ahead · ${status.behindCount} behind`,
  });
  if (status.prNumber > 0) {
    rows.push({
      label: 'Pull request',
      value: `#${status.prNumber} ${status.prTitle}`.trim(),
    });
    rows.push({ label: 'PR state', value: status.prState });
  } else {
    rows.push({ label: 'Pull request', value: 'None' });
  }
  return rows;
}

@Component
export struct ThreadHeaderGitSheet {
  /** 'form' runs a write action; 'overview' only shows the checkout's state. */
  @Prop mode: string = 'form';
  /** The stacked action the form runs. */
  @Prop action: string = THREAD_HEADER_GIT_ACTION_COMMIT;
  @Prop status: ThreadHeaderGitStatus | null = null;
  @Prop busy: boolean = false;
  @Prop error: string = '';
  @Prop progressLabel: string = '';
  @Prop refreshing: boolean = false;
  /** What the primary Git entry would run, shown by the overview. */
  @Prop nextActionLabel: string = '';
  @Prop nextActionHint: string = '';
  @Prop @Watch('onSheetResetChanged') openNonce: number = 0;

  onConfirm: (input: ThreadHeaderGitSheetConfirm) => void = (_input: ThreadHeaderGitSheetConfirm): void => {};
  onRefresh: () => void = (): void => {};
  onOpenPullRequest: (url: string) => void = (_url: string): void => {};
  onClose: () => void = (): void => {};

  @State commitMessage: string = '';
  @State featureBranch: boolean = false;
  private readonly commitController: TextAreaController = new TextAreaController();

  aboutToAppear(): void {
    this.resetFormState();
  }

  onSheetResetChanged(): void {
    this.resetFormState();
  }

  private resetFormState(): void {
    this.commitMessage = '';
    this.featureBranch = false;
  }

  private branchName(): string {
    const status: ThreadHeaderGitStatus | null = this.status;
    return status !== null ? status.branch : '';
  }

  private isDefaultBranch(): boolean {
    const status: ThreadHeaderGitStatus | null = this.status;
    return status !== null && status.isDefaultBranch;
  }

  private showsFeatureBranchToggle(): boolean {
    return this.isDefaultBranch() && threadHeaderGitActionAllowsFeatureBranch(this.action);
  }

  private isInitAction(): boolean {
    return this.action === THREAD_HEADER_GIT_ACTION_INIT;
  }

  private warningText(): string {
    if (this.isInitAction()) {
      return 'This will create a Git repository in this folder and make it the workspace root.';
    }
    if (!this.isDefaultBranch()) {
      return '';
    }
    if (!threadHeaderGitActionNeedsDefaultBranchConfirm(this.action, true)) {
      return `You are on the default branch "${this.branchName()}".`;
    }
    return threadHeaderGitDefaultBranchWarning(this.action, this.branchName());
  }

  private confirmLabel(): string {
    return threadHeaderGitActionConfirmLabel(this.action, this.branchName());
  }

  private overviewRows(): ThreadHeaderGitOverviewRow[] {
    return threadHeaderGitOverviewRows(this.status);
  }

  private pullRequestUrl(): string {
    const status: ThreadHeaderGitStatus | null = this.status;
    if (status === null || status.prNumber <= 0) {
      return '';
    }
    return status.prUrl;
  }

  private confirm(): void {
    if (this.busy || this.status === null) {
      return;
    }
    const input: ThreadHeaderGitSheetConfirm = {
      action: this.action,
      commitMessage: this.commitMessage.trim(),
      featureBranch: this.showsFeatureBranchToggle() && this.featureBranch,
    };
    this.onConfirm(input);
  }

  @Builder
  private Header(title: string) {
    Row({ space: 8 }) {
      Text(title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1);
      Row() {
        NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 14, color: IosTheme.FOREGROUND });
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Close')
      .onClick(() => {
        this.onClose();
      });
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 8 });
  }

  @Builder
  private StatusBanner() {
    if (this.error.length > 0) {
      Row({ space: 8 }) {
        Text(this.error)
          .fontSize(12)
          .fontColor(IosTheme.DANGER_FG)
          .maxLines(4)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .margin({ left: 16, right: 16, bottom: 8 })
      .borderRadius(14)
      .backgroundColor(IosTheme.DANGER_BG);
    } else if (this.progressLabel.length > 0) {
      Row({ space: 8 }) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(IosTheme.FOREGROUND_MUTED);
        Text(this.progressLabel)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .margin({ left: 16, right: 16, bottom: 8 })
      .borderRadius(14)
      .backgroundColor(IosTheme.SUBTLE_BG);
    }
  }

  @Builder
  private CommitMessageField() {
    Column({ space: 2 }) {
      Text('Commit message')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND);
      TextArea({
        placeholder: 'Describe your changes…',
        text: $$this.commitMessage,
        controller: this.commitController,
      })
        .width('100%')
        .height(88)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .backgroundColor(Color.Transparent)
        .padding({ left: 4, right: 4, top: 6, bottom: 6 })
        .onChange((value: string) => {
          this.commitMessage = value;
        });
      Text('Leave empty to generate a message automatically.')
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(14)
    .backgroundColor(ComposerTokens.GROUPED_CARD_BG);
  }

  @Builder
  private FeatureBranchToggle() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text('Create feature branch')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND);
        Text('Commit on a new branch instead of the default branch.')
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
      Toggle({ type: ToggleType.Switch, isOn: this.featureBranch })
        .selectedColor(IosTheme.PRIMARY)
        .onChange((isOn: boolean) => {
          this.featureBranch = isOn;
        });
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 14, right: 14, top: 6, bottom: 6 })
    .borderRadius(14)
    .backgroundColor(ComposerTokens.GROUPED_CARD_BG);
  }

  @Builder
  private FormBody() {
    Column({ space: 14 }) {
      if (this.status === null) {
        Row({ space: 8 }) {
          Text('Waiting for Git status…')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(IosTheme.SUBTLE_BG);
      }

      if (this.warningText().length > 0) {
        Row({ space: 8 }) {
          Text(this.warningText())
            .fontSize(12)
            .fontColor(IosTheme.WARNING_FG)
            .layoutWeight(1);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(IosTheme.WARNING_BG);
      }

      if (threadHeaderGitActionAllowsFeatureBranch(this.action)) {
        this.CommitMessageField();
      }

      if (this.showsFeatureBranchToggle()) {
        this.FeatureBranchToggle();
      }

      this.StatusBanner();
    }
    .width('100%');
  }

  @Builder
  private OverviewBody() {
    Column({ space: 12 }) {
      Column({ space: 0 }) {
        ForEach(
          this.overviewRows(),
          (row: ThreadHeaderGitOverviewRow) => {
            Row({ space: 12 }) {
              Text(row.label)
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width(120);
              Text(row.value)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND)
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            .width('100%')
            .constraintSize({ minHeight: 40 })
            .padding({ left: 14, right: 14, top: 6, bottom: 6 });

            Divider()
              .strokeWidth('1px')
              .color(IosTheme.BORDER_SUBTLE)
              .margin({ left: 14 });
          },
          (row: ThreadHeaderGitOverviewRow): string => `${row.label}:${row.value}`,
        );
      }
      .width('100%')
      .borderRadius(14)
      .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
      .clip(true);

      if (this.nextActionLabel.length > 0) {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('Next action')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED);
            Text(this.nextActionLabel)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND);
            if (this.nextActionHint.length > 0) {
              Text(this.nextActionHint)
                .fontSize(11)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(14)
        .backgroundColor(IosTheme.SUBTLE_BG);
      }

      if (this.pullRequestUrl().length > 0) {
        Button('Open pull request')
          .width('100%')
          .height(40)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .borderRadius(14)
          .onClick(() => {
            this.onOpenPullRequest(this.pullRequestUrl());
          });
      }

      this.StatusBanner();
    }
    .width('100%');
  }

  @Builder
  private FormFooter() {
    Row({ space: 8 }) {
      Button('Cancel')
        .layoutWeight(1)
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .borderRadius(14)
        .onClick(() => {
          this.onClose();
        });
      Button(this.confirmLabel())
        .layoutWeight(1)
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(IosTheme.PRIMARY)
        .fontColor(IosTheme.PRIMARY_FOREGROUND)
        .borderRadius(14)
        .enabled(!this.busy && this.status !== null)
        .onClick(() => {
          this.confirm();
        });
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 16 });
  }

  @Builder
  private OverviewFooter() {
    Row({ space: 8 }) {
      Button('Refresh status')
        .layoutWeight(1)
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(IosTheme.PRIMARY)
        .fontColor(IosTheme.PRIMARY_FOREGROUND)
        .borderRadius(14)
        .enabled(!this.refreshing && !this.busy)
        .onClick(() => {
          this.onRefresh();
        });
      Button('Close')
        .layoutWeight(1)
        .height(44)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .borderRadius(14)
        .onClick(() => {
          this.onClose();
        });
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 16 });
  }

  build() {
    Column() {
      if (this.mode === 'overview') {
        this.Header('Git details');
      } else {
        this.Header(threadHeaderGitActionTitle(this.action));
      }

      Scroll() {
        Column({ space: 12 }) {
          if (this.mode === 'overview') {
            this.OverviewBody();
          } else {
            this.FormBody();
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 });
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto);

      if (this.mode === 'overview') {
        this.OverviewFooter();
      } else {
        this.FormFooter();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ComposerTokens.SHEET_BG);
  }
}
