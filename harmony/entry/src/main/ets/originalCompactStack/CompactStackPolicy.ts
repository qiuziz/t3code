export interface StackRouteProps {
  readonly stackTag: number;
  readonly tag: number;
  readonly nativeType: string;
  readonly screenKey: string | undefined;
  readonly mode: string | undefined;
  readonly reportsFrame: boolean | undefined;
}

export class StackRouteIdentity {
  public readonly screenKey: string;
  public readonly tag: number;
  constructor(screenKey: string, tag: number) {
    this.screenKey = screenKey;
    this.tag = tag;
  }
}

export function compactRoutes(ownerTag: number, rows: StackRouteProps[]): StackRouteIdentity[] {
  const result: StackRouteIdentity[] = [];
  const allKeys: Set<string> = new Set();
  const allTags: Set<number> = new Set();
  for (const row of rows) {
    const key = row.screenKey;
    if (row.stackTag !== ownerTag || row.nativeType !== 'RNSStackScreen' ||
      !Number.isSafeInteger(row.tag) || row.tag <= 0 || row.tag === ownerTag ||
      typeof key !== 'string' || key.length === 0 || allKeys.has(key) || allTags.has(row.tag)) {
      throw new Error('Original compact stack rejected an invalid Fabric child identity');
    }
    if (row.reportsFrame === true || (row.mode !== undefined && row.mode !== 'detached' && row.mode !== 'attached')) {
      throw new Error('Original compact stack rejected unsupported screen props');
    }
    allKeys.add(key);
    allTags.add(row.tag);
    if (row.mode === 'attached') {
      result.push(new StackRouteIdentity(key, row.tag));
    }
  }
  return result;
}

export function sameRoute(a: StackRouteIdentity, b: StackRouteIdentity): boolean {
  return a.tag === b.tag && a.screenKey === b.screenKey;
}

export function commonPrefix(previous: StackRouteIdentity[], next: StackRouteIdentity[]): number {
  let prefix = 0;
  while (prefix < previous.length && prefix < next.length && sameRoute(previous[prefix], next[prefix])) {
    prefix += 1;
  }
  return prefix;
}

export function observedPathEquals(actual: string[], desired: StackRouteIdentity[]): boolean {
  return actual.length === desired.length &&
    actual.every((name: string, i: number): boolean => name === desired[i].screenKey);
}
