export type AppScreen = 'connect' | 'threads' | 'chat';

export type ConnectionPhase =
  | 'idle'
  | 'pairing'
  | 'connecting'
  | 'connected'
  | 'disconnected'
  | 'failed';

export interface ConnectionViewState {
  phase: ConnectionPhase;
  serverUrl: string;
  pairingUrl: string;
  environmentId: string;
  statusMessage: string;
  errorMessage: string;
  hasSavedCredential: boolean;
}

export interface ThreadMessageDisplay {
  id: string;
  role: string;
  text: string;
  createdAt: string;
  pending: boolean;
}

export function formatErrorMessage(caught: Object): string {
  if (typeof caught === 'string') {
    return caught;
  }
  if (caught instanceof Error) {
    return caught.message.length > 0 ? caught.message : `${caught}`;
  }
  // ArkTS / kit BusinessError and plain thrown objects often fail `instanceof Error`.
  try {
    const record: Record<string, Object> = caught as Record<string, Object>;
    const message: Object | undefined = record['message'];
    if (typeof message === 'string' && message.length > 0) {
      const code: Object | undefined = record['code'];
      if (typeof code === 'number' || typeof code === 'string') {
        return `${message} (code ${code})`;
      }
      return message;
    }
  } catch (_ignored) {
  }
  return `${caught}`;
}

export function isThreadActiveStatus(status: string): boolean {
  return (
    status === 'preparing' ||
    status === 'starting' ||
    status === 'running' ||
    status === 'waiting'
  );
}

export function formatThreadStatusLabel(status: string): string {
  switch (status) {
    case 'idle':
      return 'Idle';
    case 'preparing':
      return 'Preparing';
    case 'queued':
      return 'Queued';
    case 'starting':
      return 'Starting';
    case 'running':
      return 'Working';
    case 'waiting':
      return 'Waiting';
    case 'completed':
      return 'Done';
    case 'failed':
      return 'Failed';
    case 'cancelled':
      return 'Cancelled';
    case 'interrupted':
      return 'Interrupted';
    case 'deleted':
      return 'Deleted';
    default:
      return status.length > 0 ? status : 'Unknown';
  }
}

export function formatShortTimestamp(isoString: string): string {
  const trimmed: string = isoString.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const parsedMs: number = Date.parse(trimmed);
  if (Number.isNaN(parsedMs)) {
    return trimmed;
  }
  const date: Date = new Date(parsedMs);
  const month: string = padTwo(date.getMonth() + 1);
  const day: string = padTwo(date.getDate());
  const hour: string = padTwo(date.getHours());
  const minute: string = padTwo(date.getMinutes());
  return `${month}-${day} ${hour}:${minute}`;
}

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}
