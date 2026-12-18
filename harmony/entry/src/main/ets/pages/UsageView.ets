import { writeWidgetLimit } from '../widget/WidgetSnapshot';
import { common } from '@kit.AbilityKit';
import { formatErrorMessage } from '../model/ViewModels';
import {
  ProviderUsageLimitsEntry,
  UsageStore,
  UsageSummary,
  UsageSummaryRequest,
  UsageSummaryValue,
} from '../state/UsageStore';
import { IosTheme } from './components/IosTheme';

// contracts/usage.ts: USAGE_CONTRACT_VERSION and USAGE_MERGE_COMPATIBLE_SINCE.
const USAGE_CONTRACT_VERSION: number = 6;
const USAGE_MERGE_COMPATIBLE_SINCE: number = 4;

// apps/mobile/src/features/usage/usageProviders.ts (PROVIDER_ORDER and PROVIDER_LABEL).
const PROVIDER_ORDER: string[] = ['codex', 'claude', 'grok', 'cursor', 'opencode', 'antigravity', 'pi', 'muse'];

function providerLabelOfKind(kind: string): string {
  switch (kind) {
    case 'codex':
      return 'Codex';
    case 'claude':
      return 'Claude Code';
    case 'grok':
      return 'Grok Build';
    case 'cursor':
      return 'Cursor';
    case 'opencode':
      return 'OpenCode';
    case 'antigravity':
      return 'Antigravity';
    case 'pi':
      return 'Pi';
    case 'muse':
      return 'Muse Code';
    default:
      return kind;
  }
}

function usageProviderKindFromDriver(driver: string): string {
  if (driver === 'claudeAgent') {
    return 'claude';
  }
  for (let i: number = 0; i < PROVIDER_ORDER.length; i++) {
    if (PROVIDER_ORDER[i] === driver) {
      return driver;
    }
  }
  return '';
}

// apps/mobile/src/features/usage/providerColors.ts, light scheme.
function providerColor(kind: string): string {
  switch (kind) {
    case 'claude':
      return '#d97757';
    case 'codex':
      return '#3c3c43';
    case 'grok':
      return '#52525b';
    case 'cursor':
      return '#8b8b8b';
    case 'opencode':
      return '#5b9bbd';
    case 'antigravity':
      return '#8c7bd1';
    case 'pi':
      return '#4d9f8a';
    case 'muse':
      return '#0866ff';
    default:
      return '#8b8b8b';
  }
}

// apps/mobile/src/features/usage/usageProviders.ts useUsageMixColors, light scheme.
function mixColor(segment: string): string {
  switch (segment) {
    case 'input':
      return '#848484';
    case 'cacheRead':
      return '#c0c0c0';
    case 'cacheWrite':
      return '#6d6d6d';
    case 'output':
      return '#3c3c43';
    case 'other':
      return '#a3a3a3';
    case 'standard':
      return '#b8b8b8';
    case 'fast':
      return '#797979';
    case 'ultrafast':
      return '#3c3c43';
    default:
      return '#a3a3a3';
  }
}

const WINDOW_OPTIONS: string[] = ['0', '1', '7', '30', '90'];
const VIEW_TAB_OPTIONS: string[] = ['cost', 'tokens', 'limits'];
const CHART_HEIGHT: number = 140;
const DAY_MS: number = 86_400_000;
const HOUR_MS: number = 3_600_000;
const MINUTE_MS: number = 60_000;

// ---------------------------------------------------------------------------
// Raw payload access helpers (summary payloads arrive as loose objects).
// ---------------------------------------------------------------------------

function asRecord(value: UsageSummaryValue | undefined): Record<string, UsageSummaryValue> | null {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, UsageSummaryValue>;
}

function asArray(value: UsageSummaryValue | undefined): object[] {
  if (!Array.isArray(value)) {
    return [];
  }
  return value as object[];
}

function asNumber(value: UsageSummaryValue | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

function asString(value: UsageSummaryValue | undefined): string {
  return typeof value === 'string' ? value : '';
}

function asBool(value: UsageSummaryValue | undefined): boolean {
  return value === true;
}

// ---------------------------------------------------------------------------
// Usage summary parsing and aggregation (single environment: buckets merge
// directly; sessions come from source scans the way packages/shared
// usageMerge.ts counts them for one environment).
// ---------------------------------------------------------------------------

interface BucketView {
  day: string;
  hourStart: string;
  provider: string;
  model: string;
  sourcePath: string;
  uncachedInputTokens: number;
  cachedInputTokens: number;
  cacheCreationTokens: number;
  outputTokens: number;
  reasoningTokens: number;
  costUsd: number;
  cacheSavingsUsd: number;
  categoryInput: number;
  categoryCacheRead: number;
  categoryCacheWrite: number;
  categoryOutput: number;
  hasCategory: boolean;
  fastCostUsd: number;
  ultrafastCostUsd: number;
  speedPremiumUsd: number;
  records: number;
  unpricedRecords: number;
}

interface SourceView {
  provider: string;
  status: string;
  distinctSessions: number;
  message: string;
  refreshing: boolean;
  malformedRecords: number;
  resolvedHomePath: string;
}

interface SummaryData {
  contractVersion: number;
  buckets: BucketView[];
  sources: SourceView[];
}

function parseBucket(raw: object): BucketView | null {
  const record: Record<string, UsageSummaryValue> | null = asRecord(raw as UsageSummaryValue);
  if (record === null) {
    return null;
  }
  const day: string = asString(record['day']);
  const provider: string = asString(record['provider']);
  if (day.length === 0 || provider.length === 0) {
    return null;
  }
  const totals: Record<string, UsageSummaryValue> | null = asRecord(record['totals']);
  const category: Record<string, UsageSummaryValue> | null = asRecord(record['categoryCostUsd']);
  return {
    day: day,
    hourStart: asString(record['hourStart']),
    provider: provider,
    model: asString(record['model']),
    sourcePath: asString(record['sourcePath']),
    uncachedInputTokens: asNumber(totals !== null ? totals['uncachedInputTokens'] : undefined),
    cachedInputTokens: asNumber(totals !== null ? totals['cachedInputTokens'] : undefined),
    cacheCreationTokens: asNumber(totals !== null ? totals['cacheCreationTokens'] : undefined),
    outputTokens: asNumber(totals !== null ? totals['outputTokens'] : undefined),
    reasoningTokens: asNumber(totals !== null ? totals['reasoningTokens'] : undefined),
    costUsd: asNumber(record['costUsd']),
    cacheSavingsUsd: asNumber(record['cacheSavingsUsd']),
    categoryInput: asNumber(category !== null ? category['input'] : undefined),
    categoryCacheRead: asNumber(category !== null ? category['cacheRead'] : undefined),
    categoryCacheWrite: asNumber(category !== null ? category['cacheWrite'] : undefined),
    categoryOutput: asNumber(category !== null ? category['output'] : undefined),
    hasCategory: category !== null,
    fastCostUsd: asNumber(record['fastCostUsd']),
    ultrafastCostUsd: asNumber(record['ultrafastCostUsd']),
    speedPremiumUsd: asNumber(record['speedPremiumUsd']),
    records: asNumber(record['records']),
    unpricedRecords: asNumber(record['unpricedRecords']),
  };
}

function parseSummary(raw: UsageSummary): SummaryData {
  const record: Record<string, UsageSummaryValue> =
    raw as Record<string, UsageSummaryValue>;
  const buckets: BucketView[] = [];
  const rawBuckets: object[] = asArray(record['buckets']);
  for (let i: number = 0; i < rawBuckets.length; i++) {
    const bucket: BucketView | null = parseBucket(rawBuckets[i]);
    if (bucket !== null) {
      buckets.push(bucket);
    }
  }
  const sources: SourceView[] = [];
  const rawSources: object[] = asArray(record['sources']);
  for (let i: number = 0; i < rawSources.length; i++) {
    const source: Record<string, UsageSummaryValue> | null = asRecord(rawSources[i] as UsageSummaryValue);
    if (source === null) {
      continue;
    }
    const fingerprint: Record<string, UsageSummaryValue> | null = asRecord(source['fingerprint']);
    sources.push({
      provider: fingerprint !== null ? asString(fingerprint['provider']) : '',
      status: asString(source['status']),
      distinctSessions: asNumber(source['distinctSessions']),
      message: asString(source['message']),
      refreshing: source['refreshing'] === true,
      malformedRecords: asNumber(source['malformedRecords']),
      resolvedHomePath: fingerprint !== null ? asString(fingerprint['resolvedHomePath']) : '',
    });
  }
  return {
    contractVersion: asNumber(record['contractVersion']),
    buckets: buckets,
    sources: sources,
  };
}

interface ProviderTotalsView {
  provider: string;
  costUsd: number;
  totalTokens: number;
  costShare: number;
  tokenShare: number;
}

interface ModelTotalsView {
  model: string;
  provider: string;
  costUsd: number;
  totalTokens: number;
  records: number;
  unpricedRecords: number;
  costShare: number;
  tokenShare: number;
}

interface SeriesSegmentView {
  provider: string;
  costUsd: number;
  totalTokens: number;
}

interface SeriesEntryView {
  key: string;
  costUsd: number;
  totalTokens: number;
  segments: SeriesSegmentView[];
}

interface MergedUsageView {
  costUsd: number;
  totalTokens: number;
  records: number;
  sessions: number;
  uncachedInputTokens: number;
  cachedInputTokens: number;
  cacheCreationTokens: number;
  outputTokens: number;
  reasoningTokens: number;
  unpricedShare: number;
  cacheSavingsUsd: number;
  categoryInput: number;
  categoryCacheRead: number;
  categoryCacheWrite: number;
  categoryOutput: number;
  categoryUnsplit: number;
  speedStandard: number;
  speedFast: number;
  speedUltrafast: number;
  speedPremium: number;
  providers: ProviderTotalsView[];
  models: ModelTotalsView[];
  daily: SeriesEntryView[];
  hourly: SeriesEntryView[];
  activeDailyPeriods: number;
  activeHourlyPeriods: number;
}

function bucketTokens(bucket: BucketView): number {
  // reasoningTokens is a subset of outputTokens and must not be added again.
  return bucket.uncachedInputTokens + bucket.cachedInputTokens + bucket.cacheCreationTokens + bucket.outputTokens;
}

function providerOrderIndex(provider: string): number {
  for (let i: number = 0; i < PROVIDER_ORDER.length; i++) {
    if (PROVIDER_ORDER[i] === provider) {
      return i;
    }
  }
  return PROVIDER_ORDER.length;
}

// packages/shared usageMerge.ts ownedContribution, single environment: a bucket
// counts only when its directory belongs to a source whose scan is not "missing".
// Buckets without a sourcePath follow the provider-level rule; buckets with one
// must match an owned directory exactly.
function ownedBuckets(buckets: BucketView[], sources: SourceView[]): BucketView[] {
  const ownedProviders: Set<string> = new Set();
  const ownedSources: Set<string> = new Set();
  for (let i: number = 0; i < sources.length; i++) {
    const source: SourceView = sources[i];
    if (source.status === 'missing') {
      continue;
    }
    ownedProviders.add(source.provider);
    ownedSources.add(`${source.provider}\u0000${source.resolvedHomePath}`);
  }
  const out: BucketView[] = [];
  for (let i: number = 0; i < buckets.length; i++) {
    const bucket: BucketView = buckets[i];
    const owned: boolean = bucket.sourcePath.length === 0
      ? ownedProviders.has(bucket.provider)
      : ownedSources.has(`${bucket.provider}\u0000${bucket.sourcePath}`);
    if (owned) {
      out.push(bucket);
    }
  }
  return out;
}

function aggregateUsage(data: SummaryData): MergedUsageView {
  const providerAcc: Map<string, number[]> = new Map(); // [costUsd, totalTokens]
  const modelAcc: Map<string, number[]> = new Map(); // [costUsd, totalTokens, records, unpricedRecords]
  const dailyAcc: Map<string, Map<string, number[]>> = new Map(); // day -> provider -> [costUsd, totalTokens]
  const hourlyAcc: Map<string, Map<string, number[]>> = new Map(); // hourStart -> provider -> [costUsd, totalTokens]

  let costUsd: number = 0;
  let uncachedInputTokens: number = 0;
  let cachedInputTokens: number = 0;
  let cacheCreationTokens: number = 0;
  let outputTokens: number = 0;
  let reasoningTokens: number = 0;
  let records: number = 0;
  let unpricedRecords: number = 0;
  let cacheSavingsUsd: number = 0;
  let categoryInput: number = 0;
  let categoryCacheRead: number = 0;
  let categoryCacheWrite: number = 0;
  let categoryOutput: number = 0;
  let speedFast: number = 0;
  let speedUltrafast: number = 0;
  let speedPremium: number = 0;
  const sessionsByProvider: Map<string, number> = new Map();

  for (let i: number = 0; i < data.sources.length; i++) {
    const source: SourceView = data.sources[i];
    if (source.status === 'missing') {
      continue;
    }
    const previous: number | undefined = sessionsByProvider.get(source.provider);
    const current: number = previous !== undefined ? previous : 0;
    sessionsByProvider.set(source.provider, current + source.distinctSessions);
  }

  const buckets: BucketView[] = ownedBuckets(data.buckets, data.sources);
  for (let i: number = 0; i < buckets.length; i++) {
    const bucket: BucketView = buckets[i];
    const tokens: number = bucketTokens(bucket);

    costUsd += bucket.costUsd;
    cacheSavingsUsd += bucket.cacheSavingsUsd;
    uncachedInputTokens += bucket.uncachedInputTokens;
    cachedInputTokens += bucket.cachedInputTokens;
    cacheCreationTokens += bucket.cacheCreationTokens;
    outputTokens += bucket.outputTokens;
    reasoningTokens += bucket.reasoningTokens;
    records += bucket.records;
    unpricedRecords += bucket.unpricedRecords;
    if (bucket.hasCategory) {
      categoryInput += bucket.categoryInput;
      categoryCacheRead += bucket.categoryCacheRead;
      categoryCacheWrite += bucket.categoryCacheWrite;
      categoryOutput += bucket.categoryOutput;
    }
    speedFast += bucket.fastCostUsd;
    speedUltrafast += bucket.ultrafastCostUsd;
    speedPremium += bucket.speedPremiumUsd;

    const providerTotals: number[] | undefined = providerAcc.get(bucket.provider);
    if (providerTotals === undefined) {
      providerAcc.set(bucket.provider, [bucket.costUsd, tokens]);
    } else {
      providerTotals[0] += bucket.costUsd;
      providerTotals[1] += tokens;
    }

    const modelKey: string = `${bucket.provider} ${bucket.model}`;
    const modelTotals: number[] | undefined = modelAcc.get(modelKey);
    if (modelTotals === undefined) {
      modelAcc.set(modelKey, [bucket.costUsd, tokens, bucket.records, bucket.unpricedRecords]);
    } else {
      modelTotals[0] += bucket.costUsd;
      modelTotals[1] += tokens;
      modelTotals[2] += bucket.records;
      modelTotals[3] += bucket.unpricedRecords;
    }

    // iOS mergeUsage: every owned bucket feeds the daily accumulator; buckets
    // carrying an hourStart additionally feed the hourly one.
    accumulateSeries(dailyAcc, bucket.day, bucket.provider, bucket.costUsd, tokens);
    if (bucket.hourStart.length > 0) {
      accumulateSeries(hourlyAcc, bucket.hourStart, bucket.provider, bucket.costUsd, tokens);
    }
  }

  const totalTokens: number = uncachedInputTokens + cachedInputTokens + cacheCreationTokens + outputTokens;

  let sessions: number = 0;
  sessionsByProvider.forEach((count: number, provider: string) => {
    sessions += count;
    if (count === 0) {
      return;
    }
    // Providers with owned sources appear in the list even when every bucket of
    // theirs was filtered out; mergeUsage pre-creates their totals entries.
    const existing: number[] | undefined = providerAcc.get(provider);
    if (existing === undefined) {
      providerAcc.set(provider, [0, 0]);
    }
  });

  const providers: ProviderTotalsView[] = [];
  providerAcc.forEach((totals: number[], provider: string) => {
    providers.push({
      provider: provider,
      costUsd: totals[0],
      totalTokens: totals[1],
      costShare: costUsd === 0 ? 0 : totals[0] / costUsd,
      tokenShare: totalTokens === 0 ? 0 : totals[1] / totalTokens,
    });
  });
  providers.sort((a: ProviderTotalsView, b: ProviderTotalsView): number => {
    return b.costUsd - a.costUsd || providerOrderIndex(a.provider) - providerOrderIndex(b.provider);
  });

  const models: ModelTotalsView[] = [];
  modelAcc.forEach((totals: number[], modelKey: string) => {
    const provider: string = modelKey.substring(0, modelKey.indexOf(' '));
    const model: string = modelKey.substring(modelKey.indexOf(' ') + 1);
    models.push({
      model: model,
      provider: provider,
      costUsd: totals[0],
      totalTokens: totals[1],
      records: totals[2],
      unpricedRecords: totals[3],
      costShare: costUsd === 0 ? 0 : totals[0] / costUsd,
      tokenShare: totalTokens === 0 ? 0 : totals[1] / totalTokens,
    });
  });
  models.sort((a: ModelTotalsView, b: ModelTotalsView): number => {
    return b.costUsd - a.costUsd || b.totalTokens - a.totalTokens;
  });

  const series: SeriesEntryView[] = [];
  const hourly: SeriesEntryView[] = [];
  let activeDailyPeriods: number = 0;
  let activeHourlyPeriods: number = 0;
  buildSeries(dailyAcc, series);
  buildSeries(hourlyAcc, hourly);
  for (let i: number = 0; i < series.length; i++) {
    if (series[i].totalTokens > 0) {
      activeDailyPeriods += 1;
    }
  }
  for (let i: number = 0; i < hourly.length; i++) {
    if (hourly[i].totalTokens > 0) {
      activeHourlyPeriods += 1;
    }
  }

  return {
    costUsd: costUsd,
    totalTokens: totalTokens,
    records: records,
    sessions: sessions,
    uncachedInputTokens: uncachedInputTokens,
    cachedInputTokens: cachedInputTokens,
    cacheCreationTokens: cacheCreationTokens,
    outputTokens: outputTokens,
    reasoningTokens: reasoningTokens,
    unpricedShare: records === 0 ? 0 : unpricedRecords / records,
    cacheSavingsUsd: cacheSavingsUsd,
    categoryInput: categoryInput,
    categoryCacheRead: categoryCacheRead,
    categoryCacheWrite: categoryCacheWrite,
    categoryOutput: categoryOutput,
    categoryUnsplit: Math.max(0, costUsd - categoryInput - categoryCacheRead - categoryCacheWrite - categoryOutput),
    speedStandard: Math.max(0, costUsd - speedFast - speedUltrafast),
    speedFast: speedFast,
    speedUltrafast: speedUltrafast,
    speedPremium: speedPremium,
    providers: providers,
    models: models,
    daily: series,
    hourly: hourly,
    activeDailyPeriods: activeDailyPeriods,
    activeHourlyPeriods: activeHourlyPeriods,
  };
}

// One series entry per accumulated key, segments ordered by the provider order
// shared usageMerge.ts keeps.
function accumulateSeries(
  accumulator: Map<string, Map<string, number[]>>,
  key: string,
  provider: string,
  costUsd: number,
  tokens: number,
): void {
  let byProvider: Map<string, number[]> | undefined = accumulator.get(key);
  if (byProvider === undefined) {
    byProvider = new Map<string, number[]>();
    accumulator.set(key, byProvider);
  }
  const segmentTotals: number[] | undefined = byProvider.get(provider);
  if (segmentTotals === undefined) {
    byProvider.set(provider, [costUsd, tokens]);
  } else {
    segmentTotals[0] += costUsd;
    segmentTotals[1] += tokens;
  }
}

function buildSeries(accumulator: Map<string, Map<string, number[]>>, out: SeriesEntryView[]): void {
  accumulator.forEach((byProvider: Map<string, number[]>, key: string) => {
    const segments: SeriesSegmentView[] = [];
    const orderedProviders: string[] = [];
    byProvider.forEach((_totals: number[], provider: string) => {
      orderedProviders.push(provider);
    });
    orderedProviders.sort((a: string, b: string): number => providerOrderIndex(a) - providerOrderIndex(b));
    let seriesCost: number = 0;
    let seriesTokens: number = 0;
    for (let i: number = 0; i < orderedProviders.length; i++) {
      const provider: string = orderedProviders[i];
      const totals: number[] | undefined = byProvider.get(provider);
      if (totals === undefined) {
        continue;
      }
      segments.push({ provider: provider, costUsd: totals[0], totalTokens: totals[1] });
      seriesCost += totals[0];
      seriesTokens += totals[1];
    }
    out.push({ key: key, costUsd: seriesCost, totalTokens: seriesTokens, segments: segments });
  });
  out.sort((a: SeriesEntryView, b: SeriesEntryView): number => a.key.localeCompare(b.key));
}

// ---------------------------------------------------------------------------
// Usage window construction; mirrors packages/shared usageFormat.ts makeWindow.
// ---------------------------------------------------------------------------

function localTimeZone(): string {
  try {
    const resolved: string = Intl.DateTimeFormat().resolvedOptions().timeZone;
    if (typeof resolved === 'string' && resolved.trim().length > 0) {
      return resolved;
    }
  } catch (_caught) {
    // Fall back to UTC when Intl timezone lookup is unavailable.
  }
  return 'UTC';
}

function localDayFormatter(timeZone: string): Intl.DateTimeFormat {
  const options: Intl.DateTimeFormatOptions = {
    timeZone: timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  };
  return new Intl.DateTimeFormat('en-CA', options);
}

function dayFromFormatter(formatter: Intl.DateTimeFormat, at: Date): string {
  const formatted: string = formatter.format(at);
  return formatted.length === 10 ? formatted : formatted.replace(/\//g, '-');
}

function dayFromParts(day: string, offsetDays: number): string {
  const parts: string[] = day.split('-');
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const dayOfMonth: number = Number(parts[2]);
  if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(dayOfMonth)) {
    return day;
  }
  // Calendar arithmetic in UTC; fixed millisecond subtraction crosses DST days incorrectly.
  const shifted: Date = new Date(Date.UTC(year, month - 1, dayOfMonth - offsetDays));
  return shifted.toISOString().slice(0, 10);
}

function buildUsageWindow(windowDays: number): UsageSummaryRequest {
  const timeZone: string = localTimeZone();
  const formatter: Intl.DateTimeFormat = localDayFormatter(timeZone);
  const now: Date = new Date();
  if (windowDays === 0) {
    const untilTimeMs: number = Math.floor(now.getTime() / MINUTE_MS) * MINUTE_MS;
    const untilDay: string = dayFromFormatter(formatter, new Date(untilTimeMs));
    let sinceTimeMs: number = untilTimeMs;
    for (let t: number = untilTimeMs; t >= untilTimeMs - 48 * HOUR_MS; t -= MINUTE_MS) {
      if (dayFromFormatter(formatter, new Date(t)) !== untilDay) {
        sinceTimeMs = Math.min(untilTimeMs, t + MINUTE_MS);
        break;
      }
      sinceTimeMs = t;
    }
    const request: UsageSummaryRequest = {
      sinceDay: untilDay,
      untilDay: untilDay,
      timeZone: timeZone,
      resolution: 'hour',
      sinceTime: new Date(sinceTimeMs).toISOString(),
      untilTime: new Date(untilTimeMs).toISOString(),
    };
    return request;
  }
  if (windowDays === 1) {
    const untilTimeMs: number = Math.floor(now.getTime() / MINUTE_MS) * MINUTE_MS;
    const sinceTimeMs: number = untilTimeMs - 24 * HOUR_MS;
    const request: UsageSummaryRequest = {
      sinceDay: dayFromFormatter(formatter, new Date(sinceTimeMs)),
      untilDay: dayFromFormatter(formatter, new Date(untilTimeMs)),
      timeZone: timeZone,
      resolution: 'hour',
      sinceTime: new Date(sinceTimeMs).toISOString(),
      untilTime: new Date(untilTimeMs).toISOString(),
    };
    return request;
  }
  const untilDay: string = dayFromFormatter(formatter, now);
  const request: UsageSummaryRequest = {
    sinceDay: dayFromParts(untilDay, windowDays - 1),
    untilDay: untilDay,
    timeZone: timeZone,
    resolution: 'day',
  };
  return request;
}

// ---------------------------------------------------------------------------
// Formatting; mirrors packages/shared usageFormat.ts.
// ---------------------------------------------------------------------------

function groupCommas(digits: string): string {
  const dotIndex: number = digits.indexOf('.');
  const integerPart: string = dotIndex < 0 ? digits : digits.substring(0, dotIndex);
  const fractionPart: string = dotIndex < 0 ? '' : digits.substring(dotIndex);
  let grouped: string = '';
  const count: number = integerPart.length;
  for (let i: number = 0; i < count; i++) {
    if (i > 0 && (count - i) % 3 === 0) {
      grouped += ',';
    }
    grouped += integerPart.charAt(i);
  }
  return grouped + fractionPart;
}

function formatUsd(value: number): string {
  return `$${groupCommas(value.toFixed(2))}`;
}

const TOKEN_SUFFIXES: string[] = ['K', 'M', 'B', 'T'];

function trimScaled(value: number): string {
  const abs: number = Math.abs(value);
  const digits: number = abs >= 100 ? 0 : abs >= 10 ? 1 : 2;
  // Same rule as usageFormat.ts trim: drop a whole zero fraction ("2.00" ->
  // "2") but keep significant trailing zeros ("2.50" stays "2.50").
  return value.toFixed(digits).replace(/\.0+$/, '');
}

function formatTokens(value: number): string {
  if (Math.abs(Math.round(value)) < 1e3) {
    return groupCommas(`${Math.round(value)}`);
  }
  let scaled: number = value / 1e3;
  let unit: number = 0;
  // Choose the unit after rounding, so 999,999 reads 1M rather than 1000K.
  while (Math.abs(Number(trimScaled(scaled))) >= 1e3 && unit < TOKEN_SUFFIXES.length - 1) {
    scaled /= 1e3;
    unit += 1;
  }
  return `${trimScaled(scaled)}${TOKEN_SUFFIXES[unit]}`;
}

function formatCount(value: number): string {
  return groupCommas(`${Math.round(value)}`);
}

function formatPercent(share: number, digits: number = 1): string {
  const percent: number = share * 100;
  const smallest: number = Math.pow(10, -digits);
  if (percent > 0 && percent < smallest) {
    return `<${smallest.toFixed(digits)}%`;
  }
  return `${percent.toFixed(digits)}%`;
}

const MONTHS: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

function formatDayShort(day: string): string {
  const parts: string[] = day.split('-');
  const month: number = Number(parts[1]);
  const dayOfMonth: number = Number(parts[2]);
  if (!Number.isFinite(month) || !Number.isFinite(dayOfMonth) || month < 1 || month > 12) {
    return day;
  }
  return `${MONTHS[month - 1]} ${dayOfMonth}`;
}

function formatHourLabel(hourStart: string, timeZone: string): string {
  const at: Date = new Date(hourStart);
  if (Number.isNaN(at.getTime())) {
    return hourStart;
  }
  try {
    const options: Intl.DateTimeFormatOptions = { timeZone: timeZone, hour: 'numeric', hour12: true };
    return new Intl.DateTimeFormat('en-US', options).format(at);
  } catch (_caught) {
    const hourIndex: number = hourStart.indexOf('T');
    return hourIndex >= 0 ? `${hourStart.substring(hourIndex + 1, hourIndex + 3)}:00` : hourStart;
  }
}

/** Only http(s) links are handed to the system browser. */
function openableLink(url: string): boolean {
  return url.startsWith('https://') || url.startsWith('http://');
}

function formatResetCountdown(resetsAt: string, now: number): string | null {
  const at: number = Date.parse(resetsAt);
  if (!Number.isFinite(at)) {
    return null;
  }
  const remainingMs: number = at - now;
  if (remainingMs <= 0) {
    return 'resets now';
  }
  if (remainingMs < 90_000) {
    return 'Resets momentarily';
  }
  const days: number = Math.floor(remainingMs / DAY_MS);
  const hours: number = Math.floor((remainingMs % DAY_MS) / HOUR_MS);
  const minutes: number = Math.floor((remainingMs % HOUR_MS) / MINUTE_MS);
  if (days > 0) {
    return `${days}d ${hours}h`;
  }
  if (hours > 0) {
    return `${hours}h ${minutes}m`;
  }
  return `${minutes}m`;
}

// ---------------------------------------------------------------------------
// Limits parsing (contracts/providerUsageLimits.ts ServerProviderUsageLimits).
// ---------------------------------------------------------------------------

interface LimitWindowView {
  id: string;
  kind: string;
  label: string;
  usedPercent: number;
  resetsAt: string;
  windowDurationMins: number;
  remaining: number;
}

interface LimitProviderView {
  key: string;
  title: string;
  accentColor: string;
  windows: LimitWindowView[];
  unavailableMessage: string;
  zeroSpendCap: boolean;
  resetCredits: number;
  externalLabel: string;
  externalUrl: string;
}

function limitKindOrder(kind: string): number {
  if (kind === 'session') {
    return 0;
  }
  if (kind === 'weekly') {
    return 1;
  }
  if (kind === 'monthly') {
    return 2;
  }
  return 3;
}

function clampPercent(value: number): number {
  return Math.max(0, Math.min(100, value));
}

function parseLimitWindows(entry: Record<string, UsageSummaryValue>): LimitWindowView[] {
  const windows: LimitWindowView[] = [];
  const rawWindows: object[] = asArray(entry['windows']);
  for (let i: number = 0; i < rawWindows.length; i++) {
    const window: Record<string, UsageSummaryValue> | null = asRecord(rawWindows[i] as UsageSummaryValue);
    if (window === null) {
      continue;
    }
    const id: string = asString(window['id']);
    if (id.length === 0) {
      continue;
    }
    const usedPercent: number = clampPercent(asNumber(window['usedPercent']));
    windows.push({
      id: id,
      kind: asString(window['kind']),
      label: asString(window['label']),
      usedPercent: usedPercent,
      resetsAt: asString(window['resetsAt']),
      windowDurationMins: asNumber(window['windowDurationMins']),
      remaining: Math.round(100 - usedPercent),
    });
  }
  windows.sort((a: LimitWindowView, b: LimitWindowView): number => limitKindOrder(a.kind) - limitKindOrder(b.kind));
  return windows;
}

function parseLimitProvider(entry: ProviderUsageLimitsEntry): LimitProviderView | null {
  if (entry.usageLimits === null) {
    return null;
  }
  const limits: Record<string, UsageSummaryValue> = entry.usageLimits;
  const kind: string = usageProviderKindFromDriver(entry.driver);
  const driverTitle: string = kind.length > 0 ? providerLabelOfKind(kind) : entry.driver;
  const title: string = entry.displayName.length > 0 ? entry.displayName : driverTitle;
  let accent: string = kind.length > 0 ? providerColor(kind) : '#8b8b8b';
  if (entry.accentColor.length > 0 && entry.accentColor.charAt(0) === '#') {
    accent = entry.accentColor;
  }

  let unavailableMessage: string = '';
  const unavailable: Record<string, UsageSummaryValue> | null = asRecord(limits['unavailable']);
  if (unavailable !== null) {
    const message: string = asString(unavailable['message']);
    const reason: string = asString(unavailable['reason']);
    unavailableMessage = message.length > 0 ? message : reason.length > 0 ? `Limits unavailable (${reason})` : 'Limits unavailable';
  }

  let resetCredits: number = 0;
  const credits: Record<string, UsageSummaryValue> | null = asRecord(limits['resetCredits']);
  if (credits !== null) {
    resetCredits = Math.max(0, Math.round(asNumber(credits['availableCount'])));
  }

  let externalLabel: string = '';
  let externalUrl: string = '';
  const external: Record<string, UsageSummaryValue> | null = asRecord(limits['externalUsage']);
  if (external !== null) {
    externalLabel = asString(external['label']);
    externalUrl = asString(external['url']);
  }

  const windows: LimitWindowView[] = parseLimitWindows(limits);
  const zeroSpendCap: boolean = asBool(limits['zeroSpendCap']);
  if (windows.length === 0 && !zeroSpendCap && unavailableMessage.length === 0 && externalUrl.length === 0) {
    return null;
  }

  const view: LimitProviderView = {
    key: entry.instanceId,
    title: title,
    accentColor: accent,
    windows: windows,
    unavailableMessage: unavailableMessage,
    zeroSpendCap: zeroSpendCap,
    resetCredits: resetCredits,
    externalLabel: externalLabel,
    externalUrl: externalUrl,
  };
  return view;
}

function parseLimitProviders(entries: ProviderUsageLimitsEntry[]): LimitProviderView[] {
  const out: LimitProviderView[] = [];
  for (let i: number = 0; i < entries.length; i++) {
    const view: LimitProviderView | null = parseLimitProvider(entries[i]);
    if (view !== null) {
      out.push(view);
    }
  }
  out.sort((a: LimitProviderView, b: LimitProviderView): number => a.title.localeCompare(b.title));
  return out;
}

// packages/shared/usageLimits.ts elapsedShare / paceOfShares / paceRemainingPercent.
function elapsedShare(window: LimitWindowView, now: number): number | null {
  if (window.resetsAt.length === 0 || window.windowDurationMins <= 0) {
    return null;
  }
  const at: number = Date.parse(window.resetsAt);
  if (!Number.isFinite(at)) {
    return null;
  }
  const length: number = window.windowDurationMins * MINUTE_MS;
  if (length <= 0) {
    return null;
  }
  return Math.max(0, Math.min(1, (length - (at - now)) / length));
}

function paceText(window: LimitWindowView, now: number): string | null {
  const elapsed: number | null = elapsedShare(window, now);
  if (elapsed === null) {
    return null;
  }
  const gap: number = window.usedPercent - elapsed * 100;
  if (gap > 5) {
    return 'Ahead of pace';
  }
  if (gap < -5) {
    return 'Under pace';
  }
  return 'On pace';
}

function paceTimeLeftPercent(window: LimitWindowView, now: number): number | null {
  const elapsed: number | null = elapsedShare(window, now);
  return elapsed === null ? null : Math.round((1 - elapsed) * 100);
}

// ---------------------------------------------------------------------------
// Chart bar view models.
// ---------------------------------------------------------------------------

interface ChartSegmentView {
  color: string;
  heightVp: number;
}

interface ChartBarView {
  key: string;
  total: number;
  segments: ChartSegmentView[];
}

interface ShareSegmentView {
  label: string;
  value: number;
  color: string;
}

interface MetricCellView {
  label: string;
  value: string;
  detail: string;
}

function enumerateDays(sinceDay: string, untilDay: string): string[] {
  const days: string[] = [];
  const start: number = Date.parse(`${sinceDay}T00:00:00Z`);
  const end: number = Date.parse(`${untilDay}T00:00:00Z`);
  if (Number.isNaN(start) || Number.isNaN(end) || end < start) {
    return days;
  }
  for (let cursor: number = start; cursor <= end; cursor += DAY_MS) {
    days.push(new Date(cursor).toISOString().slice(0, 10));
  }
  return days;
}

function enumerateHourStarts(sinceTime: string, untilTime: string): string[] {
  const starts: string[] = [];
  const start: number = Date.parse(sinceTime);
  const end: number = Date.parse(untilTime);
  if (Number.isNaN(start) || Number.isNaN(end) || end <= start) {
    return starts;
  }
  for (let cursor: number = start; cursor < end; cursor += HOUR_MS) {
    starts.push(new Date(cursor).toISOString());
  }
  return starts;
}

// ---------------------------------------------------------------------------
// UsageView component.
// ---------------------------------------------------------------------------

@Component
export struct UsageView {
  /** The mounted owner supplies the connected store; without it the page shows an empty state. */
  store: UsageStore | null = null;
  @Prop showHeader: boolean = true;

  // iOS UsageRouteScreen: a standalone route opens on Limits with a 30d window.
  @State viewTab: string = 'limits';
  @State windowDays: number = 30;

  @State usageLoading: boolean = false;
  @State usageError: string = '';
  @State merged: MergedUsageView | null = null;
  @State chartBars: ChartBarView[] = [];
  @State chartFirstLabel: string = '';
  @State chartLastLabel: string = '';
  @State chartHourly: boolean = false;
  @State contractNote: string = '';
  @State sourceNotes: string[] = [];

  @State limitsLoading: boolean = false;
  @State limitsError: string = '';
  @State limitProviders: LimitProviderView[] = [];
  @State limitsLoaded: boolean = false;
  /** Drives the reset countdown and the pace tick; advances once a minute. */
  @State nowMs: number = Date.now();

  @State pullRefreshing: boolean = false;
  private usageRequestId: number = 0;
  private lastUsageRequest: UsageSummaryRequest | null = null;
  private clockTimer: number = -1;

  aboutToAppear(): void {
    this.nowMs = Date.now();
    this.startClock();
    this.loadForTab();
  }

  aboutToDisappear(): void {
    this.stopClock();
  }

  private startClock(): void {
    this.stopClock();
    this.clockTimer = setInterval((): void => {
      this.nowMs = Date.now();
    }, MINUTE_MS);
  }

  private stopClock(): void {
    if (this.clockTimer >= 0) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  private isCostMetric(): boolean {
    return this.viewTab !== 'tokens';
  }

  private loadForTab(): void {
    if (this.viewTab === 'limits') {
      if (!this.limitsLoaded) {
        this.loadLimits(false);
      }
      return;
    }
    if (this.merged === null) {
      this.loadUsage();
      return;
    }
    // Same merged data, different metric: rebuild the chart bars for it.
    this.rebuildChart();
  }

  private selectTab(tab: string): void {
    if (this.viewTab === tab) {
      return;
    }
    this.viewTab = tab;
    this.loadForTab();
  }

  private selectWindow(option: string): void {
    const days: number = Number(option);
    if (!Number.isFinite(days) || days === this.windowDays) {
      return;
    }
    this.windowDays = days;
    if (this.viewTab !== 'limits') {
      this.loadUsage();
    }
  }

  private windowLabel(option: string): string {
    if (option === '0') {
      return 'Today';
    }
    if (option === '1') {
      return '24h';
    }
    return `${option}d`;
  }

  private viewTabLabel(option: string): string {
    if (option === 'cost') {
      return 'Cost';
    }
    if (option === 'tokens') {
      return 'Tokens';
    }
    return 'Limits';
  }

  private async loadUsage(): Promise<void> {
    const store: UsageStore | null = this.store;
    if (store === null) {
      this.merged = null;
      this.chartBars = [];
      this.usageError = 'Connect an environment to see usage.';
      return;
    }
    const requestId: number = this.usageRequestId + 1;
    this.usageRequestId = requestId;
    this.usageLoading = true;
    this.usageError = '';
    try {
      const request: UsageSummaryRequest = buildUsageWindow(this.windowDays);
      this.lastUsageRequest = request;
      this.chartHourly = this.windowDays === 0 || this.windowDays === 1;
      let summary: UsageSummary = await store.getUsageSummary(request);
      // packages/client-runtime state/server.ts usageSummary: a reply whose sources
      // are still refreshing is provisional; follow with one read that waits.
      if (summaryHasRefreshingSources(summary)) {
        request.awaitRefresh = true;
        summary = await store.getUsageSummary(request);
      }
      if (requestId !== this.usageRequestId) {
        return;
      }
      this.applySummary(summary);
    } catch (caught) {
      if (requestId === this.usageRequestId) {
        this.merged = null;
        this.chartBars = [];
        this.usageError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (requestId === this.usageRequestId) {
        this.usageLoading = false;
      }
    }
  }

  private applySummary(summary: UsageSummary): void {
    const data: SummaryData = parseSummary(summary);
    this.contractNote = contractMismatchNote(data.contractVersion);
    this.sourceNotes = buildSourceNotes(data);
    this.merged = aggregateUsage(data);
    this.rebuildChart();
  }

  private rebuildChart(): void {
    const merged: MergedUsageView | null = this.merged;
    if (merged === null) {
      this.chartBars = [];
      return;
    }
    const hourly: boolean = this.chartHourly;
    const costMetric: boolean = this.isCostMetric();
    const series: SeriesEntryView[] = hourly ? merged.hourly : merged.daily;
    const seriesMap: Map<string, SeriesEntryView> = new Map();
    for (let i: number = 0; i < series.length; i++) {
      seriesMap.set(series[i].key, series[i]);
    }
    const keys: string[] = this.enumeratedChartKeys();
    if (keys.length > 0) {
      if (hourly) {
        const timeZone: string = this.lastUsageRequest !== null ? this.lastUsageRequest.timeZone : localTimeZone();
        this.chartFirstLabel = formatHourLabel(keys[0], timeZone);
        this.chartLastLabel = formatHourLabel(keys[keys.length - 1], timeZone);
      } else {
        this.chartFirstLabel = formatDayShort(keys[0]);
        this.chartLastLabel = formatDayShort(keys[keys.length - 1]);
      }
    } else {
      this.chartFirstLabel = '';
      this.chartLastLabel = '';
    }
    const bars: ChartBarView[] = [];
    let maxTotal: number = 0;
    for (let i: number = 0; i < keys.length; i++) {
      const entry: SeriesEntryView | undefined = seriesMap.get(keys[i]);
      const total: number = entry !== undefined ? (costMetric ? entry.costUsd : entry.totalTokens) : 0;
      if (total > maxTotal) {
        maxTotal = total;
      }
      bars.push({
        key: keys[i],
        total: total,
        segments: [],
      });
    }
    for (let i: number = 0; i < bars.length; i++) {
      const bar: ChartBarView = bars[i];
      const entry: SeriesEntryView | undefined = seriesMap.get(bar.key);
      if (entry === undefined || maxTotal <= 0) {
        continue;
      }
      const segments: ChartSegmentView[] = [];
      const entrySegments: SeriesSegmentView[] = entry.segments;
      for (let j: number = 0; j < entrySegments.length; j++) {
        const segment: SeriesSegmentView = entrySegments[j];
        const amount: number = costMetric ? segment.costUsd : segment.totalTokens;
        if (amount <= 0) {
          continue;
        }
        const heightVp: number = Math.max(1, Math.round((amount / maxTotal) * CHART_HEIGHT));
        segments.push({ color: providerColor(segment.provider), heightVp: heightVp });
      }
      if (segments.length > 0) {
        bar.segments = segments;
      }
    }
    this.chartBars = bars;
  }

  private enumeratedChartKeys(): string[] {
    const request: UsageSummaryRequest | null = this.lastUsageRequest;
    const merged: MergedUsageView | null = this.merged;
    const fallbackKeys: string[] = merged !== null
      ? (this.chartHourly ? merged.hourly : merged.daily).map((entry: SeriesEntryView) => entry.key)
      : [];
    if (request === null) {
      return fallbackKeys;
    }
    if (this.chartHourly) {
      const sinceTime: string = request.sinceTime !== undefined ? request.sinceTime : '';
      const untilTime: string = request.untilTime !== undefined ? request.untilTime : '';
      if (sinceTime.length > 0 && untilTime.length > 0) {
        return enumerateHourStarts(sinceTime, untilTime);
      }
      return fallbackKeys;
    }
    return enumerateDays(request.sinceDay, request.untilDay);
  }

  private async loadLimits(refresh: boolean): Promise<void> {
    const store: UsageStore | null = this.store;
    if (store === null) {
      this.limitProviders = [];
      this.limitsError = 'Connect an environment to see limits.';
      this.limitsLoaded = true;
      return;
    }
    this.limitsLoading = true;
    this.limitsError = '';
    try {
      const entries: ProviderUsageLimitsEntry[] = refresh
        ? await store.refreshProviderUsageLimits()
        : await store.getProviderUsageLimits();
      if (store !== this.store) {
        return;
      }
      this.limitProviders = parseLimitProviders(entries);
      const context = this.getUIContext().getHostContext();
      if (context !== undefined) {
        let remaining: number = Number.NaN;
        for (const provider of this.limitProviders) {
          for (const window of provider.windows) {
            remaining = Number.isFinite(remaining) ? Math.min(remaining, window.remaining) : window.remaining;
          }
        }
        writeWidgetLimit(context, remaining);
      }
      this.nowMs = Date.now();
      this.limitsLoaded = true;
    } catch (caught) {
      this.limitsError = formatErrorMessage(caught as Object);
      this.limitsLoaded = true;
    } finally {
      this.limitsLoading = false;
    }
  }

  private async onPullRefresh(): Promise<void> {
    if (this.pullRefreshing) {
      return;
    }
    this.pullRefreshing = true;
    try {
      if (this.viewTab === 'limits') {
        await this.loadLimits(true);
      } else {
        await this.loadUsage();
      }
    } finally {
      this.pullRefreshing = false;
    }
  }

  private async openExternalUsage(url: string): Promise<void> {
    if (!openableLink(url)) {
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(url, { appLinkingOnly: false });
    } catch (_caught) {
      this.getUIContext().getPromptAction().showToast({ message: 'Could not open the usage page' });
    }
  }

  private metricCells(): MetricCellView[] {
    const merged: MergedUsageView = this.merged as MergedUsageView;
    const hourly: boolean = this.chartHourly;
    const activePeriods: number = hourly ? merged.activeHourlyPeriods : merged.activeDailyPeriods;
    const observedInput: number = merged.uncachedInputTokens + merged.cachedInputTokens;
    const cachedShare: number = observedInput === 0 ? 0 : merged.cachedInputTokens / observedInput;
    const periodAverage: number = activePeriods === 0 ? 0 : merged.totalTokens / activePeriods;
    const cells: MetricCellView[] = [
      {
        label: 'Processed tokens',
        value: formatTokens(merged.totalTokens),
        detail: `${formatTokens(periodAverage)} per active ${hourly ? 'hour' : 'day'}`,
      },
      {
        label: 'Cache savings',
        value: formatUsd(merged.cacheSavingsUsd),
        detail:
          merged.costUsd > 0
            ? `${(merged.cacheSavingsUsd / merged.costUsd).toFixed(1)}x the raw cost`
            : 'vs full input rates',
      },
      {
        label: 'Cached input',
        value: formatTokens(merged.cachedInputTokens),
        detail: `${formatPercent(cachedShare)} of observed input`,
      },
      {
        label: 'Uncached input',
        value: formatTokens(merged.uncachedInputTokens),
        detail: `${formatTokens(merged.cacheCreationTokens)} cache writes`,
      },
      {
        label: 'Output',
        value: formatTokens(merged.outputTokens),
        detail: `incl. ${formatTokens(merged.reasoningTokens)} reasoning`,
      },
      {
        label: 'Unpriced',
        value: formatPercent(merged.unpricedShare),
        detail: 'of records, excluded from cost',
      },
    ];
    return cells;
  }

  private shareSegments(): ShareSegmentView[] {
    const merged: MergedUsageView = this.merged as MergedUsageView;
    const segments: ShareSegmentView[] = [
      { label: 'Input', value: merged.categoryInput, color: mixColor('input') },
      { label: 'Cache read', value: merged.categoryCacheRead, color: mixColor('cacheRead') },
      { label: 'Cache write', value: merged.categoryCacheWrite, color: mixColor('cacheWrite') },
      { label: 'Output', value: merged.categoryOutput, color: mixColor('output') },
    ];
    // Reported cost with no rates to split it, or from older servers. Below a
    // cent it is rounding, not usage.
    if (merged.categoryUnsplit >= 0.005) {
      segments.push({ label: 'Other', value: merged.categoryUnsplit, color: mixColor('other') });
    }
    const visible: ShareSegmentView[] = [];
    for (let i: number = 0; i < segments.length; i++) {
      if (segments[i].value > 0) {
        visible.push(segments[i]);
      }
    }
    return visible;
  }

  private speedSegments(): ShareSegmentView[] {
    const merged: MergedUsageView = this.merged as MergedUsageView;
    const segments: ShareSegmentView[] = [
      { label: 'Standard', value: merged.speedStandard, color: mixColor('standard') },
      { label: 'Fast', value: merged.speedFast, color: mixColor('fast') },
      { label: 'Ultrafast', value: merged.speedUltrafast, color: mixColor('ultrafast') },
    ];
    const visible: ShareSegmentView[] = [];
    for (let i: number = 0; i < segments.length; i++) {
      if (segments[i].value > 0) {
        visible.push(segments[i]);
      }
    }
    return visible;
  }

  private orderedProviders(): ProviderTotalsView[] {
    const merged: MergedUsageView = this.merged as MergedUsageView;
    const costMetric: boolean = this.isCostMetric();
    const ordered: ProviderTotalsView[] = merged.providers.slice();
    ordered.sort((a: ProviderTotalsView, b: ProviderTotalsView): number => {
      if (costMetric) {
        return b.costUsd - a.costUsd;
      }
      return b.totalTokens - a.totalTokens;
    });
    return ordered;
  }

  private orderedModels(): ModelTotalsView[] {
    const merged: MergedUsageView = this.merged as MergedUsageView;
    const costMetric: boolean = this.isCostMetric();
    const ordered: ModelTotalsView[] = merged.models.slice();
    ordered.sort((a: ModelTotalsView, b: ModelTotalsView): number => {
      if (costMetric) {
        return b.costUsd - a.costUsd || b.totalTokens - a.totalTokens;
      }
      return b.totalTokens - a.totalTokens || b.costUsd - a.costUsd;
    });
    return ordered;
  }

  private modelCostUnknown(model: ModelTotalsView): boolean {
    return model.records > 0 && model.unpricedRecords >= model.records;
  }

  build() {
    Column() {
      if (this.showHeader) {
        Text('Usage')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%')
          .padding({ left: 20, right: 20, top: 14, bottom: 6 });
      }

      // View tabs: Cost / Tokens / Limits.
      Column() {
        Row({ space: 2 }) {
          ForEach(VIEW_TAB_OPTIONS, (option: string) => {
            Text(this.viewTabLabel(option))
              .fontSize(13)
              .fontWeight(this.viewTab === option ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.viewTab === option ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.viewTab === option ? IosTheme.CARD_BG : Color.Transparent)
              .borderRadius(7)
              .padding({ top: 5, bottom: 5 })
              .layoutWeight(1)
              .onClick(() => {
                this.selectTab(option);
              });
          }, (option: string) => option)
        }
        .backgroundColor(IosTheme.SUBTLE_BG)
        .borderRadius(9)
        .padding(2)
        .width('100%')

        if (this.viewTab !== 'limits') {
          Row({ space: 2 }) {
            ForEach(WINDOW_OPTIONS, (option: string) => {
              Text(this.windowLabel(option))
                .fontSize(13)
                .fontWeight(this.windowDays === Number(option) ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.windowDays === Number(option) ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
                .textAlign(TextAlign.Center)
                .backgroundColor(this.windowDays === Number(option) ? IosTheme.CARD_BG : Color.Transparent)
                .borderRadius(7)
                .padding({ top: 5, bottom: 5 })
                .layoutWeight(1)
                .onClick(() => {
                  this.selectWindow(option);
                });
            }, (option: string) => option)
          }
          .backgroundColor(IosTheme.SUBTLE_BG)
          .borderRadius(9)
          .padding(2)
          .margin({ top: 8 })
          .width('100%')
        }
      }
      .padding({ left: 20, right: 20 })
      .width('100%')

      Refresh({ refreshing: $$this.pullRefreshing }) {
        Scroll() {
          Column() {
            if (this.viewTab === 'limits') {
              this.LimitsContent();
            } else {
              this.UsageContent();
            }
          }
          .padding({ left: 20, right: 20, top: 14, bottom: 28 })
          .width('100%')
        }
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .layoutWeight(1)
      .onRefreshing(() => {
        this.onPullRefresh();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
  }

  @Builder
  private UsageContent() {
    if (this.store === null) {
      this.CenteredNote('Connect an environment to see usage.');
    } else if (this.usageError.length > 0 && this.merged === null) {
      this.CenteredNote(this.usageError);
    } else if (this.merged === null) {
      Column() {
        LoadingProgress()
          .width(28)
          .height(28)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Scanning provider transcripts…')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .margin({ top: 10 });
      }
      .width('100%')
      .padding({ top: 64, bottom: 64 })
      .alignItems(HorizontalAlign.Center)
    } else {
      if (this.usageError.length > 0) {
        Text(this.usageError)
          .fontSize(13)
          .fontColor(IosTheme.WARNING_FG)
          .width('100%')
          .margin({ bottom: 8 });
      }
      if (this.contractNote.length > 0) {
        Text(this.contractNote)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%')
          .margin({ bottom: 8 });
      }
      ForEach(this.sourceNotes, (note: string) => {
        Text(note)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%')
          .margin({ bottom: 4 });
      }, (note: string) => note)

      this.SummaryCard();
      this.ChartCard();
      if ((this.merged as MergedUsageView).providers.length > 0) {
        this.ProvidersCard();
      }
      this.TotalsCard();
      if ((this.merged as MergedUsageView).costUsd > 0) {
        this.CostMixCard();
      }
      if ((this.merged as MergedUsageView).models.length > 0) {
        this.ModelsCard();
      }
    }
  }

  @Builder
  private SummaryCard() {
    Column({ space: 2 }) {
      Text(this.isCostMetric() ? 'Raw token cost' : 'Processed tokens')
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
      Text(this.isCostMetric() ? `${formatUsd((this.merged as MergedUsageView).costUsd)}*` : formatTokens((this.merged as MergedUsageView).totalTokens))
        .fontSize(34)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%');
      Text(this.isCostMetric() ? '* if billed at full API rate' : `Across ${formatCount((this.merged as MergedUsageView).sessions)} sessions`)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  @Builder
  private ChartCard() {
    Column({ space: 10 }) {
      if (this.chartBars.length === 0 || !this.chartHasActivity()) {
        Column() {
          Text('No activity in this window.')
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .height(CHART_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Row({ space: 1 }) {
          ForEach(this.chartBars, (bar: ChartBarView) => {
            Column() {
              ForEach(bar.segments, (segment: ChartSegmentView, index: number) => {
                Column()
                  .width('100%')
                  .height(segment.heightVp)
                  .backgroundColor(segment.color)
                  .borderRadius(index === bar.segments.length - 1
                    ? { topLeft: 2, topRight: 2, bottomLeft: 0, bottomRight: 0 }
                    : { topLeft: 0, topRight: 0, bottomLeft: 0, bottomRight: 0 });
              }, (segment: ChartSegmentView, index: number) => `${index}:${segment.heightVp}:${segment.color}`)
            }
            .width('100%')
            .height(CHART_HEIGHT)
            .justifyContent(FlexAlign.End)
            .alignItems(HorizontalAlign.Center)
          }, (bar: ChartBarView) => `${bar.key}:${bar.total}`)
        }
        .width('100%')
        .height(CHART_HEIGHT)
      }

      Row() {
        Text(this.chartFirstLabel)
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY);
        Blank();
        Text(this.chartLastLabel)
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY);
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        ForEach(this.orderedProviders(), (provider: ProviderTotalsView) => {
          Row({ space: 6 }) {
            Column()
              .width(8)
              .height(8)
              .borderRadius(4)
              .backgroundColor(providerColor(provider.provider));
            Text(providerLabelOfKind(provider.provider))
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          .alignItems(VerticalAlign.Center)
          .margin({ right: 14, bottom: 2 });
        }, (provider: ProviderTotalsView) => provider.provider)
      }
      .width('100%')
    }
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  private chartHasActivity(): boolean {
    for (let i: number = 0; i < this.chartBars.length; i++) {
      if (this.chartBars[i].total > 0) {
        return true;
      }
    }
    return false;
  }

  @Builder
  private ProvidersCard() {
    Column() {
      Text('Providers')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .padding({ bottom: 6 });
      ForEach(this.orderedProviders(), (provider: ProviderTotalsView, index: number) => {
        if (index > 0) {
          Divider()
            .strokeWidth(0.5)
            .color(IosTheme.BORDER_SUBTLE);
        }
        Column({ space: 6 }) {
          Row() {
            Row({ space: 8 }) {
              Column()
                .width(10)
                .height(10)
                .borderRadius(5)
                .backgroundColor(providerColor(provider.provider));
              Text(providerLabelOfKind(provider.provider))
                .fontSize(16)
                .fontColor(IosTheme.FOREGROUND);
            }
            .alignItems(VerticalAlign.Center);
            Blank();
            Text(this.isCostMetric() ? formatUsd(provider.costUsd) : formatTokens(provider.totalTokens))
              .fontSize(16)
              .fontColor(IosTheme.FOREGROUND);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row() {
            Column()
              .height(4)
              .borderRadius(2)
              .backgroundColor(providerColor(provider.provider))
              .layoutWeight(this.providerShareValue(provider));
            Column()
              .height(4)
              .layoutWeight(Math.max(1 - this.providerShareValue(provider), 0));
          }
          .width('100%')

          Text(this.providerShareText(provider))
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
        }
        .padding({ top: 10, bottom: 10 });
      }, (provider: ProviderTotalsView) => `${provider.provider}:${provider.costUsd}:${provider.totalTokens}`)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  private providerShareValue(provider: ProviderTotalsView): number {
    return Math.max(this.isCostMetric() ? provider.costShare : provider.tokenShare, 0);
  }

  private providerShareText(provider: ProviderTotalsView): string {
    const share: number = this.isCostMetric() ? provider.costShare : provider.tokenShare;
    if (this.isCostMetric()) {
      return `${formatPercent(share)} of cost · ${formatTokens(provider.totalTokens)} tokens`;
    }
    return `${formatPercent(share)} of tokens · ${formatUsd(provider.costUsd)}`;
  }

  @Builder
  private TotalsCard() {
    Column() {
      Text('Totals')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .padding({ bottom: 6 });
      ForEach(this.metricCells(), (cell: MetricCellView, index: number) => {
        if (index % 2 === 0) {
          Row() {
            this.MetricCellBox(cell);
            if (index + 1 < this.metricCells().length) {
              this.MetricCellBox(this.metricCells()[index + 1]);
            } else {
              Column()
                .layoutWeight(1);
            }
          }
          .width('100%');
        }
      }, (cell: MetricCellView, index: number) => `${index}:${cell.value}:${cell.detail}`)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  @Builder
  private MetricCellBox(cell: MetricCellView) {
    Column({ space: 2 }) {
      Text(cell.label)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      Text(cell.value)
        .fontSize(19)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND);
      Text(cell.detail)
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_TERTIARY);
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
    .padding({ top: 8, bottom: 8 });
  }

  @Builder
  private CostMixCard() {
    Column() {
      Text('Cost')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .padding({ bottom: 6 });
      this.ShareBar('By type', '', this.shareSegments());
      if ((this.merged as MergedUsageView).speedFast + (this.merged as MergedUsageView).speedUltrafast > 0) {
        Divider()
          .strokeWidth(0.5)
          .color(IosTheme.BORDER_SUBTLE)
          .margin({ top: 10, bottom: 10 });
        this.ShareBar(
          'By speed',
          `${formatUsd((this.merged as MergedUsageView).speedPremium)} premium`,
          this.speedSegments(),
        );
      }
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  @Builder
  private ShareBar(label: string, aside: string, segments: ShareSegmentView[]) {
    Column({ space: 8 }) {
      Row() {
        Text(label)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED);
        Blank();
        if (aside.length > 0) {
          Text(aside)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
      }
      .width('100%')

      if (segments.length > 0) {
        Row({ space: 2 }) {
          ForEach(segments, (segment: ShareSegmentView) => {
            Column()
              .height(8)
              .borderRadius(3)
              .backgroundColor(segment.color)
              .layoutWeight(Math.max(segment.value, 0.0001));
          }, (segment: ShareSegmentView) => `${segment.label}:${segment.value}`)
        }
        .width('100%')

        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          ForEach(segments, (segment: ShareSegmentView) => {
            Row({ space: 6 }) {
              Column()
                .width(8)
                .height(8)
                .borderRadius(2)
                .backgroundColor(segment.color);
              Text(segment.label)
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED);
              Text(formatUsd(segment.value))
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND);
            }
            .alignItems(VerticalAlign.Center)
            .margin({ right: 14, bottom: 4 });
          }, (segment: ShareSegmentView) => `${segment.label}:${segment.value}`)
        }
        .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  private ModelsCard() {
    Column() {
      Text('By model')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .padding({ bottom: 6 });
      ForEach(this.orderedModels(), (model: ModelTotalsView, index: number) => {
        if (index > 0) {
          Divider()
            .strokeWidth(0.5)
            .color(IosTheme.BORDER_SUBTLE);
        }
        Row({ space: 12 }) {
          Column()
            .width(10)
            .height(10)
            .borderRadius(5)
            .backgroundColor(providerColor(model.provider));
          Column({ space: 2 }) {
            Text(model.model)
              .fontSize(15)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            Text(this.modelDetailText(model))
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1);

          Text(this.isCostMetric()
            ? (this.modelCostUnknown(model) ? 'Unpriced' : formatUsd(model.costUsd))
            : formatTokens(model.totalTokens))
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: 10, bottom: 10 });
      }, (model: ModelTotalsView) => `${model.provider}:${model.model}:${model.costUsd}:${model.totalTokens}`)
    }
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .width('100%')
    .borderRadius(24)
    .backgroundColor(IosTheme.CARD_BG)
    .margin({ bottom: 12 })
  }

  private modelDetailText(model: ModelTotalsView): string {
    const share: number = this.isCostMetric() ? model.costShare : model.tokenShare;
    const costUnknown: boolean = this.modelCostUnknown(model);
    if (this.isCostMetric()) {
      return costUnknown
        ? `no known rates · ${formatTokens(model.totalTokens)} tokens`
        : `${formatPercent(share)} of cost · ${formatTokens(model.totalTokens)} tokens`;
    }
    return costUnknown
      ? `${formatPercent(share)} of tokens · no known rates`
      : `${formatPercent(share)} of tokens · ${formatUsd(model.costUsd)}`;
  }

  @Builder
  private LimitsContent() {
    if (this.store === null) {
      this.CenteredNote('Connect an environment to see limits.');
    } else if (this.limitsError.length > 0 && this.limitProviders.length === 0) {
      this.CenteredNote(this.limitsError);
    } else if (this.limitsLoading && this.limitProviders.length === 0) {
      Column() {
        LoadingProgress()
          .width(28)
          .height(28)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Loading usage…')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .margin({ top: 10 });
      }
      .width('100%')
      .padding({ top: 64, bottom: 64 })
      .alignItems(HorizontalAlign.Center)
    } else if (this.limitProviders.length === 0) {
      this.CenteredNote('No provider on the selected environments reports subscription limits.');
    } else {
      ForEach(this.limitProviders, (provider: LimitProviderView) => {
        Column({ space: 10 }) {
          Text(provider.title)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%');

          if (provider.unavailableMessage.length > 0) {
            Text(provider.unavailableMessage)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%');
          } else if (provider.windows.length === 0 && provider.zeroSpendCap) {
            Text('Zero-spend cap active')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%');
          } else {
            ForEach(provider.windows, (window: LimitWindowView) => {
              this.LimitWindowCard(provider, window);
            }, (window: LimitWindowView) => `${window.kind}:${window.id}:${window.remaining}:${window.resetsAt}`);
          }

          if (provider.resetCredits > 0) {
            Row({ space: 6 }) {
              Text('↻')
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED);
              Text(`${provider.resetCredits} reset credit${provider.resetCredits === 1 ? '' : 's'} banked`)
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
            .width('100%');
          }

          if (provider.externalUrl.length > 0) {
            Row({ space: 6 }) {
              Column({ space: 2 }) {
                Text(provider.externalLabel.length > 0 ? provider.externalLabel : 'Manage usage')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(openableLink(provider.externalUrl) ? IosTheme.PRIMARY : IosTheme.FOREGROUND);
                Text(provider.externalUrl)
                  .fontSize(12)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1);

              if (openableLink(provider.externalUrl)) {
                Text('↗')
                  .fontSize(15)
                  .fontColor(IosTheme.PRIMARY);
              }
            }
            .alignItems(VerticalAlign.Center)
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .border({ width: 0.5, color: IosTheme.BORDER })
            .onClick(() => {
              this.openExternalUsage(provider.externalUrl);
            });
          }
        }
        .padding(16)
        .width('100%')
        .borderRadius(24)
        .backgroundColor(IosTheme.CARD_BG)
        .margin({ bottom: 16 });
      }, (provider: LimitProviderView) => `${provider.key}:${provider.windows.length}:${limitProviderFingerprint(provider)}`)
    }
  }

  @Builder
  private LimitWindowCard(provider: LimitProviderView, window: LimitWindowView) {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 2 }) {
          Text(window.label)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
          Row({ space: 4 }) {
            Text(`${window.remaining}`)
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('% left')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          .alignItems(VerticalAlign.Bottom);
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1);

        Text(this.limitPaceText(window))
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY);
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Text(this.limitResetText(window))
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');

      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width('100%')
          .height(28)
          .borderRadius(6)
          .backgroundColor(IosTheme.ROW_HOVER_BG);
        Column()
          .width(`${window.remaining}%`)
          .height(28)
          .borderRadius(6)
          .backgroundColor(provider.accentColor)
          .opacity(0.35);
        if (this.limitPaceTick(window) >= 0) {
          Row()
            .width(2)
            .height(24)
            .borderRadius(1)
            .backgroundColor(IosTheme.FOREGROUND)
            .position({ x: this.limitPaceTickOffset(window), y: 2 });
        }
      }
      .width('100%')
      .height(28);
    }
    .width('100%');
  }

  private limitPaceText(window: LimitWindowView): string {
    const pace: string | null = paceText(window, this.nowMs);
    return pace !== null ? pace : '';
  }

  private limitResetText(window: LimitWindowView): string {
    const countdown: string | null = formatResetCountdown(window.resetsAt, this.nowMs);
    return countdown !== null ? `resets in ${countdown}` : '';
  }

  private limitPaceTick(window: LimitWindowView): number {
    const timeLeft: number | null = paceTimeLeftPercent(window, this.nowMs);
    return timeLeft !== null ? timeLeft : -1;
  }

  private limitPaceTickOffset(window: LimitWindowView): Length {
    const timeLeft: number | null = paceTimeLeftPercent(window, this.nowMs);
    const clamped: number = timeLeft !== null ? Math.min(Math.max(timeLeft, 1), 97) : 0;
    return `${clamped}%`;
  }

  @Builder
  private CenteredNote(note: string) {
    Text(note)
      .fontSize(15)
      .fontColor(IosTheme.FOREGROUND_MUTED)
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding({ top: 64, bottom: 64 });
  }
}

function limitProviderFingerprint(provider: LimitProviderView): string {
  let fingerprint: string = provider.unavailableMessage;
  for (let i: number = 0; i < provider.windows.length; i++) {
    fingerprint += `|${provider.windows[i].kind}:${provider.windows[i].id}:${provider.windows[i].remaining}:${provider.windows[i].resetsAt}`;
  }
  return fingerprint;
}

function summaryHasRefreshingSources(summary: UsageSummary): boolean {  const record: Record<string, UsageSummaryValue> = summary as Record<string, UsageSummaryValue>;
  const rawSources: object[] = asArray(record['sources']);
  for (let i: number = 0; i < rawSources.length; i++) {
    const source: Record<string, UsageSummaryValue> | null = asRecord(rawSources[i] as UsageSummaryValue);
    if (source !== null && source['refreshing'] === true) {
      return true;
    }
  }
  return false;
}

function contractMismatchNote(contractVersion: number): string {
  if (contractVersion >= USAGE_MERGE_COMPATIBLE_SINCE && contractVersion <= USAGE_CONTRACT_VERSION) {
    return '';
  }
  const direction: string = contractVersion < USAGE_MERGE_COMPATIBLE_SINCE
    ? 'older than'
    : 'newer than';
  return `Server usage data is contract version ${contractVersion}, ${direction} the versions this client supports (4-${USAGE_CONTRACT_VERSION}). Totals may be incomplete.`;
}

function buildSourceNotes(data: SummaryData): string[] {
  const notes: string[] = [];
  let malformedRecords: number = 0;
  for (let i: number = 0; i < data.sources.length; i++) {
    const source: SourceView = data.sources[i];
    if (source.status === 'partial' || source.status === 'failed') {
      if (source.message.length > 0) {
        if (notes.indexOf(source.message) < 0) {
          notes.push(source.message);
        }
      }
    }
    malformedRecords += source.malformedRecords;
  }
  if (malformedRecords > 0) {
    notes.push(
      `${malformedRecords} malformed or inconsistent usage record(s) were skipped; usage may be incomplete.`,
    );
  }
  return notes;
}
