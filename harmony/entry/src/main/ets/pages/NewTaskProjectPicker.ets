import { ProjectCloneUpdate, ProjectSourceInput, ProjectSourceResult, projectSourceProblem } from './components/ProjectSourceModel';
import { ProjectSummary } from '../state/ThreadStore';
import { IosTheme } from './components/IosTheme';

export interface ProjectGroup {
  key: string;
  label: string;
  projects: ProjectSummary[];
}

/** The folder that holds a project; sibling projects share one group. */
function parentDirectory(path: string): string {
  const trimmed: string = path.replace(/\/+$/, '');
  const index: number = trimmed.lastIndexOf('/');
  if (index <= 0) {
    return '';
  }
  return trimmed.substring(0, index);
}

function groupLabel(parent: string): string {
  if (parent.length === 0) {
    return 'Project';
  }
  const segments: string[] = parent.split('/');
  const last: string = segments[segments.length - 1];
  return last.length > 0 ? last : 'Project';
}

/** Projects grouped by their parent folder, keeping the store's order inside a group. */
export function groupProjects(projects: ProjectSummary[]): ProjectGroup[] {
  const groups: ProjectGroup[] = [];
  for (let i: number = 0; i < projects.length; i++) {
    const project: ProjectSummary = projects[i];
    const parent: string = parentDirectory(project.workspaceRoot);
    const key: string = parent.length > 0 ? parent : 'root';
    let group: ProjectGroup | null = null;
    for (let j: number = 0; j < groups.length; j++) {
      if (groups[j].key === key) {
        group = groups[j];
        break;
      }
    }
    if (group === null) {
      const created: ProjectGroup = {
        key: key,
        label: groupLabel(parent),
        projects: [],
      };
      groups.push(created);
      group = created;
    }
    group.projects.push(project);
  }
  return groups;
}

/**
 * The project picker of the new-task flow. It only reports the pick; the
 * caller opens the draft with it.
 */
@Component
export struct NewTaskProjectPicker {
  @Prop projects: ProjectSummary[] = [];
  @Prop canAddProject: boolean = false;
  @Prop triageAvailable: boolean = false;
  @Prop triageTargetLabel: string = '';
  @Prop triageReviewKey: string = '';
  private capturedTriageKey: string = '';
  private triageReviewGeneration: number = 0;
  @State reviewTriage: boolean = false;
  @State reviewingTriageTarget: string = '';
  @State triageBusy: boolean = false;
  @State triageError: string = '';
  onPrepareTriage: (stillHere: () => boolean) => Promise<void> =
    async (_stillHere: () => boolean): Promise<void> => { throw new Error('Triage unavailable'); };

  @State sourceMode: string = '';
  @State sourcePath: string = '';
  @State sourceRepository: string = '';
  @State sourceError: string = '';
  @State sourceNotice: string = '';
  @State sourceSubmitting: boolean = false;
  private sourceMounted: boolean = false;
  private stopCloneWatch: (() => void) | null = null;

  observeClone: (id: string, onUpdate: (update: ProjectCloneUpdate) => void) => (() => void) =
    (_id: string, _onUpdate: (update: ProjectCloneUpdate) => void): (() => void) => (): void => {};

  onAddProject: (input: ProjectSourceInput) => Promise<ProjectSourceResult> =
    async (_input: ProjectSourceInput): Promise<ProjectSourceResult> => {
      throw new Error('Add Project is unavailable here.');
    };

  @State searchText: string = '';

  onSelectProject: (project: ProjectSummary) => void = (_project: ProjectSummary): void => {};
  onSelectNoProject: () => void = (): void => {};
  onDismiss: () => void = (): void => {};

  aboutToAppear(): void {
    this.sourceMounted = true;
  }

  aboutToDisappear(): void {
    this.sourceMounted = false;
    this.clearCloneWatch();
  }

  private clearCloneWatch(): void {
    if (this.stopCloneWatch !== null) this.stopCloneWatch();
    this.stopCloneWatch = null;
  }

  private updateCloneNotice(update: ProjectCloneUpdate): void {
    if (!this.sourceMounted) return;
    if (update.phase === 'running') {
      this.sourceNotice = update.percent >= 0
        ? 'Cloning on the Desktop: ' + update.percent + '%'
        : 'Cloning on the Desktop…';
    } else if (update.phase === 'done') {
      this.sourceNotice = 'Clone complete. The project will appear here when the Desktop list refreshes.';
    } else if (update.phase === 'failed' || update.phase === 'cancelled') {
      this.sourceNotice = 'Clone ' + update.phase + '. Check the Desktop for details before retrying.';
    } else {
      this.sourceNotice = 'Clone started on the Desktop. Current progress is unavailable here.';
    }
  }

  private formInput(): ProjectSourceInput {
    return { mode: this.sourceMode, path: this.sourcePath, remoteUrl: this.sourceRepository };
  }

  private openSource(): void {
    this.clearCloneWatch();
    this.sourceMode = 'existing';
    this.sourcePath = '';
    this.sourceRepository = '';
    this.sourceError = '';
    this.sourceNotice = '';
  }

  private async submitSource(): Promise<void> {
    if (!this.canAddProject || this.sourceSubmitting || this.sourceMode.length === 0) return;
    const input: ProjectSourceInput = this.formInput();
    const problem: string = projectSourceProblem(input);
    if (problem.length > 0) {
      this.sourceError = problem;
      return;
    }
    this.sourceSubmitting = true;
    this.sourceError = '';
    try {
      const result: ProjectSourceResult = await this.onAddProject(input);
      if (!this.sourceMounted) return;
      this.sourceMode = '';
      this.searchText = '';
      this.sourceNotice = result.cloneStarted
        ? 'Clone started on the Desktop. Check its progress there before opening a task.'
        : 'Project added. It will appear here when the Desktop list refreshes.';
      if (result.cloneStarted) {
        this.clearCloneWatch();
        this.stopCloneWatch = this.observeClone(result.projectId, (update: ProjectCloneUpdate): void => {
          this.updateCloneNotice(update);
        });
      }
    } catch (_caught) {
      if (this.sourceMounted) {
        // A remote error can include credentials or Git diagnostic text. Don't echo it.
        this.sourceError = 'The Desktop did not confirm this request. Check permissions and the destination on that Desktop before retrying.';
      }
    } finally {
      if (this.sourceMounted) this.sourceSubmitting = false;
    }
  }

  @Builder
  private ProjectSourcePane() {
    Scroll() {
      Column({ space: 12 }) {
        Text('Add a project on the connected Desktop')
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND).width('100%');
        Row({ space: 6 }) {
          Button('Open folder')
            .enabled(!this.sourceSubmitting && this.sourceMode !== 'existing')
            .onClick((): void => { this.sourceMode = 'existing'; this.sourceError = ''; });
          Button('New folder')
            .enabled(!this.sourceSubmitting && this.sourceMode !== 'create')
            .onClick((): void => { this.sourceMode = 'create'; this.sourceError = ''; });
          Button('Clone')
            .enabled(!this.sourceSubmitting && this.sourceMode !== 'clone')
            .onClick((): void => { this.sourceMode = 'clone'; this.sourceError = ''; });
        }.width('100%');
        if (this.sourceMode === 'clone') {
          TextInput({ placeholder: 'https://host/owner/repository.git', text: this.sourceRepository })
            .enabled(!this.sourceSubmitting)
            .onChange((value: string): void => { this.sourceRepository = value; this.sourceError = ''; });
        }
        TextInput({ placeholder: 'Absolute folder path on Desktop', text: this.sourcePath })
          .enabled(!this.sourceSubmitting)
          .onChange((value: string): void => { this.sourcePath = value; this.sourceError = ''; });
        Text(this.sourceMode === 'clone'
          ? 'The repository will be cloned into this folder on the connected Desktop.'
          : this.sourceMode === 'create'
            ? 'Create the folder on the Desktop if needed and add it as a T3 project.'
            : 'Add this existing Desktop folder without creating a folder.')
          .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
        if (this.sourceError.length > 0) {
          Text(this.sourceError).fontSize(13).fontColor(IosTheme.DANGER_FG).width('100%');
        }
        Button(this.sourceSubmitting ? 'Waiting for Desktop…'
          : this.sourceMode === 'clone' ? 'Start clone' : 'Add project')
          .enabled(this.canAddProject && !this.sourceSubmitting)
          .width('100%')
          .onClick((): void => { void this.submitSource(); });
      }
      .width('100%').alignItems(HorizontalAlign.Start).padding(16);
    }.width('100%').layoutWeight(1);
  }

  private filteredProjects(): ProjectSummary[] {
    const needle: string = this.searchText.trim().toLowerCase();
    if (needle.length === 0) {
      return this.projects;
    }
    const out: ProjectSummary[] = [];
    for (let i: number = 0; i < this.projects.length; i++) {
      const project: ProjectSummary = this.projects[i];
      const title: string = project.title.toLowerCase();
      const root: string = project.workspaceRoot.toLowerCase();
      if (title.indexOf(needle) >= 0 || root.indexOf(needle) >= 0) {
        out.push(project);
      }
    }
    return out;
  }

  private groups(): ProjectGroup[] {
    return groupProjects(this.filteredProjects());
  }

  @Builder
  private ProjectRow(project: ProjectSummary) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(project.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
        if (project.workspaceRoot.length > 0) {
          Text(project.workspaceRoot)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text('›')
        .fontSize(18)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width(16)
        .textAlign(TextAlign.End);
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor(IosTheme.CARD_BG)
    .onClick(() => {
      this.onSelectProject(project);
    });
  }

  private startTriageReview(): void {
    if (!this.triageAvailable) return;
    this.triageError = '';
    this.reviewingTriageTarget = this.triageTargetLabel;
    this.capturedTriageKey = this.triageReviewKey;
    this.triageReviewGeneration += 1;
    this.reviewTriage = true;
  }

  private async confirmTriage(): Promise<void> {
    if (!this.reviewTriage || this.triageBusy || !this.triageAvailable ||
      this.capturedTriageKey.length === 0 || this.capturedTriageKey !== this.triageReviewKey) return;
    const generation: number = this.triageReviewGeneration;
    this.triageBusy = true;
    this.triageError = '';
    try {
      await this.onPrepareTriage((): boolean => this.sourceMounted && this.reviewTriage &&
        this.triageAvailable && generation === this.triageReviewGeneration && this.capturedTriageKey === this.triageReviewKey);
    } catch (_caught) {
      if (this.sourceMounted && this.reviewTriage) {
        this.triageError = 'This Desktop did not confirm preparation. Check its connection and permissions before retrying.';
      }
    } finally {
      if (this.sourceMounted) this.triageBusy = false;
    }
  }

  @Builder
  private TriageReviewPane() {
    Column({ space: 14 }) {
      Text('Prepare T3 troubleshooting on ' + this.reviewingTriageTarget)
        .fontSize(17).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND).width('100%');
      Text('This can create a scratch project, write triage files, and clone T3 source on that Desktop. It opens an unsent draft. If you later send the draft, the agent can read local T3 logs and database information.')
        .fontSize(14).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
      if (this.triageError.length > 0) {
        Text(this.triageError).fontSize(13).fontColor(IosTheme.DANGER_FG).width('100%');
      }
      Button(this.triageBusy ? 'Preparing on Desktop…' : 'Prepare unsent draft')
        .enabled(!this.triageBusy && this.triageAvailable && this.capturedTriageKey === this.triageReviewKey)
        .width('100%')
        .onClick((): void => { void this.confirmTriage(); });
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16).layoutWeight(1);
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Text(this.reviewTriage ? 'Triage' : this.sourceMode.length > 0 ? 'Add project' : 'Select project')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Blank();
        if (!this.reviewTriage && this.sourceMode.length === 0 && this.canAddProject) {
          Button('Add project').onClick((): void => { this.openSource(); });
        }
        Button('Cancel')
          .enabled(!this.sourceSubmitting)
          .onClick((): void => {
            if (this.reviewTriage) { this.reviewTriage = false; return; }
            if (this.sourceMode.length > 0) { this.sourceMode = ''; return; }
            this.onDismiss();
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 });

      if (this.reviewTriage) {
        this.TriageReviewPane();
      } else if (this.sourceMode.length > 0) {
        this.ProjectSourcePane();
      } else {
      if (this.sourceNotice.length > 0) {
        Text(this.sourceNotice).fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).padding(12);
      }
      if (this.triageAvailable) {
        Button('T3 troubleshooting (Triage)').margin({ left: 16, right: 16, top: 4, bottom: 8 })
          .onClick((): void => { this.startTriageReview(); });
      }
      TextInput({ placeholder: 'Search projects', text: this.searchText })
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .backgroundColor(IosTheme.COMPOSER_SURFACE_BG)
        .borderRadius(12)
        .height(40)
        .margin({ left: 16, right: 16, top: 4, bottom: 10 })
        .onChange((value: string) => {
          this.searchText = value;
        });

      if (this.filteredProjects().length === 0 && this.searchText.trim().length > 0) {
        Column({ space: 6 }) {
          Text('No projects found')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND);
          Text('Try another search')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        List({ space: 12 }) {
          if (this.searchText.trim().length === 0) {
            ListItem() {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text('No project')
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(IosTheme.FOREGROUND)
                    .width('100%');
                  Text('Start a task without a project')
                    .fontSize(12)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%');
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start);

                Text('›')
                  .fontSize(18)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .width(16)
                  .textAlign(TextAlign.End);
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 14 })
              .borderRadius(24)
              .backgroundColor(IosTheme.CARD_BG)
              .onClick(() => {
                this.onSelectNoProject();
              });
            }
          }

          if (this.groups().length === 0) {
            ListItem() {
              Column({ space: 6 }) {
                Text('No projects found')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(IosTheme.FOREGROUND);
                Text('Add a project on the desktop, then come back')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .textAlign(TextAlign.Center);
              }
              .width('100%')
              .padding({ top: 48, bottom: 48 })
              .justifyContent(FlexAlign.Center);
            }
          }

          ForEach(this.groups(), (group: ProjectGroup) => {
            ListItem() {
              Column() {
                Text(group.label)
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .width('100%')
                  .padding({ left: 4, right: 4, top: 2, bottom: 6 });
                Column() {
                  ForEach(group.projects, (project: ProjectSummary) => {
                    this.ProjectRow(project);
                  }, (project: ProjectSummary): string => project.id);
                }
                .width('100%')
                .borderRadius(24)
                .clip(true)
                .backgroundColor(IosTheme.CARD_BG);
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start);
            }
          }, (group: ProjectGroup): string => group.key);
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring);
      }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
