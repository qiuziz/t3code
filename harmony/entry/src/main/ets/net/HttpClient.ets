import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

const CONNECT_TIMEOUT_MS = 15_000;
// A shell snapshot for a busy account is several MB over the tunnel.
const READ_TIMEOUT_MS = 60_000;
const ERROR_BODY_PREVIEW = 300;

/** Body is read as text then parsed, so an HTML error page is reported instead of a decode crash. */
function bodyTextOf(result: string | Object | ArrayBuffer): string {
  if (typeof result === 'string') {
    return result;
  }
  // Large responses come back as ArrayBuffer even with expectDataType STRING.
  if (result instanceof ArrayBuffer) {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    return decoder.decodeWithStream(new Uint8Array(result), { stream: false });
  }
  return '';
}

function preview(text: string): string {
  return text.length > ERROR_BODY_PREVIEW ? `${text.substring(0, ERROR_BODY_PREVIEW)}…` : text;
}

/**
 * One `http.HttpRequest` task cannot run concurrent requests, so each call owns a task and
 * destroys it. `close()` only seals the client against further calls.
 */
export class T3HttpClient {
  private closed: boolean = false;

  private constructor() {}

  static create(): T3HttpClient {
    return new T3HttpClient();
  }

  private assertOpen(): void {
    if (this.closed) {
      throw new Error('The HTTP client is closed');
    }
  }

  private static encodeForm(form: Record<string, string>): string {
    const keys: string[] = Object.keys(form);
    const parts: string[] = [];
    for (let index = 0; index < keys.length; index++) {
      const key: string = keys[index];
      parts.push(`${encodeURIComponent(key)}=${encodeURIComponent(form[key])}`);
    }
    return parts.join('&');
  }

  private static mergeHeaders(base: Record<string, string>, extra: Record<string, string>): Record<string, string> {
    const merged: Record<string, string> = {};
    const baseKeys: string[] = Object.keys(base);
    for (let index = 0; index < baseKeys.length; index++) {
      const key: string = baseKeys[index];
      merged[key] = base[key];
    }
    const extraKeys: string[] = Object.keys(extra);
    for (let index = 0; index < extraKeys.length; index++) {
      const key: string = extraKeys[index];
      merged[key] = extra[key];
    }
    return merged;
  }

  private async send(
    method: http.RequestMethod,
    url: string,
    headers: Record<string, string>,
    body: string | undefined,
  ): Promise<object> {
    this.assertOpen();
    const request = http.createHttp();
    // Built per branch because HttpRequestOptions fields are not meant to be patched after creation.
    let options: http.HttpRequestOptions;
    if (body === undefined) {
      options = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false,
      };
    } else {
      options = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: CONNECT_TIMEOUT_MS,
        readTimeout: READ_TIMEOUT_MS,
        usingCache: false,
        extraData: body,
      };
    }
    try {
      const response: http.HttpResponse = await request.request(url, options);
      const text: string = bodyTextOf(response.result);
      const status: number = response.responseCode;
      if (status < 200 || status >= 300) {
        throw new Error(`HTTP ${status} ${method} ${url}: ${preview(text)}`);
      }
      if (text.length === 0) {
        throw new Error(`HTTP ${status} ${method} ${url}: the response was empty`);
      }
      try {
        return JSON.parse(text) as object;
      } catch (_caught) {
        throw new Error(`HTTP ${status} ${method} ${url}: the response is not JSON: ${preview(text)}`);
      }
    } finally {
      request.destroy();
    }
  }

  async getJson(url: string, headers?: Record<string, string>): Promise<object> {
    return this.send(http.RequestMethod.GET, url, headers ?? {}, undefined);
  }

  async postForm(
    url: string,
    headers: Record<string, string>,
    form: Record<string, string>,
  ): Promise<object> {
    const base: Record<string, string> = {};
    base['Content-Type'] = 'application/x-www-form-urlencoded';
    return this.send(
      http.RequestMethod.POST,
      url,
      T3HttpClient.mergeHeaders(base, headers),
      T3HttpClient.encodeForm(form),
    );
  }

  async postJson(url: string, headers: Record<string, string>, body: object): Promise<object> {
    const base: Record<string, string> = {};
    base['Content-Type'] = 'application/json';
    return this.send(
      http.RequestMethod.POST,
      url,
      T3HttpClient.mergeHeaders(base, headers),
      JSON.stringify(body),
    );
  }

  close(): void {
    this.closed = true;
  }
}
