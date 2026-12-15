/**
 * Which environment a new-thread draft starts its thread on: the environment picked in the draft's
 * Environment control (iOS draft project.environmentId, new-task-flow-provider.tsx:349-356), else the
 * connected one.
 */
export function draftLaunchEnvironmentId(draftEnvironmentId: string, activeEnvironmentId: string): string {
  return draftEnvironmentId.length > 0 ? draftEnvironmentId : activeEnvironmentId;
}

export interface DraftProjectChoice {
  id: string;
  title: string;
  workspaceRoot: string;
}

function folderName(root: string): string {
  const parts: string[] = root.replace(/\/+$/, '').split('/');
  return parts.length > 0 ? parts[parts.length - 1] : '';
}

/**
 * iOS selectEnvironment (new-task-flow-provider.tsx:625-641, new-task-project-selection.ts:114-150):
 * the project on the target environment with the same workspace folder name, else the same title,
 * else the target's first project.
 */
export function matchProjectOnEnvironment(projectsOnTarget: DraftProjectChoice[], currentRoot: string,
  currentTitle: string): DraftProjectChoice | null {
  if (currentRoot.length > 0) {
    for (let i: number = 0; i < projectsOnTarget.length; i++) {
      if (folderName(projectsOnTarget[i].workspaceRoot) === folderName(currentRoot)) {
        return projectsOnTarget[i];
      }
    }
  }
  if (currentTitle.length > 0) {
    for (let i: number = 0; i < projectsOnTarget.length; i++) {
      if (projectsOnTarget[i].title === currentTitle) {
        return projectsOnTarget[i];
      }
    }
  }
  return projectsOnTarget.length > 0 ? projectsOnTarget[0] : null;
}
