import { RpcClient } from '../rpc/RpcClient';

const METHOD_GET_USAGE_SUMMARY: string = 'server.getUsageSummary';
const METHOD_REFRESH_USAGE_RATES: string = 'server.refreshUsageRates';

// ArkTS rejects index signatures (arkts-no-indexed-signatures), so Record models summary maps.
export type UsageSummaryValue = object | string | number | boolean | null;
export type UsageSummary = Record<string, UsageSummaryValue>;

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

  async getUsageSummary(input: object): Promise<UsageSummary> {
    const payload: object = normalizeUsageInput(input);
    const result: object = await this.client.request(METHOD_GET_USAGE_SUMMARY, payload);
    return result as UsageSummary;
  }

  async refreshUsageRates(_input: object): Promise<object> {
    // WsServerRefreshUsageRatesRpc accepts Schema.Struct({}) with no required fields.
    const payload: EmptyPayload = {};
    return await this.client.request(METHOD_REFRESH_USAGE_RATES, payload);
  }
}
