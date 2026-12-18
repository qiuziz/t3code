import { checkedPrompt } from './ThreadPromptLink';

export const SHARE_SEND_DATA: string = 'ohos.want.action.sendData';
const SHARE_TIMEOUT_MS: number = 10_000;

export interface IncomingShareRecord {
  utd: string;
  content?: string;
  uri?: string;
}

export function incomingShareText(records: IncomingShareRecord[]): string | null {
  if (records.length !== 1) {
    return null;
  }
  const record: IncomingShareRecord = records[0];
  if ((record.utd !== 'general.text' && record.utd !== 'general.plain-text' &&
    record.utd !== 'general.hyperlink') || record.uri !== undefined ||
    typeof record.content !== 'string') {
    return null;
  }
  const text: string | null = checkedPrompt(record.content);
  if (text !== null && record.utd === 'general.hyperlink' && !/^https?:\/\/[^\s]+$/i.test(text)) {
    return null;
  }
  return text;
}

type PresentShare = (text: string) => void;
type CaptureShareTarget = () => PresentShare | null;
let captureShareTarget: CaptureShareTarget | null = null;
let generation: number = 0;

export function registerIncomingShareTarget(capture: CaptureShareTarget | null): void {
  generation++;
  captureShareTarget = capture;
}

export async function receiveIncomingShare(read: () => Promise<IncomingShareRecord[]>): Promise<void> {
  const id: number = ++generation;
  // Capture the exact visible owner and selection before any asynchronous decoding.
  const present: PresentShare | null = captureShareTarget?.() ?? null;
  if (present === null) {
    return;
  }
  const deadline: number = Date.now() + SHARE_TIMEOUT_MS;
  try {
    const records: IncomingShareRecord[] = await read();
    if (id !== generation || Date.now() >= deadline) {
      return;
    }
    const text: string | null = incomingShareText(records);
    if (text !== null) {
      present(text);
    }
  } catch (_error) {
    // Incoming data is untrusted. Nothing is persisted, logged, opened, or automatically sent.
  }
}
