import { EnvironmentApi, parseShellProjects } from '../net/EnvironmentApi';
import { RpcClient } from '../rpc/RpcClient';

export interface ProjectSummary {
  id: string;
  name: string;
  rootPath: string;
}

interface RawShellProject {
  id?: string;
  title?: string;
  workspaceRoot?: string;
}

function parseProjectSummary(raw: RawShellProject): ProjectSummary | null {
  const id: string = typeof raw.id === 'string' ? raw.id.trim() : '';
  const title: string = typeof raw.title === 'string' ? raw.title.trim() : '';
  const workspaceRoot: string = typeof raw.workspaceRoot === 'string' ? raw.workspaceRoot.trim() : '';
  if (id.length === 0 || workspaceRoot.length === 0) {
    return null;
  }
  const name: string = title.length > 0 ? title : id;
  return { id: id, name: name, rootPath: workspaceRoot };
}

/**
 * Project list comes from the HTTP shell snapshot (`OrchestrationProjectShell` in contracts).
 * `RpcClient` is retained for upcoming subscribe-driven updates.
 */
export class ProjectsStore {
  private readonly api: EnvironmentApi;
  private readonly client: RpcClient;
  private projectList: ProjectSummary[] = [];
  private readonly changeHandlers: Array<() => void> = [];

  constructor(api: EnvironmentApi, client: RpcClient) {
    this.api = api;
    this.client = client;
  }

  projects(): ProjectSummary[] {
    return this.projectList.slice();
  }

  onChange(handler: () => void): void {
    this.changeHandlers.push(handler);
  }

  async refresh(): Promise<void> {
    const raw: object = await this.api.shellSnapshot();
    const wireProjects: RawShellProject[] = parseShellProjects(raw);
    const next: ProjectSummary[] = [];
    for (let index: number = 0; index < wireProjects.length; index++) {
      const summary: ProjectSummary | null = parseProjectSummary(wireProjects[index]);
      if (summary !== null) {
        next.push(summary);
      }
    }
    this.projectList = next;
    this.emitChange();
  }

  private emitChange(): void {
    for (let index: number = 0; index < this.changeHandlers.length; index++) {
      this.changeHandlers[index]();
    }
  }
}
