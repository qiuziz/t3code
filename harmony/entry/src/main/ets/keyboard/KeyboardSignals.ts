import type { RNInstance } from '@rnoh/react-native-openharmony/ts';

export interface Focus {
  target: number;
  type: string;
}
export interface Group {
  current: number;
  count: number;
}

// .88 types the shared cppEventEmitter as unknown[]. Keep raw event decoding
// within this TS boundary, before any payload reaches ArkTS or the original JS.
export function subscribeKeyboardSignals(instance: RNInstance, focus: (v: Focus) => void,
  layout: () => void, group: (v: Group) => void): () => void {
  const bus = instance.cppEventEmitter;
  const offFocus = bus.subscribe('T3Keyboard::focusedInputChanged', (payload: unknown) => {
    if (!payload || typeof payload !== 'object') return;
    const v = payload as Partial<Focus>;
    if (typeof v.target === 'number' && Number.isSafeInteger(v.target) &&
        (v.target === -1 || v.target > 0) && typeof v.type === 'string') {
      focus({ target: v.target, type: v.type });
    }
  });
  const offLayout = bus.subscribe('T3Keyboard::layoutDidSynchronize', layout);
  const offGroup = bus.subscribe('T3Keyboard::focusDidSet', (payload: unknown) => {
    if (!payload || typeof payload !== 'object') return;
    const v = payload as Partial<Group>;
    if (typeof v.current === 'number' && typeof v.count === 'number' &&
        Number.isSafeInteger(v.current) && Number.isSafeInteger(v.count) &&
        v.current >= 0 && v.current < v.count) {
      group({ current:v.current, count:v.count });
    }
  });
  return (): void => { offFocus(); offLayout(); offGroup(); };
}
