import { ZipEntryInfo } from './ZipArchiveReader';

/** Flat, render-ready row of the ZIP tree (apps/mobile `zipTree.ts`). */
export interface ZipTreeRow {
  path: string;
  label: string;
  /** Muted prefix for a collapsed single-child folder chain, e.g. `src/…/`. */
  labelPrefix: string;
  depth: number;
  isDirectory: boolean;
  collapsed: boolean;
  /** Files under a directory row. */
  fileCount: number;
  sizeBytes: number;
  /** Index into the archive entry list; -1 for synthetic directories. */
  entryIndex: number;
}

class MutableNode {
  path: string = '';
  name: string = '';
  entryIndex: number = -1;
  isFile: boolean = false;
  sizeBytes: number = 0;
  children: MutableNode[] = [];

  child(key: string): MutableNode | null {
    for (let i: number = 0; i < this.children.length; i++) {
      if (this.children[i].path === key) {
        return this.children[i];
      }
    }
    return null;
  }
}

export class ZipTreeNode {
  path: string = '';
  label: string = '';
  labelPrefix: string = '';
  isFile: boolean = false;
  entryIndex: number = -1;
  sizeBytes: number = 0;
  fileCount: number = 0;
  children: ZipTreeNode[] = [];
}

function compareNames(left: string, right: string): number {
  const a: string = left.toLowerCase();
  const b: string = right.toLowerCase();
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

function folderParts(label: string): string[] {
  return label.split('/');
}

function freeze(node: MutableNode): ZipTreeNode {
  let current: MutableNode = node;
  let label: string = node.name;
  while (current.path !== '' && !current.isFile && current.children.length === 1 &&
    !current.children[0].isFile) {
    current = current.children[0];
    label = `${label}/${current.name}`;
  }
  const sorted: MutableNode[] = current.children.slice();
  sorted.sort((left: MutableNode, right: MutableNode): number => {
    if (left.isFile !== right.isFile) {
      return left.isFile ? 1 : -1;
    }
    return compareNames(left.name, right.name);
  });
  const frozen: ZipTreeNode = new ZipTreeNode();
  frozen.path = current.path;
  frozen.label = label;
  frozen.isFile = current.isFile;
  frozen.entryIndex = current.isFile ? current.entryIndex : -1;
  frozen.sizeBytes = current.sizeBytes;
  let count: number = 0;
  for (let i: number = 0; i < sorted.length; i++) {
    const child: ZipTreeNode = freeze(sorted[i]);
    frozen.children.push(child);
    count += child.isFile ? 1 : child.fileCount;
  }
  frozen.fileCount = frozen.isFile ? 1 : count;
  if (!frozen.isFile) {
    const parts: string[] = folderParts(label);
    const name: string = parts.length > 0 ? parts[parts.length - 1] : label;
    if (parts.length > 3) {
      frozen.labelPrefix = `${parts[0]}/…/${parts[parts.length - 2]}/`;
      frozen.label = name;
    } else if (parts.length > 1) {
      frozen.labelPrefix = `${parts.slice(0, parts.length - 1).join('/')}/`;
      frozen.label = name;
    }
  }
  return frozen;
}

export function buildZipTree(entries: ZipEntryInfo[]): ZipTreeNode[] {
  const root: MutableNode = new MutableNode();
  for (let e: number = 0; e < entries.length; e++) {
    const entry: ZipEntryInfo = entries[e];
    const rawParts: string[] = entry.path.split('/');
    const parts: string[] = [];
    for (let p: number = 0; p < rawParts.length; p++) {
      if (rawParts[p].length > 0) {
        parts.push(rawParts[p]);
      }
    }
    let current: MutableNode = root;
    let pathSoFar: string = '';
    for (let index: number = 0; index < parts.length; index++) {
      const part: string = parts[index];
      pathSoFar = pathSoFar.length === 0 ? part : `${pathSoFar}/${part}`;
      const leaf: boolean = index === parts.length - 1 && !entry.isDirectory;
      let child: MutableNode | null = current.child(pathSoFar);
      if (child === null) {
        child = new MutableNode();
        child.path = pathSoFar;
        child.name = part;
        current.children.push(child);
      }
      if (leaf) {
        child.isFile = true;
        child.entryIndex = e;
        child.sizeBytes = entry.sizeBytes;
      }
      current = child;
    }
  }
  return freeze(root).children;
}

function flatten(
  output: ZipTreeRow[],
  node: ZipTreeNode,
  depth: number,
  collapsed: Set<string>,
  query: string,
): boolean {
  if (node.isFile) {
    if (query.length > 0 && node.path.toLowerCase().indexOf(query) < 0) {
      return false;
    }
    const row: ZipTreeRow = {
      path: node.path,
      label: node.label,
      labelPrefix: '',
      depth: depth,
      isDirectory: false,
      collapsed: false,
      fileCount: 1,
      sizeBytes: node.sizeBytes,
      entryIndex: node.entryIndex,
    };
    output.push(row);
    return true;
  }
  const children: ZipTreeRow[] = [];
  const isCollapsed: boolean = query.length === 0 && collapsed.has(node.path);
  let visible: boolean = query.length === 0;
  if (!isCollapsed) {
    for (let i: number = 0; i < node.children.length; i++) {
      if (flatten(children, node.children[i], depth + 1, collapsed, query)) {
        visible = true;
      }
    }
  }
  if (!visible) {
    return false;
  }
  const row: ZipTreeRow = {
    path: node.path,
    label: node.label,
    labelPrefix: node.labelPrefix,
    depth: depth,
    isDirectory: true,
    collapsed: collapsed.has(node.path),
    fileCount: node.fileCount,
    sizeBytes: 0,
    entryIndex: -1,
  };
  output.push(row);
  for (let i: number = 0; i < children.length; i++) {
    output.push(children[i]);
  }
  return true;
}

export function flattenZipTree(nodes: ZipTreeNode[], collapsed: Set<string>, query: string): ZipTreeRow[] {
  const output: ZipTreeRow[] = [];
  const normalized: string = query.trim().toLowerCase();
  for (let i: number = 0; i < nodes.length; i++) {
    flatten(output, nodes[i], 0, collapsed, normalized);
  }
  return output;
}

export function countZipFiles(entries: ZipEntryInfo[]): number {
  let count: number = 0;
  for (let i: number = 0; i < entries.length; i++) {
    if (!entries[i].isDirectory) {
      count += 1;
    }
  }
  return count;
}

export function formatZipSize(sizeBytes: number): string {
  if (sizeBytes <= 0) {
    return '0 bytes';
  }
  const kilobytes: number = Math.max(1, Math.ceil(sizeBytes / 1024));
  if (kilobytes >= 1024) {
    return `${(sizeBytes / (1024 * 1024)).toFixed(1)} MB`;
  }
  return `${kilobytes} KB`;
}
