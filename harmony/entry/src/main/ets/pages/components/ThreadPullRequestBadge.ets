import { ThreadPullRequestLinkView } from '../../state/ThreadStore';

/**
 * Thread list pull request badge, as iOS resolves it (mobile state/thread-pr-presentation.ts:109-140,
 * source-control-core threadPullRequests.ts:352-397, shared threadPullRequests.ts:6-12).
 * label: the number for one link, the layer count for a stack, "+N" for several unrelated links.
 */
export interface ThreadPullRequestBadgeView {
  kind: string;
  others: number;
  label: string;
  state: string;
  isDraft: boolean;
  url: string;
  host: string;
  repository: string;
  number: number;
  projectId: string;
}

export function threadPullRequestLinks(json: string | undefined): ThreadPullRequestLinkView[] {
  if (json === undefined || json.length === 0) {
    return [];
  }
  try {
    return JSON.parse(json) as ThreadPullRequestLinkView[];
  } catch (_error) {
    return [];
  }
}

export function visibleThreadPullRequestLinks(links: ThreadPullRequestLinkView[]): ThreadPullRequestLinkView[] {
  const out: ThreadPullRequestLinkView[] = [];
  for (let i: number = 0; i < links.length; i++) {
    if (links[i].source !== 'stack-dismissed') {
      out.push(links[i]);
    }
  }
  return out;
}


function linkKey(link: ThreadPullRequestLinkView): string {
  return `${link.host.toLowerCase()}/${link.repository.toLowerCase()}#${link.number}`;
}

function parseMs(value: string): number {
  const ms: number = Date.parse(value);
  return Number.isNaN(ms) ? 0 : ms;
}

function linkUpdatedAt(link: ThreadPullRequestLinkView): number {
  return parseMs(link.updatedAt.length > 0 ? link.updatedAt : link.linkedAt);
}

/**
 * Number of chains among the visible links, as iOS resolveThreadPullRequestChains
 * (source-control-core threadPullRequests.ts:247-347): native stacks group by stack id; the rest
 * chain when a link's base branch is another link's head branch in the same repository.
 */
export function threadPullRequestChainCount(visible: ThreadPullRequestLinkView[]): number {
  let chains: number = 0;
  const placed: Set<string> = new Set<string>();
  const nativeIds: Set<string> = new Set<string>();
  for (let i: number = 0; i < visible.length; i++) {
    const link: ThreadPullRequestLinkView = visible[i];
    if (!link.hasStack) {
      continue;
    }
    const stackKey: string = `${link.host.toLowerCase()}/${link.repository.toLowerCase()}#stack:${link.stackId}`;
    if (!nativeIds.has(stackKey)) {
      nativeIds.add(stackKey);
      chains++;
    }
    placed.add(linkKey(link));
  }
  const remaining: ThreadPullRequestLinkView[] = [];
  for (let i: number = 0; i < visible.length; i++) {
    if (!placed.has(linkKey(visible[i]))) {
      remaining.push(visible[i]);
    }
  }
  const branchKey = (link: ThreadPullRequestLinkView, branch: string): string =>
    `${link.host.toLowerCase()}/${link.repository.toLowerCase()}:${branch}`;
  const byHead: Map<string, ThreadPullRequestLinkView | null> = new Map<string, ThreadPullRequestLinkView | null>();
  for (let i: number = 0; i < remaining.length; i++) {
    const link: ThreadPullRequestLinkView = remaining[i];
    if (!link.hasSnapshot) {
      continue;
    }
    const key: string = branchKey(link, link.headBranch);
    byHead.set(key, byHead.has(key) ? null : link);
  }
  const parentKeyOf = (link: ThreadPullRequestLinkView): string => {
    if (!link.hasSnapshot) {
      return '';
    }
    const parent: ThreadPullRequestLinkView | null | undefined = byHead.get(branchKey(link, link.baseBranch));
    if (parent === undefined || parent === null || linkKey(parent) === linkKey(link)) {
      return '';
    }
    const state: string = link.state.length > 0 ? link.state : 'open';
    if (state !== 'open') {
      const landed: number = Date.parse(link.landedAt);
      const parentLinked: number = Date.parse(parent.linkedAt);
      if (!Number.isNaN(landed) && !Number.isNaN(parentLinked) && landed < parentLinked) {
        return '';
      }
    }
    return linkKey(parent);
  };
  const children: Map<string, ThreadPullRequestLinkView[]> = new Map<string, ThreadPullRequestLinkView[]>();
  for (let i: number = 0; i < remaining.length; i++) {
    const pk: string = parentKeyOf(remaining[i]);
    if (pk.length === 0) {
      continue;
    }
    const list: ThreadPullRequestLinkView[] = children.get(pk) ?? [];
    list.push(remaining[i]);
    children.set(pk, list);
  }
  for (let b: number = 0; b < remaining.length; b++) {
    const base: ThreadPullRequestLinkView = remaining[b];
    if (parentKeyOf(base).length > 0 || placed.has(linkKey(base))) {
      continue;
    }
    const pending: ThreadPullRequestLinkView[] = [base];
    let size: number = 0;
    while (pending.length > 0) {
      const next: ThreadPullRequestLinkView = pending.pop() as ThreadPullRequestLinkView;
      const key: string = linkKey(next);
      if (placed.has(key)) {
        continue;
      }
      placed.add(key);
      size++;
      const below: ThreadPullRequestLinkView[] = children.get(key) ?? [];
      for (let i: number = below.length - 1; i >= 0; i--) {
        pending.push(below[i]);
      }
    }
    if (size > 0) {
      chains++;
    }
  }
  for (let i: number = 0; i < remaining.length; i++) {
    if (!placed.has(linkKey(remaining[i]))) {
      placed.add(linkKey(remaining[i]));
      chains++;
    }
  }
  return chains;
}

export function resolveThreadPullRequestBadge(links: ThreadPullRequestLinkView[]): ThreadPullRequestBadgeView | null {
  const visible: ThreadPullRequestLinkView[] = visibleThreadPullRequestLinks(links);
  if (visible.length === 0) {
    return null;
  }
  let allDraft: boolean = true;
  let hasOpen: boolean = false;
  let allMerged: boolean = true;
  for (let i: number = 0; i < visible.length; i++) {
    const state: string = visible[i].state.length > 0 ? visible[i].state : 'open';
    if (state !== 'open' || !visible[i].isDraft) {
      allDraft = false;
    }
    if (state === 'open') {
      hasOpen = true;
    }
    if (state !== 'merged') {
      allMerged = false;
    }
  }
  const state: string = allDraft ? 'draft' : (hasOpen ? 'open' : (allMerged ? 'merged' : 'closed'));
  const stack: boolean = visible.length > 1 && threadPullRequestChainCount(visible) === 1;
  // Current link: the only open one, else the top of the stack / newest (threadPullRequests.ts:193-237).
  let current: ThreadPullRequestLinkView = visible[0];
  let openCount: number = 0;
  for (let i: number = 0; i < visible.length; i++) {
    const s: string = visible[i].state.length > 0 ? visible[i].state : 'open';
    if (s === 'open') {
      openCount++;
      if (openCount === 1) {
        current = visible[i];
      }
    }
  }
  if (openCount === 0 && visible.length > 1) {
    let latest: number = linkUpdatedAt(visible[0]);
    for (let i: number = 1; i < visible.length; i++) {
      const t: number = linkUpdatedAt(visible[i]);
      if (t > latest) {
        latest = t;
        current = visible[i];
      }
    }
  }
  const kind: string = stack ? 'stack' : 'pull-request';
  const others: number = stack ? 0 : visible.length - 1;
  const label: string = stack ? String(visible.length) : (others > 0 ? `+${others + 1}` : String(current.number));
  const single: boolean = visible.length === 1;
  return {
    kind: kind,
    others: others,
    label: label,
    state: single && current.state.length === 0 ? '' : (state === 'draft' ? 'open' : state),
    isDraft: state === 'draft' || (single && current.isDraft && current.state === 'open'),
    url: current.url,
    host: current.host,
    repository: current.repository,
    number: current.number,
    projectId: current.projectId,
  };
}

/** iOS resolveThreadPrBadgeAction (thread-pr-presentation.ts:371-381): stack or several links open the list. */
export function threadPullRequestBadgeOpensList(badge: ThreadPullRequestBadgeView): boolean {
  return badge.kind === 'stack' || badge.others > 0;
}
