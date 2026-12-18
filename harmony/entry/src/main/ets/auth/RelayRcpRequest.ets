import { rcp } from '@kit.RemoteCommunicationKit';

export interface RelayRcpResult {
  status: number;
  body: string;
}

function rejected(status: number = 0): RelayRcpResult {
  return { status: status, body: '' };
}

/**
 * Internal shared RCP mechanics only. Callers must pin origin and accepted
 * methods/paths, check credential source and construct explicit headers first.
 */
export async function sendRelayRcpRequest(url: string, method: rcp.HttpMethod, headers: rcp.RequestHeaders,
    content: string | undefined, limit: number): Promise<RelayRcpResult> {
  let session: rcp.Session | undefined;
  try {
    const transfer: rcp.TransferConfiguration = {
      autoRedirect: false,
      timeout: { connectMs: 4000, transferMs: 8000 },
    };
    // Rely on platform certificate verification; never ignore TLS errors.
    session = rcp.createSession({ requestConfiguration: { transfer: transfer } });
    const nativeRequest: rcp.Request = new rcp.Request(url, method, headers, content);
    const response: rcp.Response = await session.fetch(nativeRequest);
    if (response.statusCode !== 200) {
      return rejected(response.statusCode);
    }
    const body: ArrayBuffer | undefined = response.body;
    if (body === undefined || body.byteLength === 0 || body.byteLength > limit) {
      return rejected();
    }
    const decoded: string | null = response.toString();
    return decoded === null ? rejected() : { status: 200, body: decoded };
  } catch (_caught) {
    // Network errors may contain request details; do not rethrow or log them.
    return rejected();
  } finally {
    if (session !== undefined) {
      try {
        session.close();
      } catch (_caught) {
        // Status and tokens must not leak through cleanup exceptions.
      }
    }
  }
}
