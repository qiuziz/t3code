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


function repositoryKey(link: ThreadPullRequestLinkView): string {
  return `${link.host.trim().toLowerCase()}/${link.repository.trim().toLowerCase()}`;
}

function linkKey(link: ThreadPullRequestLinkView): string {
  return `${repositoryKey(link)}#${link.number}`;
}

function parseMs(value: string): number {
  const ms: number = Date.parse(value);
  return Number.isNaN(ms) ? 0 : ms;
}

function linkUpdatedAt(link: ThreadPullRequestLinkView): number {
  return parseMs(link.updatedAt.length > 0 ? link.updatedAt : link.linkedAt);
}

function isOpenLink(link: ThreadPullRequestLinkView): boolean {
  return !link.hasSnapshot || link.state === 'open';
}

interface ThreadPullRequestChain {
  layers: ThreadPullRequestLinkView[];
  depths: number[];
}

interface PendingPullRequestLayer {
  link: ThreadPullRequestLinkView;
  depth: number;
}

/** The saved native layer order with the greatest coverage wins over a stale partial snapshot. */
function nativeStackChain(members: ThreadPullRequestLinkView[]): ThreadPullRequestChain {
  const numbers: Set<number> = new Set<number>();
  for (let i: number = 0; i < members.length; i++) {
    numbers.add(members[i].number);
  }
  let best: number[] = [];
  let bestCoverage: number = -1;
  for (let i: number = 0; i < members.length; i++) {
    const candidate: number[] = members[i].stackLayerNumbers ?? [];
    let coverage: number = 0;
    for (let k: number = 0; k < candidate.length; k++) {
      if (numbers.has(candidate[k])) {
        coverage += 1;
      }
    }
    if (coverage > bestCoverage || (coverage === bestCoverage && candidate.length > best.length)) {
      best = candidate;
      bestCoverage = coverage;
    }
  }
  const rank: Map<number, number> = new Map<number, number>();
  for (let i: number = 0; i < best.length; i++) {
    rank.set(best[i], i);
  }
  const ordered: ThreadPullRequestLinkView[] = members.slice().sort(
    (a: ThreadPullRequestLinkView, b: ThreadPullRequestLinkView): number =>
      (rank.get(a.number) ?? best.length) - (rank.get(b.number) ?? best.length));
  const depths: number[] = [];
  for (let i: number = 0; i < ordered.length; i++) {
    depths.push(i);
  }
  return { layers: ordered, depths: depths };
}

/** iOS source-control-core threadPullRequests: native stacks first, then unambiguous same-repo branch chains. */
function resolveVisibleThreadPullRequestChains(visible: ThreadPullRequestLinkView[]): ThreadPullRequestChain[] {
  const chains: ThreadPullRequestChain[] = [];
  const placed: Set<string> = new Set<string>();
  const nativeStacks: Map<string, ThreadPullRequestLinkView[]> = new Map<string, ThreadPullRequestLinkView[]>();
  for (let i: number = 0; i < visible.length; i++) {
    const link: ThreadPullRequestLinkView = visible[i];
    if (!link.hasStack || link.stackId.length === 0) {
      continue;
    }
    const key: string = `${repositoryKey(link)}#stack:${link.stackId}`;
    const members: ThreadPullRequestLinkView[] = nativeStacks.get(key) ?? [];
    members.push(link);
    nativeStacks.set(key, members);
    placed.add(linkKey(link));
  }
  nativeStacks.forEach((members: ThreadPullRequestLinkView[]): void => {
    chains.push(nativeStackChain(members));
  });
  const remaining: ThreadPullRequestLinkView[] = visible.filter(
    (link: ThreadPullRequestLinkView): boolean => !placed.has(linkKey(link)));
  const branchKey = (link: ThreadPullRequestLinkView, branch: string): string => `${repositoryKey(link)}:${branch}`;
  const byHead: Map<string, ThreadPullRequestLinkView | null> = new Map<string, ThreadPullRequestLinkView | null>();
  for (let i: number = 0; i < remaining.length; i++) {
    const link: ThreadPullRequestLinkView = remaining[i];
    if (link.hasSnapshot && link.headBranch.length > 0) {
      const key: string = branchKey(link, link.headBranch);
      byHead.set(key, byHead.has(key) ? null : link);
    }
  }
  const parentKeyOf = (link: ThreadPullRequestLinkView): string => {
    if (!link.hasSnapshot || link.baseBranch.length === 0) {
      return '';
    }
    const parent: ThreadPullRequestLinkView | null | undefined = byHead.get(branchKey(link, link.baseBranch));
    if (parent === undefined || parent === null || linkKey(parent) === linkKey(link)) {
      return '';
    }
    const landed: number = Date.parse(link.landedAt);
    const parentLinked: number = Date.parse(parent.linkedAt);
    if (!isOpenLink(link) && !Number.isNaN(landed) && !Number.isNaN(parentLinked) && landed < parentLinked) {
      return '';
    }
    return linkKey(parent);
  };
  const children: Map<string, ThreadPullRequestLinkView[]> = new Map<string, ThreadPullRequestLinkView[]>();
  for (let i: number = 0; i < remaining.length; i++) {
    const parentKey: string = parentKeyOf(remaining[i]);
    if (parentKey.length > 0) {
      const siblings: ThreadPullRequestLinkView[] = children.get(parentKey) ?? [];
      siblings.push(remaining[i]);
      children.set(parentKey, siblings);
    }
  }
  for (let i: number = 0; i < remaining.length; i++) {
    const base: ThreadPullRequestLinkView = remaining[i];
    if (parentKeyOf(base).length > 0 || placed.has(linkKey(base))) {
      continue;
    }
    const layers: ThreadPullRequestLinkView[] = [];
    const depths: number[] = [];
    const pending: PendingPullRequestLayer[] = [{ link: base, depth: 0 }];
    while (pending.length > 0) {
      const next: PendingPullRequestLayer = pending.pop() as PendingPullRequestLayer;
      const key: string = linkKey(next.link);
      if (placed.has(key)) {
        continue;
      }
      placed.add(key);
      layers.push(next.link);
      depths.push(next.depth);
      const below: ThreadPullRequestLinkView[] = children.get(key) ?? [];
      for (let n: number = below.length - 1; n >= 0; n--) {
        pending.push({ link: below[n], depth: next.depth + 1 });
      }
    }
    if (layers.length > 0) {
      chains.push({ layers: layers, depths: depths });
    }
  }
  // Cycles/ambiguous historical links must not disappear or be reported as a chain.
  for (let i: number = 0; i < remaining.length; i++) {
    const key: string = linkKey(remaining[i]);
    if (!placed.has(key)) {
      placed.add(key);
      chains.push({ layers: [remaining[i]], depths: [0] });
    }
  }
  return chains;
}

export function threadPullRequestChainCount(visible: ThreadPullRequestLinkView[]): number {
  return resolveVisibleThreadPullRequestChains(visible).length;
}

function topLayer(chain: ThreadPullRequestChain, openOnly: boolean): ThreadPullRequestLinkView | null {
  let top: ThreadPullRequestLinkView | null = null;
  let depth: number = -1;
  for (let i: number = 0; i < chain.layers.length; i++) {
    const link: ThreadPullRequestLinkView = chain.layers[i];
    if ((!openOnly || isOpenLink(link)) && chain.depths[i] >= depth) {
      top = link; // At the same depth, the later sibling wins, as in iOS layersFromTop.
      depth = chain.depths[i];
    }
  }
  return top;
}

function currentThreadPullRequest(
  visible: ThreadPullRequestLinkView[], chains: ThreadPullRequestChain[],
): ThreadPullRequestLinkView {
  const open: ThreadPullRequestLinkView[] = visible.filter(isOpenLink);
  if (open.length === 1) {
    return open[0];
  }
  if (open.length > 1) {
    let best: ThreadPullRequestLinkView | null = null;
    let newest: number = Number.NEGATIVE_INFINITY;
    for (let i: number = 0; i < chains.length; i++) {
      const chain: ThreadPullRequestChain = chains[i];
      const top: ThreadPullRequestLinkView | null = topLayer(chain, true);
      if (top === null) {
        continue;
      }
      let linkedAt: number = Number.NEGATIVE_INFINITY;
      for (let n: number = 0; n < chain.layers.length; n++) {
        const member: ThreadPullRequestLinkView = chain.layers[n];
        if (isOpenLink(member)) {
          linkedAt = Math.max(linkedAt, parseMs(member.linkedAt));
        }
      }
      if (best === null || linkedAt > newest) {
        best = top;
        newest = linkedAt;
      }
    }
    return best ?? open[0];
  }
  if (chains.length === 1) {
    return topLayer(chains[0], false) ?? visible[0];
  }
  let latest: ThreadPullRequestLinkView = visible[0];
  for (let i: number = 1; i < visible.length; i++) {
    if (linkUpdatedAt(visible[i]) > linkUpdatedAt(latest)) {
      latest = visible[i];
    }
  }
  return latest;
}

export interface ThreadPullRequestSheetRow {
  link: ThreadPullRequestLinkView;
  key: string;
  depth: number;
  /** Only the first row of a multi-link chain shows its layer count. */
  stackSize: number;
}

interface OrderedPullRequestChain {
  chain: ThreadPullRequestChain;
  open: boolean;
  updatedAt: number;
  index: number;
}

/** Open chains before ended chains; newest first within each, with layers kept together. */
export function threadPullRequestSheetRows(links: ThreadPullRequestLinkView[]): ThreadPullRequestSheetRow[] {
  const chains: ThreadPullRequestChain[] = resolveVisibleThreadPullRequestChains(visibleThreadPullRequestLinks(links));
  const ordered: OrderedPullRequestChain[] = [];
  for (let i: number = 0; i < chains.length; i++) {
    const chain: ThreadPullRequestChain = chains[i];
    let updatedAt: number = Number.NEGATIVE_INFINITY;
    let open: boolean = false;
    for (let n: number = 0; n < chain.layers.length; n++) {
      open = open || isOpenLink(chain.layers[n]);
      updatedAt = Math.max(updatedAt, linkUpdatedAt(chain.layers[n]));
    }
    ordered.push({ chain: chain, open: open, updatedAt: updatedAt, index: i });
  }
  ordered.sort((a: OrderedPullRequestChain, b: OrderedPullRequestChain): number => {
    if (a.open !== b.open) {
      return a.open ? -1 : 1;
    }
    return b.updatedAt - a.updatedAt || a.index - b.index;
  });
  const rows: ThreadPullRequestSheetRow[] = [];
  for (let i: number = 0; i < ordered.length; i++) {
    const chain: ThreadPullRequestChain = ordered[i].chain;
    for (let n: number = 0; n < chain.layers.length; n++) {
      rows.push({
        link: chain.layers[n],
        key: linkKey(chain.layers[n]),
        depth: chain.depths[n],
        stackSize: n === 0 && chain.layers.length > 1 ? chain.layers.length : 0,
      });
    }
  }
  return rows;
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
    const state: string = isOpenLink(visible[i]) ? 'open' : visible[i].state;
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
  const chains: ThreadPullRequestChain[] = resolveVisibleThreadPullRequestChains(visible);
  const stack: boolean = visible.length > 1 && chains.length === 1;
  const current: ThreadPullRequestLinkView = currentThreadPullRequest(visible, chains);
  const kind: string = stack ? 'stack' : 'pull-request';
  const others: number = stack ? 0 : visible.length - 1;
  const label: string = stack ? String(visible.length) : (others > 0 ? `+${others + 1}` : String(current.number));
  const single: boolean = visible.length === 1;
  return {
    kind: kind,
    others: others,
    label: label,
    state: single && !current.hasSnapshot ? '' : (state === 'draft' ? 'open' : state),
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

export interface ThreadLinkedRequestSheetPresentation {
  title: string;
  countLabel: string;
}

/** iOS names the source project's provider and counts unresolved links as open. */
export function presentThreadLinkedRequestSheet(
  links: ThreadPullRequestLinkView[], repositoryProvider: string,
): ThreadLinkedRequestSheetPresentation {
  const visible: ThreadPullRequestLinkView[] = visibleThreadPullRequestLinks(links);
  let open: number = 0;
  for (let i: number = 0; i < visible.length; i++) {
    if (isOpenLink(visible[i])) {
      open += 1;
    }
  }
  let title: string = 'Linked pull requests'; // GitHub is the iOS fallback when no provider is reported.
  switch (repositoryProvider) {
    case '':
    case 'github':
    case 'cursor-origin':
    case 'gitcafe':
    case 'tanstack-source':
    case 'forgejo':
    case 'bitbucket':
    case 'azure-devops':
      break;
    case 'gitlab':
      title = 'Linked merge requests';
      break;
    default:
      title = 'Linked change requests';
      break;
  }
  return { title: title, countLabel: `${open} open · ${visible.length} linked` };
}

/** A saved link with no host snapshot has no known PR title yet. */
export function threadLinkedRequestRowTitle(link: ThreadPullRequestLinkView): string {
  return link.hasSnapshot && link.title.length > 0 ? link.title : 'Waiting for host state';
}

export type ThreadPullRequestGlyph = 'open' | 'draft' | 'closed' | 'merged' | 'stack';

/** As in iOS, a stack keeps its own shape even if every layer is draft or merged. */
export function threadPullRequestGlyph(kind: string, state: string, isDraft: boolean): ThreadPullRequestGlyph {
  if (kind === 'stack') {
    return 'stack';
  }
  if (state === 'closed' || state === 'merged') {
    return state;
  }
  return state === 'open' && isDraft ? 'draft' : 'open';
}

export function threadPullRequestBadgeActionLabel(badge: ThreadPullRequestBadgeView): string {
  const path: string = badge.url.split(/[?#]/)[0];
  const term: string = /\/-\/merge_requests\/[0-9]+(?:\/|$)/.test(path) ? 'merge request' : 'pull request';
  const state: string = badge.state.length === 0 ? 'status pending' : (badge.isDraft ? 'draft' : badge.state);
  if (badge.kind === 'stack') {
    return `Show ${badge.label} ${term}s in stack, ${state}`;
  }
  if (badge.others > 0) {
    return `Show ${badge.others + 1} linked ${term}s, ${state}`;
  }
  return `Open #${badge.number} ${term} ${state}`;
}
