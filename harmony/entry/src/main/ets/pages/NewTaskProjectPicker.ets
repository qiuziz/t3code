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

  @State searchText: string = '';

  onSelectProject: (project: ProjectSummary) => void = (_project: ProjectSummary): void => {};
  onSelectNoProject: () => void = (): void => {};
  onDismiss: () => void = (): void => {};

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

  build() {
    Column() {
      Row({ space: 12 }) {
        Text('Select project')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Blank();
        Text('Cancel')
          .fontSize(15)
          .fontColor(IosTheme.PRIMARY)
          .onClick(() => {
            this.onDismiss();
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 });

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
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
