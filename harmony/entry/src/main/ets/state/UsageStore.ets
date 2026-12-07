import { RpcClient } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';

const METHOD_GET_USAGE_SUMMARY: string = 'server.getUsageSummary';
const METHOD_REFRESH_USAGE_RATES: string = 'server.refreshUsageRates';
// Same wire route ThreadStore uses for the provider catalog; each provider entry
// optionally carries usageLimits (ServerProviderUsageLimits in contracts/providerUsageLimits.ts).
const METHOD_GET_CONFIG: string = 'server.getConfig';
const METHOD_REFRESH_PROVIDERS: string = 'server.refreshProviders';

// ArkTS rejects index signatures (arkts-no-indexed-signatures), so Record models summary maps.
export type UsageSummaryValue = object | string | number | boolean | null;
export type UsageSummary = Record<string, UsageSummaryValue>;

/** Mirrors UsageSummaryInput in contracts/usage.ts (optional fields tolerated by older servers). */
export interface UsageSummaryRequest {
  sinceDay: string;
  untilDay: string;
  timeZone: string;
  resolution?: string;
  sinceTime?: string;
  untilTime?: string;
  awaitRefresh?: boolean;
  provisional?: boolean;
}

/** One provider entry of server.getConfig whose usageLimits limits view data comes from. */
export interface ProviderUsageLimitsEntry {
  instanceId: string;
  driver: string;
  displayName: string;
  accentColor: string;
  usageLimits: Record<string, UsageSummaryValue> | null;
}

interface RawUsageSummaryInput {
  sinceDay?: string;
  untilDay?: string;
  timeZone?: string;
}

interface EmptyPayload {}

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function defaultUsageDay(): string {
  const now: Date = new Date();
  const year: number = now.getFullYear();
  const month: string = padTwo(now.getMonth() + 1);
  const day: string = padTwo(now.getDate());
  return `${year}-${month}-${day}`;
}

function defaultTimeZone(): string {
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

function asTrimmedString(value: UsageSummaryValue | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

/** Shared by getConfig reads and refreshProviders replies; both carry `providers` arrays. */
function parseProviderUsageLimits(raw: object): ProviderUsageLimitsEntry[] {
  const config: Record<string, UsageSummaryValue> = raw as Record<string, UsageSummaryValue>;
  const out: ProviderUsageLimitsEntry[] = [];
  const providersValue: UsageSummaryValue | undefined = config['providers'];
  if (!Array.isArray(providersValue)) {
    return out;
  }
  const providers: object[] = providersValue as object[];
  for (let i: number = 0; i < providers.length; i++) {
    const provider: Record<string, UsageSummaryValue> =
      providers[i] as Record<string, UsageSummaryValue>;
    const instanceId: string = asTrimmedString(provider['instanceId']);
    if (instanceId.length === 0) {
      continue;
    }
    const limitsValue: UsageSummaryValue | undefined = provider['usageLimits'];
    out.push({
      instanceId: instanceId,
      driver: asTrimmedString(provider['driver']),
      displayName: asTrimmedString(provider['displayName']),
      accentColor: asTrimmedString(provider['accentColor']),
      usageLimits:
        limitsValue !== undefined && limitsValue !== null && typeof limitsValue === 'object'
          ? (limitsValue as Record<string, UsageSummaryValue>)
          : null,
    });
  }
  return out;
}

function normalizeUsageInput(input: object): object {
  const raw: RawUsageSummaryInput = input as RawUsageSummaryInput;
  const hasSince: boolean = typeof raw.sinceDay === 'string' && raw.sinceDay.trim().length > 0;
  const hasUntil: boolean = typeof raw.untilDay === 'string' && raw.untilDay.trim().length > 0;
  const hasTimeZone: boolean = typeof raw.timeZone === 'string' && raw.timeZone.trim().length > 0;
  if (hasSince && hasUntil && hasTimeZone) {
    return input;
  }
  const copy: Record<string, UsageSummaryValue> = {};
  const source: Record<string, UsageSummaryValue> = input as Record<string, UsageSummaryValue>;
  const keys: string[] = Object.keys(source);
  for (let i: number = 0; i < keys.length; i++) {
    const key: string = keys[i];
    copy[key] = source[key];
  }
  const today: string = defaultUsageDay();
  if (!hasSince) {
    copy['sinceDay'] = today;
  }
  if (!hasUntil) {
    copy['untilDay'] = hasSince && typeof raw.sinceDay === 'string' ? raw.sinceDay : today;
  }
  if (!hasTimeZone) {
    copy['timeZone'] = defaultTimeZone();
  }
  return copy;
}

export class UsageStore {
  private readonly client: RpcClient;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async getUsageSummary(input: UsageSummaryRequest): Promise<UsageSummary> {
    const payload: object = normalizeUsageInput(input);
    const result: object = await this.client.request(METHOD_GET_USAGE_SUMMARY, payload);
    return result as UsageSummary;
  }

  /**
   * Per-provider subscription limits from the provider catalog snapshot. Windows carry
   * usedPercent (0-100) plus optional resetsAt / windowDurationMins; unavailable providers
   * carry a reason instead. No probing is triggered here: the reply is the server's last scan.
   */
  async getProviderUsageLimits(): Promise<ProviderUsageLimitsEntry[]> {
    const raw: object = await this.client.request(METHOD_GET_CONFIG, EMPTY_PAYLOAD);
    return parseProviderUsageLimits(raw);
  }

  /**
   * Asks the server to re-probe providers; the reply's provider snapshots carry fresh
   * usageLimits. Mirrors the mobile client's limits refresh (refreshProviders per environment).
   */
  async refreshProviderUsageLimits(): Promise<ProviderUsageLimitsEntry[]> {
    const raw: object = await this.client.request(METHOD_REFRESH_PROVIDERS, EMPTY_PAYLOAD);
    return parseProviderUsageLimits(raw);
  }

  async refreshUsageRates(_input: object): Promise<object> {
    // WsServerRefreshUsageRatesRpc accepts Schema.Struct({}) with no required fields.
    const payload: EmptyPayload = {};
    return await this.client.request(METHOD_REFRESH_USAGE_RATES, payload);
  }
}
