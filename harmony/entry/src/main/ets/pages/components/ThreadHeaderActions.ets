import { formatErrorMessage } from '../../model/ViewModels';
import {
  THREAD_HEADER_GIT_ACTION_COMMIT,
  THREAD_HEADER_GIT_ACTION_COMMIT_PUSH,
  THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR,
  THREAD_HEADER_GIT_ACTION_CREATE_PR,
  THREAD_HEADER_GIT_ACTION_INIT,
  THREAD_HEADER_GIT_ACTION_PUSH,
  ThreadHeaderGitMenuState,
  ThreadHeaderGitStatus,
  ThreadHeaderStore,
  compactThreadHeaderBranch,
  resolveThreadHeaderGitMenuState,
  threadHeaderGitSummary,
} from '../../state/ThreadHeaderStore';
import {
  ThreadHeaderGitSheet,
  ThreadHeaderGitSheetConfirm,
} from './ThreadHeaderGitSheet';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

/**
 * The thread top bar's trailing controls, matching iOS `ThreadHeader` / `ThreadGitControls`:
 * terminal, Git controls, files. Terminal and files are the harmony-native actions; Git
 * controls is a menu backed by the real `subscribeVcsStatus` stream.
 *
 * The Git menu mirrors the iOS gates (`packages/client-runtime/src/state/gitActions.ts`):
 * every write entry opens the sheet, and the sheet only runs the action after the user
 * taps its confirm button. Nothing here writes Git on its own.
 *
 * iOS's terminal menu (project scripts, terminal sessions, open new terminal) is not built:
 * Harmony's single-PTY terminal has no initial-input, session-id, or new-terminal plumbing.
 * The optional `onOpenTerminalMenu` hook lets the caller add it later.
 */
@Component
export struct ThreadHeaderActions {
  /** The thread's workspace root; empty means the VCS stream is not started. */
  @Prop @Watch('onWorkspaceChanged') workspaceRoot: string = '';
  @Prop @Watch('onWorkspaceChanged') connectionEpoch: number = 0;
  /** The branch the thread shell last reported, used until the live status arrives. */
  @Prop branchLabel: string = '';
  @Prop canOpenFiles: boolean = false;
  @Prop filesVisible: boolean = false;
  @Prop canOpenTerminal: boolean = false;
  @Prop canOpenReview: boolean = false;
  /** The thread the Git actions belong to; the server links a created PR to it. */
  @Prop threadId: string = '';
  /** The project the thread belongs to. */
  @Prop projectId: string = '';
  /** True once the caller wires `onOpenTerminalMenu`; the terminal button opens that menu. */
  @Prop hasTerminalMenu: boolean = false;

  /** Not @Prop: a class instance passed at construction; the props drive reloads. */
  headerStore: ThreadHeaderStore | null = null;
  resolveHeaderStore: () => ThreadHeaderStore | null = (): ThreadHeaderStore | null => this.headerStore;

  onOpenFiles: () => void = (): void => {};
  onOpenTerminal: () => void = (): void => {};
  onOpenReview: () => void = (): void => {};
  /** Optional terminal menu hook; the component compiles and works without it. */
  onOpenTerminalMenu: () => void = (): void => {};
  /** Optional hook to open the change request the server reported. */
  onOpenPullRequest: (url: string) => void = (_url: string): void => {};

  @State gitStatus: ThreadHeaderGitStatus | null = null;
  @State gitError: string = '';
  @State pullError: string = '';
  @State pullInFlight: boolean = false;
  @State actionInFlight: boolean = false;
  @State actionError: string = '';
  @State progressLabel: string = '';
  @State refreshing: boolean = false;
  @State sheetVisible: boolean = false;
  @State sheetOpenNonce: number = 0;
  @State sheetMode: string = 'form';
  @State sheetAction: string = THREAD_HEADER_GIT_ACTION_COMMIT;
  private boundStore: ThreadHeaderStore | null = null;
  private boundWorkspaceRoot: string = '';

  aboutToAppear(): void {
    this.bindHeaderStore();
  }

  aboutToDisappear(): void {
    const store: ThreadHeaderStore | null = this.boundStore;
    this.boundStore = null;
    if (store !== null) {
      store.unwatch();
    }
  }

  onWorkspaceChanged(): void {
    this.bindHeaderStore();
  }

  private bindHeaderStore(): void {
    const next: ThreadHeaderStore | null = this.resolveHeaderStore();
    if (this.workspaceRoot !== this.boundWorkspaceRoot) {
      this.boundWorkspaceRoot = this.workspaceRoot;
      this.pullError = '';
      this.sheetVisible = false;
    }
    if (next !== this.boundStore) {
      if (this.boundStore !== null) {
        this.boundStore.unwatch();
      }
      this.boundStore = next;
      this.pullInFlight = false;
      this.pullError = '';
      this.actionInFlight = false;
      this.actionError = '';
      if (next !== null) {
        const watchedStore: ThreadHeaderStore = next;
        watchedStore.setOnChange((): void => {
          if (this.boundStore !== watchedStore) {
            return;
          }
          const nextStatus: ThreadHeaderGitStatus | null = watchedStore.status();
          this.gitStatus = nextStatus;
          if (nextStatus !== null && !this.pullInFlight) {
            this.pullError = '';
          }
          this.gitError = watchedStore.error();
          this.progressLabel = watchedStore.progressLabel();
          this.actionInFlight = watchedStore.isBusy();
        });
      }
    }
    const active: ThreadHeaderStore | null = this.boundStore;
    if (active !== null) {
      active.watch(this.workspaceRoot);
      this.gitStatus = active.status();
      this.gitError = active.error();
      this.progressLabel = active.progressLabel();
      this.actionInFlight = active.isBusy();
    } else {
      this.sheetVisible = false;
      this.gitStatus = null;
      this.gitError = '';
      this.pullError = '';
      this.progressLabel = '';
      this.actionInFlight = false;
    }
  }

  private menuState(): ThreadHeaderGitMenuState {
    return resolveThreadHeaderGitMenuState(this.gitStatus, this.actionInFlight);
  }

  private branchMenuLabel(): string {
    const status: ThreadHeaderGitStatus | null = this.gitStatus;
    const branch: string = status !== null && status.branch.length > 0 ? status.branch : this.branchLabel;
    if (branch.trim().length === 0) {
      return 'Detached HEAD';
    }
    return compactThreadHeaderBranch(branch);
  }

  private gitSummaryText(): string {
    if (this.pullError.length > 0) {
      return this.pullError;
    }
    if (this.gitError.length > 0) {
      return this.gitError;
    }
    return threadHeaderGitSummary(this.gitStatus);
  }

  private activeStore(): ThreadHeaderStore | null {
    return this.boundStore ?? this.resolveHeaderStore();
  }

  private runPull(): void {
    const store: ThreadHeaderStore | null = this.activeStore();
    if (store === null || this.pullInFlight) {
      return;
    }
    this.pullInFlight = true;
    this.pullError = '';
    store.pull()
      .then((): void => {
        if (this.boundStore === store) {
          this.pullInFlight = false;
        }
      })
      .catch((caught: Object): void => {
        if (this.boundStore === store) {
          this.pullInFlight = false;
          this.pullError = formatErrorMessage(caught);
        }
      });
  }

  private runRefreshStatus(): void {
    const store: ThreadHeaderStore | null = this.activeStore();
    if (store === null || this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.actionError = '';
    store.refreshStatus()
      .then((): void => {
        this.refreshing = false;
      })
      .catch((caught: Object): void => {
        this.refreshing = false;
        this.actionError = formatErrorMessage(caught);
      });
  }

  /** Runs what the sheet confirmed: a stacked Git action, or the repository initialization. */
  private runConfirmedAction(input: ThreadHeaderGitSheetConfirm): void {
    const store: ThreadHeaderStore | null = this.activeStore();
    if (store === null || this.actionInFlight || this.gitStatus === null) {
      return;
    }
    this.actionError = '';
    if (input.action === THREAD_HEADER_GIT_ACTION_INIT) {
      store.initRepo()
        .then((): void => {
          this.sheetVisible = false;
        })
        .catch((caught: Object): void => {
          this.actionError = formatErrorMessage(caught);
        });
      return;
    }
    store.runStackedAction({
      action: input.action,
      commitMessage: input.commitMessage,
      featureBranch: input.featureBranch,
      threadId: this.threadId,
      projectId: this.projectId,
    })
      .then((): void => {
        this.actionError = '';
        this.sheetVisible = false;
      })
      .catch((caught: Object): void => {
        this.actionError = formatErrorMessage(caught);
      });
  }

  private openActionSheet(action: string): void {
    this.sheetMode = 'form';
    this.sheetAction = action;
    this.actionError = '';
    this.sheetOpenNonce += 1;
    this.sheetVisible = true;
  }

  private openOverviewSheet(): void {
    this.sheetMode = 'overview';
    this.actionError = '';
    this.sheetOpenNonce += 1;
    this.sheetVisible = true;
  }

  @Builder
  GitMenu() {
    Menu() {
      MenuItem({ content: this.branchMenuLabel(), labelInfo: this.gitSummaryText() })
        .enabled(false);
      MenuItem({ content: 'Commit' })
        .enabled(this.menuState().canCommit)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_COMMIT);
        });
      MenuItem({ content: 'Commit & push' })
        .enabled(this.menuState().canCommitPush)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_COMMIT_PUSH);
        });
      MenuItem({ content: 'Commit, push & create PR' })
        .enabled(this.menuState().canCommitPushCreatePr)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_COMMIT_PUSH_PR);
        });
      MenuItem({ content: 'Push' })
        .enabled(this.menuState().canPush)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_PUSH);
        });
      MenuItem({ content: 'Create PR' })
        .enabled(this.menuState().canCreatePr)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_CREATE_PR);
        });
      MenuItem({ content: 'Pull' })
        .enabled(this.menuState().canPull)
        .onClick((): void => {
          this.runPull();
        });
      MenuItem({ content: 'Init Git' })
        .enabled(this.menuState().canInitRepo)
        .onClick((): void => {
          this.openActionSheet(THREAD_HEADER_GIT_ACTION_INIT);
        });
      MenuItem({ content: 'Review changes' })
        .enabled(this.canOpenReview)
        .onClick((): void => {
          this.onOpenReview();
        });
      MenuItem({ content: 'Git details' })
        .onClick((): void => {
          this.openOverviewSheet();
        });
      MenuItem({ content: 'Refresh status' })
        .enabled(!this.refreshing)
        .onClick((): void => {
          this.runRefreshStatus();
        });
    }
  }

  @Builder
  GitSheetBuilder() {
    ThreadHeaderGitSheet({
      mode: this.sheetMode,
      action: this.sheetAction,
      status: this.gitStatus,
      busy: this.actionInFlight,
      error: this.actionError.length > 0 ? this.actionError : this.gitError,
      progressLabel: this.progressLabel,
      refreshing: this.refreshing,
      nextActionLabel: this.menuState().quickActionLabel,
      nextActionHint: this.menuState().quickActionHint,
      openNonce: this.sheetOpenNonce,
      onConfirm: (input: ThreadHeaderGitSheetConfirm): void => {
        this.runConfirmedAction(input);
      },
      onRefresh: (): void => {
        this.runRefreshStatus();
      },
      onOpenPullRequest: (url: string): void => {
        this.onOpenPullRequest(url);
      },
      onClose: (): void => {
        this.sheetVisible = false;
      },
    });
  }

  build() {
    Row({ space: 8 }) {
      if (this.canOpenTerminal) {
        Row() {
          SymbolGlyph($r('sys.symbol.code_square'))
            .fontSize(18)
            .fontColor([IosTheme.FOREGROUND]);
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Terminal')
        .onClick((): void => {
          if (this.hasTerminalMenu) {
            this.onOpenTerminalMenu();
            return;
          }
          this.onOpenTerminal();
        });
      }

      Row() {
        NativeIcon({ name: NativeIcons.BRANCH, glyphSize: 18, color: IosTheme.FOREGROUND });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Git controls')
      .bindMenu(this.GitMenu);

      Row() {
        NativeIcon({
          name: NativeIcons.FOLDER,
          glyphSize: 18,
          color: !this.canOpenFiles
            ? IosTheme.FOREGROUND_MUTED
            : (this.filesVisible ? IosTheme.PRIMARY : IosTheme.FOREGROUND),
        });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .opacity(this.canOpenFiles ? 1 : 0.55)
      .accessibilityText('Files')
      .onClick((): void => {
        if (!this.canOpenFiles) {
          return;
        }
        this.onOpenFiles();
      });
    }
    .bindSheet($$this.sheetVisible, this.GitSheetBuilder(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.sheetVisible = false;
      },
    });
  }
}
