/**
 * Reads a pull request / merge request URL the way iOS does before opening the in-app PullRequest
 * route (lib/pullRequestNavigation.ts:8-32, changeRequestLinks.ts:54-106). The path shapes are the
 * providers' CHANGE_REQUEST_PATH patterns (source-control-github .../definition.ts:28, gitlab :23,
 * bitbucket :26, azure-devops :16, forgejo :25, gitcafe :26). Null means the link is not a change
 * request and keeps its previous behaviour.
 */
export interface ChangeRequestLinkTarget {
  host: string;
  repository: string;
  number: number;
}

const CHANGE_REQUEST_PATHS: string[] = [
  '^/((?:[^/]+/)*_git/[^/]+)/pullrequest/(\\d+)(?:/|$)',
  '^/([^/]+/[^/]+)/pull-requests/(\\d+)(?:/|$)',
  '^/([^/]+(?:/[^/]+)+)/pulls/(\\d+)(?:/|$)',
  '^/([^/]+/[^/]+)/pull/(\\d+)(?:/|$)',
];

export function parseChangeRequestLink(raw: string): ChangeRequestLinkTarget | null {
  const url: string = raw.trim();
  const head: RegExpMatchArray | null = url.match(/^https?:\/\/([^\/?#]+)([^?#]*)/i);
  if (head === null) {
    return null;
  }
  const host: string = head[1].replace(/^[^@]*@/, '').replace(/:\d+$/, '').toLowerCase();
  let path: string = head[2];
  try {
    path = decodeURIComponent(path);
  } catch (_error) {
  }
  // GitLab: /group/sub/repo/-/merge_requests/12
  const gitlab: RegExpMatchArray | null = path.match(/^\/(.+)\/-\/merge_requests\/(\d+)(?:\/|$)/);
  if (gitlab !== null) {
    return { host: host, repository: gitlab[1], number: Number(gitlab[2]) };
  }
  for (let i: number = 0; i < CHANGE_REQUEST_PATHS.length; i++) {
    const match: RegExpMatchArray | null = path.match(new RegExp(CHANGE_REQUEST_PATHS[i]));
    if (match !== null && Number(match[2]) > 0) {
      return { host: host, repository: match[1], number: Number(match[2]) };
    }
  }
  return null;
}
