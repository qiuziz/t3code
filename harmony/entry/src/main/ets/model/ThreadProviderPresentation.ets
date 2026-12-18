import { resolveOfficialAcpRegistryIconUrl } from '../pages/components/ProviderIconAssets';

/** The small, public-display slice of a paired environment's server.getConfig provider entry. */
export interface ThreadListProviderWire {
  instanceId?: string;
  driver?: string;
  enabled?: boolean;
  displayName?: string;
  iconUrl?: string;
  accentColor?: string;
}

export interface ThreadListProviderVisual {
  instanceId: string;
  driver: string;
  iconUrl: string;
  displayName: string;
  initials: string;
  accentColor: string;
  accentForeground: string;
  showBadge: boolean;
  nameLabel: string;
}

export interface ThreadListProviderPresentation {
  current: ThreadListProviderVisual;
  earlier: ThreadListProviderVisual[];
}

/** Pinned iOS 2.5.0 contracts model.ts PROVIDER_DISPLAY_NAMES; instance ids are not brands. */
const PROVIDER_DRIVER_LABELS: Map<string, string> = new Map<string, string>([
  ['antigravity', 'Antigravity'], ['codex', 'Codex'], ['claudeAgent', 'Claude'], ['cursor', 'Grok Build'],
  ['grok', 'Grok Build (legacy ACP)'], ['fx', 'fx'], ['kiro', 'Kiro'], ['muse', 'Muse Code'],
  ['acpRegistry', 'ACP Registry'], ['pi', 'Pi'], ['opencode', 'OpenCode'],
]);

function text(value: string | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

function humanizeSlug(slug: string): string {
  return slug.replace(/([a-z])([A-Z])/g, '$1 $2').replace(/[_-]+/g, ' ').trim()
    .replace(/\b\w/g, (char: string): string => char.toUpperCase());
}

function resolveDisplayName(instanceId: string, driver: string, value: string | undefined): string {
  const fallback: string = PROVIDER_DRIVER_LABELS.get(driver) ?? humanizeSlug(driver);
  const configured: string = text(value);
  if (configured.length > 0 && configured !== fallback) {
    return configured;
  }
  // The default instance id is the driver slug. Named instances stay distinguishable.
  if (instanceId !== driver) {
    const label: string = humanizeSlug(instanceId);
    if (label.length > 0) {
      return label;
    }
  }
  return configured.length > 0 ? configured : fallback;
}

function providerWords(value: string): string[] {
  return value.split(/\s+/u).map((word: string): string => word.replace(/^['’]+|['’]+$/gu, ''))
    .filter((word: string): boolean => word.length > 0);
}

function glyphs(value: string): string[] {
  return value.match(/\P{M}\p{M}*/gu) ?? [];
}

function initials(label: string): string {
  let words: string[] = providerWords(label.normalize('NFC').replace(/[^\P{P}'’]+/gu, ' '));
  if (words.length === 1) {
    words = providerWords(words[0].replace(/(\p{Ll})(\p{Lu})/gu, '$1 $2'));
  }
  if (words.length === 0) {
    return '';
  }
  if (words.length === 1) {
    return glyphs(words[0]).slice(0, 2).join('').toUpperCase();
  }
  return ((glyphs(words[0])[0] ?? '') + (glyphs(words[1])[0] ?? '')).toUpperCase();
}

function linearChannel(color: string, offset: number): number {
  const value: number = parseInt(color.slice(offset, offset + 2), 16) / 255;
  return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
}

function accentForeground(color: string): string {
  if (color.length === 0) {
    return '';
  }
  const luminance: number =
    0.2126 * linearChannel(color, 1) + 0.7152 * linearChannel(color, 3) + 0.0722 * linearChannel(color, 5);
  return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05) ? '#000000' : '#ffffff';
}

/** Match iOS thread-provider-instance.ts: callers must pass only the owning environment's catalog. */
export function buildThreadListProviderCatalog(
  entries: ThreadListProviderWire[] | undefined,
): Map<string, ThreadListProviderVisual> {
  const catalog: Map<string, ThreadListProviderVisual> = new Map<string, ThreadListProviderVisual>();
  if (!Array.isArray(entries)) {
    return catalog;
  }
  const enabledByDriver: Map<string, number> = new Map<string, number>();
  const totalByDriver: Map<string, number> = new Map<string, number>();
  for (let i: number = 0; i < entries.length; i++) {
    const entry: ThreadListProviderWire = entries[i];
    if (text(entry?.instanceId).length === 0) {
      continue;
    }
    const driver: string = text(entry?.driver);
    if (driver.length > 0) {
      totalByDriver.set(driver, (totalByDriver.get(driver) ?? 0) + 1);
      if (entry.enabled !== false) {
        enabledByDriver.set(driver, (enabledByDriver.get(driver) ?? 0) + 1);
      }
    }
  }
  for (let i: number = 0; i < entries.length; i++) {
    const entry: ThreadListProviderWire = entries[i];
    const instanceId: string = text(entry?.instanceId);
    const driver: string = text(entry?.driver);
    if (instanceId.length === 0 || driver.length === 0 || catalog.has(instanceId)) {
      continue;
    }
    const rawAccent: string = text(entry.accentColor);
    const accentColor: string = /^#[0-9a-fA-F]{6}$/.test(rawAccent) ? rawAccent : '';
    const matching: Map<string, number> = entry.enabled === false ? totalByDriver : enabledByDriver;
    const showBadge: boolean = accentColor.length > 0 || (matching.get(driver) ?? 0) > 1;
    const iconUrl: string = driver === 'acpRegistry' ? resolveOfficialAcpRegistryIconUrl(entry.iconUrl) : '';
    const displayName: string = resolveDisplayName(instanceId, driver, entry.displayName);
    catalog.set(instanceId, {
      instanceId: instanceId, driver: driver, iconUrl: iconUrl, displayName: displayName,
      initials: initials(displayName), accentColor: accentColor, accentForeground: accentForeground(accentColor),
      showBadge: showBadge, nameLabel: showBadge && driver === 'acpRegistry' && iconUrl.length === 0 ? displayName : '',
    });
  }
  return catalog;
}

/** Render the current catalog identity and up to two previous glyphs; never guess from a raw id. */
export function resolveThreadListProviderIdentity(
  catalog: Map<string, ThreadListProviderVisual>,
  instanceId: string,
  history: string[] | undefined,
): ThreadListProviderPresentation | null {
  const current: ThreadListProviderVisual | undefined = catalog.get(instanceId);
  if (current === undefined) {
    return null;
  }
  const earlier: ThreadListProviderVisual[] = [];
  if (Array.isArray(history)) {
    // iOS limits the stack before dropping unknown providers.
    const previous: string[] = history.filter((id: string): boolean => id !== instanceId).slice(-2);
    previous.forEach((id: string): void => {
      const identity: ThreadListProviderVisual | undefined = catalog.get(id);
      if (identity !== undefined && !earlier.some((item: ThreadListProviderVisual): boolean => item.instanceId === id)) {
        earlier.push(identity);
      }
    });
  }
  return { current: current, earlier: earlier };
}
