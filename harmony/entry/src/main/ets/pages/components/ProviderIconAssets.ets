/**
 * Provider logo PNGs mirrored from apps/mobile/assets/context-chip-icons
 * (PROVIDER_CHIP_ICONS in contextChipIcons.generated.ts). Do not invent letter badges.
 */
export interface ProviderIconSpec {
  key: string;
  /** When true, white/monochrome glyphs are tinted to the current foreground. */
  tintsIcon: boolean;
  /** Optional baked accent (unused for rendering when the PNG already has color). */
  accent: string;
}

export const PROVIDER_ICON_BY_DRIVER: Map<string, ProviderIconSpec> = new Map<string, ProviderIconSpec>([
  ['claudeAgent', { key: 'claudeAgent', tintsIcon: false, accent: '#D97757' }],
  ['codex', { key: 'codex', tintsIcon: true, accent: '' }],
  ['cursor', { key: 'cursor', tintsIcon: true, accent: '' }],
  ['fx', { key: 'fx', tintsIcon: true, accent: '' }],
  ['grok', { key: 'grok', tintsIcon: true, accent: '' }],
  ['kiro', { key: 'kiro', tintsIcon: false, accent: '#9046FF' }],
  ['muse', { key: 'muse', tintsIcon: false, accent: '#0081fb' }],
  ['opencode', { key: 'opencode', tintsIcon: true, accent: '' }],
  ['pi', { key: 'pi', tintsIcon: true, accent: '' }],
  ['antigravity', { key: 'antigravity', tintsIcon: false, accent: '#5b87bf' }],
  ['acpRegistry', { key: 'acpRegistry', tintsIcon: true, accent: '' }],
]);

/**
 * Maps a driver id, instance id, or display label onto a known PROVIDER_CHIP key.
 * Unknown values fall back to the generic bot glyph.
 */
export function resolveProviderIconKey(driverOrLabel: string): string {
  const raw: string = driverOrLabel.trim();
  if (raw.length === 0) {
    return 'default';
  }
  if (PROVIDER_ICON_BY_DRIVER.has(raw)) {
    return raw;
  }
  const lower: string = raw.toLowerCase();
  if (PROVIDER_ICON_BY_DRIVER.has(lower)) {
    return lower;
  }
  if (lower.indexOf('claude') >= 0 || lower.indexOf('anthropic') >= 0) {
    return 'claudeAgent';
  }
  if (lower.indexOf('codex') >= 0 || lower.indexOf('openai') >= 0 || lower.indexOf('chatgpt') >= 0) {
    return 'codex';
  }
  if (lower.indexOf('antigravity') >= 0 || lower.indexOf('gemini') >= 0) {
    return 'antigravity';
  }
  if (lower.indexOf('cursor') >= 0) {
    return 'cursor';
  }
  if (lower.indexOf('grok') >= 0 || lower.indexOf('xai') >= 0) {
    return 'grok';
  }
  if (lower === 'pi' || lower.indexOf('pi ') === 0 || lower.endsWith(' pi')) {
    return 'pi';
  }
  if (lower.indexOf('muse') >= 0) {
    return 'muse';
  }
  if (lower.indexOf('kiro') >= 0) {
    return 'kiro';
  }
  if (lower.indexOf('opencode') >= 0 || lower.indexOf('open code') >= 0) {
    return 'opencode';
  }
  if (lower.indexOf('fx') >= 0) {
    return 'fx';
  }
  if (lower === 'acpregistry' || lower.indexOf('acp') >= 0) {
    return 'acpRegistry';
  }
  return 'default';
}

export function providerIconSpec(driverOrLabel: string): ProviderIconSpec {
  const key: string = resolveProviderIconKey(driverOrLabel);
  const known: ProviderIconSpec | undefined = PROVIDER_ICON_BY_DRIVER.get(key);
  if (known !== undefined) {
    return known;
  }
  return { key: 'default', tintsIcon: true, accent: '' };
}

export function providerIconResource(key: string): Resource {
  switch (key) {
    case 'claudeAgent':
      return $r('app.media.t3_provider_claudeAgent');
    case 'codex':
      return $r('app.media.t3_provider_codex');
    case 'cursor':
      return $r('app.media.t3_provider_cursor');
    case 'fx':
      return $r('app.media.t3_provider_fx');
    case 'grok':
      return $r('app.media.t3_provider_grok');
    case 'kiro':
      return $r('app.media.t3_provider_kiro');
    case 'muse':
      return $r('app.media.t3_provider_muse');
    case 'opencode':
      return $r('app.media.t3_provider_opencode');
    case 'pi':
      return $r('app.media.t3_provider_pi');
    case 'antigravity':
      return $r('app.media.t3_provider_antigravity');
    case 'acpRegistry':
      return $r('app.media.t3_provider_acpRegistry');
    default:
      return $r('app.media.t3_provider_default');
  }
}

/**
 * Mirrors packages/contracts/src/acpRegistry.ts resolveOfficialAcpRegistryIconUrl.
 * Only permits official https://cdn.agentclientprotocol.com/ icon URLs.
 */
export function resolveOfficialAcpRegistryIconUrl(raw: string | undefined | null): string {
  if (typeof raw !== 'string') {
    return '';
  }
  const trimmed: string = raw.trim();
  if (!trimmed.startsWith('https://cdn.agentclientprotocol.com/')) {
    return '';
  }
  return trimmed;
}
