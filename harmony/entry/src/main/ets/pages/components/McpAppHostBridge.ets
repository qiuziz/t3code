/**
 * Minimal MCP Apps host for Harmony (ports the JSON-RPC half of
 * packages/client-runtime `makeMcpAppHost`). The app document served by the server carries
 * `injectMcpAppDocumentBootstrap`, which hands its parent a private MessageChannel port.
 * Loaded top-level in ArkWeb, parent === window, so a document-start script captures that
 * port and relays app → native through `t3HarmonyMcp.post`, native → app through
 * `window.__t3McpAppReceive`.
 */
export const MCP_APP_PROTOCOL_VERSION: string = '2026-01-26';

export const MCP_HOST_DOCUMENT_START_SCRIPT: string =
  '(function(){if(window.__t3HarmonyMcpInstalled)return;window.__t3HarmonyMcpInstalled=true;' +
  'if(window!==window.top)return;var port=null;' +
  'var nativePost=window.postMessage;' +
  'function toNative(m){try{if(window.t3HarmonyMcp&&window.t3HarmonyMcp.post){' +
  'window.t3HarmonyMcp.post(JSON.stringify(m));}}catch(e){}}' +
  'function takePort(p){if(!p)return;port=p;port.onmessage=function(r){' +
  'if(r.data&&("alive" in r.data)){port.postMessage({alive:r.data.alive});}};}' +
  'window.postMessage=function(message,targetOrigin,transfer){' +
  'if(message&&message.t3==="t3-mcp-app-document"){' +
  'var list=transfer&&transfer.transfer?transfer.transfer:transfer;' +
  'if(list&&list.length){takePort(list[0]);}return;}' +
  'if(message&&message.jsonrpc==="2.0"){toNative(message);return;}' +
  'return nativePost.apply(window,arguments);};' +
  'window.addEventListener("message",function(e){' +
  'if(e.data&&e.data.t3==="t3-mcp-app-document"&&e.ports&&e.ports[0]&&!port){takePort(e.ports[0]);}});' +
  'window.__t3McpAppReceive=function(m){if(port){port.postMessage({message:m,origin:location.origin});return;}' +
  'window.dispatchEvent(new MessageEvent("message",{data:m,origin:location.origin,source:window}));};' +
  '})();';

export type McpRpcCaller = (tag: string, payload: object) => Promise<object>;

export interface McpToolCallSnapshot {
  argumentsJson: string;
  resultJson: string;
  hasResult: boolean;
}

interface JsonObject {
  jsonrpc?: string;
  id?: string | number;
  method?: string;
  params?: Object;
  result?: Object;
  error?: Object;
}

function isObject(value: Object | undefined | null): boolean {
  return value !== undefined && value !== null && typeof value === 'object' && !Array.isArray(value);
}

function field(value: Object | undefined, key: string): Object | undefined {
  if (!isObject(value)) {
    return undefined;
  }
  const record: Record<string, Object> = value as Record<string, Object>;
  return record[key];
}

function stringField(value: Object | undefined, key: string): string {
  const raw: Object | undefined = field(value, key);
  return typeof raw === 'string' ? raw : '';
}

function jsonOf(value: Object | undefined): string {
  if (value === undefined) {
    return '';
  }
  try {
    const encoded: string | undefined = JSON.stringify(value);
    return typeof encoded === 'string' ? encoded : '';
  } catch (_caught) {
    return '';
  }
}

/** Extracts the stored producing call (input + output.result) from an `orchestration.getTurnItem` reply. */
export function storedToolCallFromTurnItem(raw: object): McpToolCallSnapshot | null {
  const item: Object | undefined = field(raw, 'item');
  if (!isObject(item)) {
    return null;
  }
  if (stringField(item, 'type') !== 'dynamic_tool') {
    return null;
  }
  const input: Object | undefined = field(item, 'input');
  const output: Object | undefined = field(item, 'output');
  const result: Object | undefined = field(output, 'result');
  const snapshot: McpToolCallSnapshot = {
    argumentsJson: isObject(input) ? jsonOf(input) : '{}',
    resultJson: isObject(result) ? jsonOf(result) : '',
    hasResult: isObject(result),
  };
  return snapshot;
}

export function parseJsonObject(text: string): Object | null {
  try {
    const parsed: Object = JSON.parse(text) as Object;
    return isObject(parsed) ? parsed : null;
  } catch (_caught) {
    return null;
  }
}

export function rpcIdLiteral(id: string | number): string {
  return typeof id === 'number' ? `${id}` : JSON.stringify(id);
}

export function jsonRpcResult(id: string | number, resultJson: string): string {
  return `{"jsonrpc":"2.0","id":${rpcIdLiteral(id)},"result":${resultJson.length > 0 ? resultJson : '{}'}}`;
}

export function jsonRpcError(id: string | number, code: number, message: string): string {
  return `{"jsonrpc":"2.0","id":${rpcIdLiteral(id)},"error":{"code":${code},"message":${JSON.stringify(message)}}}`;
}

export function jsonRpcNotification(method: string, paramsJson: string): string {
  return `{"jsonrpc":"2.0","method":${JSON.stringify(method)},"params":${paramsJson.length > 0 ? paramsJson : '{}'}}`;
}

export function readMessage(text: string): JsonObject | null {
  const parsed: Object | null = parseJsonObject(text);
  return parsed === null ? null : parsed as JsonObject;
}

export function messageId(message: JsonObject): string | number | null {
  if (typeof message.id === 'string' || typeof message.id === 'number') {
    return message.id;
  }
  return null;
}

export function messageMethod(message: JsonObject): string {
  return typeof message.method === 'string' ? message.method : '';
}

export function messageParams(message: JsonObject): Object | undefined {
  return isObject(message.params) ? message.params : undefined;
}

export function paramString(params: Object | undefined, key: string): string {
  return stringField(params, key);
}

export function paramObject(params: Object | undefined, key: string): Object | undefined {
  const value: Object | undefined = field(params, key);
  return isObject(value) ? value : undefined;
}

export function objectJson(value: Object | undefined): string {
  return isObject(value) ? jsonOf(value) : '';
}

/** Normalizes a callTool result like iOS `normalizeMcpAppToolResult` (drop null/undefined fields). */
export function normalizeToolResultJson(raw: object): string {
  const content: Object | undefined = field(raw, 'content');
  const structured: Object | undefined = field(raw, 'structuredContent');
  const isError: Object | undefined = field(raw, 'isError');
  const meta: Object | undefined = field(raw, '_meta');
  const parts: string[] = [];
  parts.push(`"content":${Array.isArray(content) ? jsonOf(content) : '[]'}`);
  if (isObject(structured)) {
    parts.push(`"structuredContent":${jsonOf(structured)}`);
  }
  if (isError === true) {
    parts.push('"isError":true');
  }
  if (isObject(meta)) {
    parts.push(`"_meta":${jsonOf(meta)}`);
  }
  return `{${parts.join(',')}}`;
}

export function toolInfoFlags(raw: object): string {
  const callable: Object | undefined = field(raw, 'callable');
  const readOnly: Object | undefined = field(raw, 'readOnly');
  const title: string = stringField(raw, 'title');
  return `${callable === true ? 'c' : '-'}${readOnly === true ? 'r' : '-'}|${title}`;
}

/** ui/message content: SDK sends an array of content blocks; the spec text shows one block. */
export function uiMessageText(params: Object | undefined): string {
  if (!isObject(params)) {
    return '';
  }
  const record: Record<string, Object> = params as Record<string, Object>;
  const content: Object | undefined = record['content'];
  if (content === undefined || content === null) {
    return '';
  }
  const blocks: Object[] = Array.isArray(content) ? content as Object[] : [content];
  const texts: string[] = [];
  for (let i: number = 0; i < blocks.length; i++) {
    const block: Object = blocks[i];
    if (stringField(block, 'type') !== 'text') {
      return '';
    }
    texts.push(stringField(block, 'text'));
  }
  return texts.join('\n').trim();
}
