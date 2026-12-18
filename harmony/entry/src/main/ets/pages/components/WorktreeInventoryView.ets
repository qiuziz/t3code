import { RpcClient } from '../../rpc/RpcClient';
import { ProjectSummary } from '../../state/ThreadStore';
import { CHECKOUT_REFS_RPC, CheckoutInventoryPage, CheckoutRefRow, checkoutRefInput,
  decodeCheckoutRefs } from '../../model/WorktreeInventory';
import { IosTheme } from './IosTheme';
import { SettingsActionRow, SettingsSectionTitle, SettingsTheme } from './SettingsComponents';

@Component
export struct WorktreeInventoryView {
  client: RpcClient | null = null;
  @Prop @Watch('onScopeChanged') ownerId: string = '';
  @Prop @Watch('onScopeChanged') permissionExpiresAt: number = 0;
  @Prop @Watch('onScopeChanged') projects: ProjectSummary[] = [];
  @State selectedTitle: string = '';
  @State rows: CheckoutRefRow[] = [];
  @State message: string = '';
  @State loading: boolean = false;
  private projectId: string = '';
  private workspaceRoot: string = '';
  private generation: number = 0;
  private owner: string = '';
  private timer: number = -1;

  private onScopeChanged(): void {
    if (this.projectId.length > 0 && (this.owner !== this.ownerId ||
      this.permissionExpiresAt <= Date.now() || this.resolveProject(this.projectId)?.workspaceRoot !== this.workspaceRoot)) {
      this.invalidate();
    }
  }

  aboutToDisappear(): void {
    this.invalidate();
  }

  private invalidate(): void {
    this.generation++;
    this.stopTimer();
    this.loading = false;
    this.selectedTitle = '';
    this.message = '';
    this.rows = [];
    this.projectId = '';
    this.workspaceRoot = '';
    this.owner = '';
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private resolveProject(id: string): ProjectSummary | null {
    const matches: ProjectSummary[] = this.projects.filter((project: ProjectSummary) => project.id === id);
    return matches.length === 1 ? matches[0] : null;
  }

  private exactRequest(client: RpcClient, generation: number, owner: string,
    projectId: string, workspaceRoot: string): boolean {
    return generation === this.generation && this.client === client && owner === this.ownerId &&
      this.permissionExpiresAt > Date.now() && this.resolveProject(projectId)?.workspaceRoot === workspaceRoot;
  }

  private async loadFor(projectId: string): Promise<void> {
    this.invalidate();
    const client: RpcClient | null = this.client;
    const owner: string = this.ownerId;
    const project: ProjectSummary | null = this.resolveProject(projectId);
    if (client === null || owner.length === 0 || this.permissionExpiresAt <= Date.now()) {
      this.message = 'Connect to the paired environment before inspecting a repository.';
      return;
    }
    if (project === null || project.workspaceRoot.trim().length === 0) {
      this.message = 'The selected project is not available.';
      return;
    }
    const workspaceRoot: string = project.workspaceRoot;
    this.owner = owner;
    this.projectId = project.id;
    this.workspaceRoot = workspaceRoot;
    this.selectedTitle = project.title;
    this.loading = true;
    const generation: number = this.generation;
    this.timer = setTimeout((): void => {
      if (generation !== this.generation) return;
      this.generation++;
      this.timer = -1;
      this.loading = false;
      this.message = 'The read timed out. Choose the project to try again.';
    }, 8000);
    try {
      const reply: object = await client.request(CHECKOUT_REFS_RPC, checkoutRefInput(workspaceRoot));
      if (!this.exactRequest(client, generation, owner, projectId, workspaceRoot)) return;
      const inventory: CheckoutInventoryPage | null = decodeCheckoutRefs(reply);
      if (inventory === null) {
        this.message = 'This host did not confirm the repository root or returned an unsupported inventory.';
        return;
      }
      this.rows = inventory.rows;
      this.message = inventory.hasMore
        ? 'First 50 local refs only. Other branch-associated checkouts may exist.'
        : (inventory.rows.length === 0 ? 'No branch-associated checkouts were returned.' : '');
    } catch (_error) {
      if (this.exactRequest(client, generation, owner, projectId, workspaceRoot)) {
        this.message = 'Could not read checkouts. The host may deny read access or not support this request.';
      }
    } finally {
      if (generation === this.generation) {
        this.stopTimer();
        this.loading = false;
      }
    }
  }

  build() {
    Column({ space: 7 }) {
      SettingsSectionTitle({ title: 'Repository checkouts' });
      Text('Choose a project on this paired environment to read its branch-associated worktrees. Detached worktrees are not listed.')
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
      if (this.client === null) {
        Text('Not connected').fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED);
      } else if (this.projects.length === 0) {
        Text('No projects on this environment.').fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED);
      } else {
        ForEach(this.projects, (project: ProjectSummary) => {
          SettingsActionRow({
            title: project.title,
            onTap: (): void => { void this.loadFor(project.id); },
          });
        }, (project: ProjectSummary): string => project.id);
      }
      if (this.selectedTitle.length > 0) {
        Text(this.selectedTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%');
      }
      if (this.loading) {
        Text('Reading checkouts…').fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED);
      } else {
        ForEach(this.rows, (row: CheckoutRefRow) => {
          Column({ space: 3 }) {
            Text(row.branch).fontSize(14).fontColor(IosTheme.FOREGROUND).width('100%');
            Text(row.path).fontSize(12).fontColor(IosTheme.FOREGROUND_MUTED)
              .wordBreak(WordBreak.BREAK_WORD).width('100%');
          }
          .padding(6)
          .backgroundColor(SettingsTheme.GROUPED_CARD_BG)
          .width('100%');
        }, (row: CheckoutRefRow): string => row.path);
        if (this.message.length > 0) {
          Text(this.message).fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
        }
      }
    }
    .width('100%');
  }
}
